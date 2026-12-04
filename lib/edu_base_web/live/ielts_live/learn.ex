defmodule EduBaseWeb.IeltsLive.Learn do
  @moduledoc """
  雅思学习会话运行器（移植词光 word-atlas 的 Learn 流程）：

  复习词在前，新词每 5 个一组（intro 初见 → 乱序测验）；四种题型
  （看义选词 / 看图补句 / 听音辨词 / 拼写）；只有首次作答计分，
  答错换题型插到后面重练（每词最多 2 次）。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.IeltsLive.Components

  alias EduBase.{Cognitive, Ielts, Study}
  alias EduBase.Ielts.{Session, Word}

  @impl true
  def mount(params, _session, socket) do
    user = socket.assigns.current_scope.user
    settings = Ielts.get_settings(user)

    {due, fresh} =
      case params["ids"] do
        nil ->
          plan = Ielts.today_plan(user, settings)
          {plan.due, plan.fresh}

        ids ->
          # 错词重练：全部按复习词处理
          words = ids |> String.split(",") |> Enum.take(30) |> Ielts.words_by_slugs()
          entries = Enum.map(words, &%{word: &1, memory: Ielts.memory_for(user, &1.slug)})
          {entries, []}
      end

    if due == [] and fresh == [] do
      {:ok,
       socket
       |> assign(:page_title, "雅思学习")
       |> assign(:empty?, true)}
    else
      {:ok, study_session} = Study.start_session(user, "ielts_quiz")
      steps = Session.build(due, fresh)

      {:ok,
       socket
       |> assign(:page_title, "雅思学习")
       |> assign(:empty?, false)
       |> assign(:steps, steps)
       |> assign(:total, length(steps))
       |> assign(:index, 0)
       |> assign(:graded, %{})
       |> assign(:phase, :question)
       |> assign(:feedback, nil)
       |> assign(:hinted, false)
       |> assign(:reveal, 0)
       |> assign(:study_session, study_session)
       |> assign(:started_at, System.monotonic_time(:millisecond))
       |> assign(:step_shown_at, System.monotonic_time(:millisecond))
       |> assign(:new_count, length(fresh))
       |> assign(:review_count, length(due))}
    end
  end

  @impl true
  def handle_event("intro_done", _params, socket) do
    {:noreply, advance(socket)}
  end

  def handle_event("answer", %{"slug" => slug}, socket) do
    step = current_step(socket)

    if socket.assigns.phase == :question and step.kind != :intro and step.kind != :spell do
      {:noreply, process_answer(socket, slug == step.word.slug, slug)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("spell_answer", %{"spelling" => spelling}, socket) do
    step = current_step(socket)

    if socket.assigns.phase == :question and step.kind == :spell do
      correct = Session.normalize(spelling) == Session.normalize(step.word.word)
      {:noreply, process_answer(socket, correct, spelling)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("hint", _params, socket) do
    reveal =
      min(socket.assigns.reveal + 1, max(String.length(current_step(socket).word.word) - 1, 0))

    {:noreply, socket |> assign(:reveal, reveal) |> assign(:hinted, true)}
  end

  def handle_event("continue", _params, socket) do
    if socket.assigns.phase == :feedback do
      {:noreply, advance(socket)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("keydown", %{"key" => key}, socket) do
    step = current_step(socket)

    cond do
      socket.assigns.phase == :feedback and key == "Enter" ->
        {:noreply, advance(socket)}

      socket.assigns.phase == :question and step != nil and step.kind == :intro and
          key == "Enter" ->
        {:noreply, advance(socket)}

      socket.assigns.phase == :question and step != nil and step.kind != :intro and
        step.kind != :spell and key in ~w(1 2 3 4) ->
        idx = String.to_integer(key) - 1

        case Enum.at(step.options || [], idx) do
          nil -> {:noreply, socket}
          option -> {:noreply, process_answer(socket, option.slug == step.word.slug, option.slug)}
        end

      true ->
        {:noreply, socket}
    end
  end

  def handle_event("exit", _params, socket) do
    {:noreply, push_navigate(socket, to: ~p"/ielts")}
  end

  ## 内部

  defp current_step(socket) do
    if socket.assigns[:steps], do: Enum.at(socket.assigns.steps, socket.assigns.index)
  end

  defp process_answer(socket, correct, value) do
    %{steps: steps, index: index, graded: graded} = socket.assigns
    step = Enum.at(steps, index)
    ms = System.monotonic_time(:millisecond) - socket.assigns.step_shown_at
    grade = Session.grade_for(step.kind, correct, ms, socket.assigns.hinted)
    first? = not step.retry and not Map.has_key?(graded, step.word.slug)

    socket =
      if first? do
        record_first_answer(socket, step, grade, correct, value, ms)
      else
        socket
      end

    steps =
      if correct do
        socket.assigns.steps
      else
        Session.insert_retry(socket.assigns.steps, index, step)
      end

    socket
    |> assign(:steps, steps)
    |> assign(:total, length(steps))
    |> assign(:phase, :feedback)
    |> assign(:feedback, %{correct: correct, grade: grade})
  end

  # 首答落库：注册学习项 + 初始记忆 → FSRS 推进 → 作答流水
  defp record_first_answer(socket, step, grade, correct, value, ms) do
    user = socket.assigns.current_scope.user
    {:ok, item} = Study.upsert_item(Ielts.type_ref(), step.word.slug, Ielts.payload(step.word))
    {:ok, _item, memory} = Cognitive.learn_item_now(user, Ielts.type_ref(), step.word.slug)
    {:ok, _memory, _gaps} = Cognitive.record_review(memory, grade)

    {:ok, _attempt} =
      Study.record_graded_attempt(socket.assigns.study_session, user, item, %{
        user_input: value,
        duration_ms: ms,
        hints: socket.assigns.reveal,
        rating: grade,
        is_correct: correct,
        evaluation_detail: %{"kind" => Atom.to_string(step.kind)}
      })

    assign(socket, :graded, Map.put(socket.assigns.graded, step.word.slug, grade))
  end

  defp advance(socket) do
    index = socket.assigns.index + 1

    if index >= length(socket.assigns.steps) do
      {:ok, _} = Study.complete_session(socket.assigns.study_session)
      assign(socket, index: index, phase: :summary)
    else
      assign(socket,
        index: index,
        phase: :question,
        feedback: nil,
        hinted: false,
        reveal: 0,
        step_shown_at: System.monotonic_time(:millisecond)
      )
    end
  end

  ## 渲染

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div :if={@empty?} class="mx-auto w-full max-w-2xl text-center" id="learn-empty">
        <.icon name="hero-check-circle" class="mx-auto mt-20 size-14 text-success" />
        <p class="mt-4 text-lg font-medium">今天没有要学的内容</p>
        <p class="mt-2 text-sm text-base-content/60">去图鉴点亮新词，或明天再来复习</p>
        <.button navigate={~p"/ielts/atlas"} id="go-atlas" variant="primary" class="mt-6">
          打开图鉴
        </.button>
      </div>

      <div
        :if={!@empty?}
        id="learn-runner"
        phx-window-keydown="keydown"
        class="mx-auto w-full max-w-2xl"
      >
        <%= if @phase == :summary do %>
          <.summary_panel
            graded={@graded}
            new_count={@new_count}
            review_count={@review_count}
            seconds={div(System.monotonic_time(:millisecond) - @started_at, 1000)}
          />
        <% else %>
          <div class="flex items-center gap-3">
            <.button type="button" id="exit-session" phx-click="exit" variant="text" size="sm">
              <.icon name="hero-x-mark" class="size-5" />
            </.button>
            <div class="h-1.5 flex-1 overflow-hidden rounded-full bg-base-200">
              <div
                class="h-full rounded-full bg-primary transition-all duration-300"
                style={"width: #{round(@index / @total * 100)}%"}
              >
              </div>
            </div>
            <span class="text-xs text-base-content/50">{@index + 1} / {@total}</span>
          </div>

          <% step = Enum.at(@steps, @index) %>

          <div
            id={"step-#{@index}"}
            class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm sm:p-8"
          >
            <%= cond do %>
              <% step.kind == :intro -> %>
                <.intro_step step={step} index={@index} />
              <% @phase == :feedback -> %>
                <.feedback_panel step={step} feedback={@feedback} index={@index} />
              <% step.kind == :meaning -> %>
                <.meaning_quiz step={step} index={@index} />
              <% step.kind == :picture -> %>
                <.picture_quiz step={step} index={@index} />
              <% step.kind == :listen -> %>
                <.listen_quiz step={step} index={@index} />
              <% step.kind == :spell -> %>
                <.spell_quiz step={step} index={@index} reveal={@reveal} />
            <% end %>
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end

  ## intro 步骤

  attr :step, :map, required: true
  attr :index, :integer, required: true

  defp intro_step(assigns) do
    ~H"""
    <div class="text-center">
      <div :if={Word.has_media?(@step.word, :img)} class="mx-auto max-w-xs overflow-hidden rounded-xl">
        <img src={img_url(@step.word)} alt={@step.word.word} class="w-full" loading="lazy" />
      </div>
      <h2 class="mt-5 text-3xl font-bold">{@step.word.word}</h2>
      <p :if={@step.word.uk} class="mt-2 text-base-content/60">
        {@step.word.uk}
        <.audio_button
          :if={Word.has_media?(@step.word, :uk)}
          id={"intro-audio-#{@index}"}
          src={audio_url(@step.word, "uk")}
          word={@step.word.word}
          autoplay
        />
      </p>
      <div class="mx-auto mt-5 max-w-md text-left">
        <.sense_list word={@step.word} />
      </div>
      <.button type="button" id="intro-done" phx-click="intro_done" variant="primary" class="mt-6">
        认识了
      </.button>
    </div>
    """
  end

  ## 四题型

  attr :step, :map, required: true
  attr :index, :integer, required: true

  defp meaning_quiz(assigns) do
    ~H"""
    <p class="text-center text-sm text-base-content/50">它是什么意思？</p>
    <h2 class="mt-4 text-center text-3xl font-bold">
      {@step.word.word}
      <.audio_button
        :if={Word.has_media?(@step.word, :uk)}
        id={"meaning-audio-#{@index}"}
        src={audio_url(@step.word, "uk")}
        word={@step.word.word}
      />
    </h2>
    <p :if={@step.word.uk} class="mt-2 text-center text-base-content/55">{@step.word.uk}</p>
    <.option_buttons
      step={@step}
      option_text={fn w -> "#{Session.sense_pos(w)} #{Session.sense_zh(w)}" end}
    />
    """
  end

  attr :step, :map, required: true
  attr :index, :integer, required: true

  defp picture_quiz(assigns) do
    example = List.first(assigns.step.word.examples) || %{}
    gap = Session.gap(example["en"] || "", assigns.step.word.word)

    assigns = assign(assigns, example: example, gap: gap)

    ~H"""
    <p class="text-center text-sm text-base-content/50">看图，补全这句话</p>
    <div
      :if={Word.has_media?(@step.word, :img)}
      class="mx-auto mt-4 max-w-xs overflow-hidden rounded-xl"
    >
      <img src={img_url(@step.word)} alt="" class="w-full" loading="lazy" />
    </div>
    <p class="mx-auto mt-4 max-w-md text-center leading-relaxed">
      <%= if @gap do %>
        {@gap.before}<span class="inline-block min-w-16 rounded bg-primary/15 px-2 text-primary/0 select-none">{@gap.hidden}</span>{@gap.after}
      <% else %>
        {@example["zh"]}
      <% end %>
    </p>
    <.option_buttons step={@step} option_text={fn w -> w.word end} />
    """
  end

  attr :step, :map, required: true
  attr :index, :integer, required: true

  defp listen_quiz(assigns) do
    ~H"""
    <p class="text-center text-sm text-base-content/50">听，是哪个词？</p>
    <div class="mt-6 flex items-center justify-center">
      <.audio_button
        id={"listen-audio-#{@index}"}
        src={audio_url(@step.word, "uk")}
        word={@step.word.word}
        autoplay
        slow
        big
      />
    </div>
    <.option_buttons step={@step} option_text={fn w -> w.word end} />
    """
  end

  attr :step, :map, required: true
  attr :index, :integer, required: true
  attr :reveal, :integer, required: true

  defp spell_quiz(assigns) do
    example = List.first(assigns.step.word.examples) || %{}
    gap = Session.gap(example["en"] || "", assigns.step.word.word)
    word = assigns.step.word.word
    revealed = String.slice(word, 0, assigns.reveal)
    blanks = String.length(word) - assigns.reveal

    assigns =
      assign(assigns,
        example: example,
        gap: gap,
        revealed: revealed,
        blanks: max(blanks, 0)
      )

    ~H"""
    <p class="text-center text-sm text-base-content/50">拼出这个词</p>
    <div
      :if={Word.has_media?(@step.word, :img)}
      class="mx-auto mt-4 max-w-xs overflow-hidden rounded-xl"
    >
      <img src={img_url(@step.word)} alt="" class="w-full" loading="lazy" />
    </div>
    <p class="mt-4 text-center text-base-content/80">
      {Session.sense_pos(@step.word)} {Session.sense_zh(@step.word)}
      <.audio_button
        :if={Word.has_media?(@step.word, :uk)}
        id={"spell-audio-#{@index}"}
        src={audio_url(@step.word, "uk")}
        word={@step.word.word}
      />
    </p>
    <p
      :if={@gap}
      class="mx-auto mt-3 max-w-md text-center text-sm leading-relaxed text-base-content/70"
    >
      {@gap.before}<span class="inline-block min-w-12 border-b-2 border-primary/50 px-1"></span>{@gap.after}
    </p>
    <p :if={@reveal > 0} class="mt-3 text-center font-mono text-lg tracking-widest text-primary">
      {@revealed}<span :for={_ <- 1..@blanks} class="text-base-content/30">·</span>
    </p>
    <.form for={%{}} id="spell-form" phx-submit="spell_answer" class="mt-5">
      <div class="flex items-center justify-center gap-2">
        <input
          type="text"
          name="spelling"
          id="spell-input"
          autocomplete="off"
          autocapitalize="off"
          spellcheck="false"
          autofocus
          class="w-56 rounded-xl border border-base-300 bg-base-100 px-4 py-2 text-center font-mono text-lg outline-none focus:border-primary"
        />
        <.button type="submit" id="spell-submit" variant="primary">确认</.button>
      </div>
    </.form>
    <div class="mt-3 text-center">
      <.button type="button" id="spell-hint" phx-click="hint" variant="text" size="sm">
        <.icon name="hero-light-bulb" class="size-4" /> 提示一个字母
      </.button>
    </div>
    """
  end

  ## 选项按钮（4 选 1）

  attr :step, :map, required: true
  attr :option_text, :any, required: true

  defp option_buttons(assigns) do
    ~H"""
    <%!-- 参数名不能用 value：按钮的 DOM value 会覆盖 phx-value-value --%>
    <div class="mx-auto mt-6 grid max-w-md gap-2">
      <button
        :for={{option, idx} <- Enum.with_index(@step.options || [])}
        type="button"
        id={"option-#{idx + 1}"}
        phx-click="answer"
        phx-value-slug={option.slug}
        class="rounded-xl border border-base-300 bg-base-100 px-4 py-3 text-left text-sm transition-all hover:border-primary hover:bg-primary/5"
      >
        <span class="mr-2 text-xs text-base-content/40">{idx + 1}</span>{@option_text.(option)}
      </button>
    </div>
    """
  end

  ## 作答反馈

  attr :step, :map, required: true
  attr :feedback, :map, required: true
  attr :index, :integer, required: true

  defp feedback_panel(assigns) do
    ~H"""
    <div class="text-center">
      <.icon
        :if={@feedback.correct}
        name="hero-check-circle"
        class="mx-auto size-12 text-success"
      />
      <.icon
        :if={!@feedback.correct}
        name="hero-x-circle"
        class="mx-auto size-12 text-error"
      />
      <p class={[
        "mt-3 text-lg font-semibold",
        if(@feedback.correct, do: "text-success", else: "text-error")
      ]}>
        {if(@feedback.correct, do: "答对了", else: "再记一次")}
      </p>
      <h2 class="mt-4 text-3xl font-bold">
        {@step.word.word}
        <.audio_button
          :if={Word.has_media?(@step.word, :uk)}
          id={"feedback-audio-#{@index}"}
          src={audio_url(@step.word, "uk")}
          word={@step.word.word}
        />
      </h2>
      <p :if={@step.word.uk} class="mt-1 text-base-content/55">{@step.word.uk}</p>
      <div class="mx-auto mt-4 max-w-md text-left">
        <.sense_list word={@step.word} />
      </div>
      <p :if={List.first(@step.word.examples)} class="mx-auto mt-4 max-w-md text-sm leading-relaxed">
        <.highlighted_sentence
          sentence={List.first(@step.word.examples)["en"]}
          word={@step.word.word}
        />
      </p>
      <.button type="button" id="continue" phx-click="continue" variant="primary" class="mt-6">
        继续
      </.button>
    </div>
    """
  end

  ## 完成页

  attr :graded, :map, required: true
  attr :new_count, :integer, required: true
  attr :review_count, :integer, required: true
  attr :seconds, :integer, required: true

  defp summary_panel(assigns) do
    stats = Session.session_stats(assigns.graded)

    wrong_slugs =
      assigns.graded
      |> Enum.filter(fn {_slug, grade} -> grade == 1 end)
      |> Enum.map(fn {slug, _grade} -> slug end)

    assigns =
      assign(assigns,
        stats: stats,
        wrong_slugs: wrong_slugs,
        wrong_param: Enum.join(wrong_slugs, ",")
      )

    ~H"""
    <div id="session-summary" class="mt-10 text-center">
      <.icon name="hero-sparkles" class="mx-auto size-14 text-primary" />
      <h2 class="mt-4 text-2xl font-bold">今天的旅程完成了</h2>

      <div class="mx-auto mt-6 grid max-w-md grid-cols-3 gap-3">
        <div class="rounded-2xl border border-base-300 bg-base-100 p-4">
          <p class="text-2xl font-semibold text-primary">{@stats.accuracy}%</p>
          <p class="mt-1 text-xs text-base-content/55">首次正确率</p>
        </div>
        <div class="rounded-2xl border border-base-300 bg-base-100 p-4">
          <p class="text-2xl font-semibold">{@new_count} + {@review_count}</p>
          <p class="mt-1 text-xs text-base-content/55">新词 + 复习</p>
        </div>
        <div class="rounded-2xl border border-base-300 bg-base-100 p-4">
          <p class="text-2xl font-semibold">
            {div(@seconds, 60)}:{rem(@seconds, 60)
            |> Integer.to_string()
            |> String.pad_leading(2, "0")}
          </p>
          <p class="mt-1 text-xs text-base-content/55">用时</p>
        </div>
      </div>

      <div :if={@wrong_slugs != []} class="mx-auto mt-6 max-w-md">
        <p class="text-sm text-base-content/60">本次错词 {length(@wrong_slugs)} 个</p>
        <div class="mt-2 flex flex-wrap justify-center gap-2">
          <.link
            :for={slug <- @wrong_slugs}
            navigate={~p"/ielts/word/#{slug}"}
            class="rounded-full bg-error/10 px-3 py-1 text-sm text-error"
          >
            {slug}
          </.link>
        </div>
        <.button
          navigate={~p"/ielts/learn?#{%{ids: @wrong_param}}"}
          id="retry-mistakes"
          variant="outline"
          size="sm"
          class="mt-4"
        >
          再练 {length(@wrong_slugs)} 个错词
        </.button>
      </div>

      <.button navigate={~p"/ielts"} id="back-today" variant="primary" class="mt-8">
        回到今日
      </.button>
    </div>
    """
  end
end
