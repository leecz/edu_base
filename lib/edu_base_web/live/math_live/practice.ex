defmodule EduBaseWeb.MathLive.Practice do
  @moduledoc """
  技巧练习 / 通关测试页。

  出题与作答交互由客户端 hook `.MathPractice`（assets/js/math_practice.js）完成：
  参数化技巧用原项目 qgen 每轮随机 8 题，静态技巧从题库抽样。
  每次作答 `pushEvent("answer")` 落库（Study.Attempt + 薄弱点），
  全部答完 `pushEvent("finish")`，通关模式由服务端判定是否融会贯通。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Accounts.User
  alias EduBase.Math
  alias EduBase.Study

  @impl true
  def mount(%{"code" => code} = params, _session, socket) do
    user = socket.assigns.current_scope && socket.assigns.current_scope.user
    mode = if params["mode"] == "gate", do: "gate", else: "practice"

    try do
      technique = Math.get_technique_by_code!(code)
      %{stages: stages} = Math.path(user)

      entry =
        stages
        |> Enum.flat_map(& &1.grades)
        |> Enum.flat_map(& &1.entries)
        |> Enum.find(&(&1.technique.code == code))

      if entry.status == :locked do
        {:ok,
         socket
         |> put_flash(:error, "先掌握「#{entry.prereq_name}」才能解锁本技巧")
         |> push_navigate(to: ~p"/math")}
      else
        {:ok,
         socket
         |> assign(:page_title, "#{technique.name} · #{mode_label(mode)}")
         |> assign(:technique, technique)
         |> assign(:mode, mode)
         |> assign(:entry, entry)
         |> assign(:item, nil)
         |> assign(:session, nil)
         |> maybe_start_session(user, technique, mode)}
      end
    rescue
      Ecto.NoResultsError ->
        {:ok,
         socket
         |> put_flash(:error, "技巧不存在")
         |> push_navigate(to: ~p"/math")}
    end
  end

  defp mode_label("gate"), do: "通关测试"
  defp mode_label(_), do: "自由练习"

  # 登录用户在 websocket 连接后开启会话；匿名用户可正常练习但不落库
  defp maybe_start_session(socket, user, technique, mode) do
    if connected?(socket) and match?(%User{}, user) do
      {:ok, item} =
        Study.upsert_item("math_technique", technique.code, %{
          "name" => technique.name,
          "stage" => technique.stage,
          "grade" => technique.grade
        })

      {:ok, session} = Study.start_session(user, mode, "math")

      socket
      |> assign(:item, item)
      |> assign(:session, session)
    else
      socket
    end
  end

  @impl true
  def handle_event("answer", params, socket) do
    case {socket.assigns.session, socket.assigns.item} do
      {%Study.Session{}, %EduBase.Learning.Item{}} ->
        user = socket.assigns.current_scope.user
        technique = socket.assigns.technique
        correct? = params["correct"] == true

        {:ok, _attempt} =
          Study.record_attempt(
            socket.assigns.session,
            user,
            socket.assigns.item,
            %{
              user_input: params["chosen"],
              evaluation_detail: %{
                "question" => params["question"],
                "chosen" => params["chosen"],
                "answer" => params["answer"],
                "level" => params["level"],
                "point" => params["point"]
              }
            },
            %{
              mistakes: if(correct?, do: 0, else: 1),
              hints: 0,
              skipped: false,
              duration_ms: params["duration_ms"],
              word_count: 1
            }
          )

        Math.record_weak_result(user, technique, correct?, socket.assigns.mode)

        {:noreply, socket}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("finish", %{"correct" => correct, "total" => total}, socket) do
    if session = socket.assigns.session do
      Study.complete_session(session)
    end

    user = socket.assigns.current_scope && socket.assigns.current_scope.user

    if socket.assigns.mode == "gate" do
      result = Math.gate_result(user, socket.assigns.technique, correct, total)

      payload =
        case result do
          {:pass, next} ->
            %{
              pass: true,
              next_code: next && next.code,
              next_name: next && next.name
            }

          {:fail, weak_remaining} ->
            %{pass: false, weak_remaining: weak_remaining}
        end

      {:noreply, push_event(socket, "gate_result", payload)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <div class="mb-6">
          <.link
            navigate={~p"/math/#{@technique.code}"}
            class="text-sm text-base-content/60 hover:text-primary"
          >
            ← {@technique.name}
          </.link>
        </div>

        <.header>
          {@technique.name} · {mode_label(@mode)}
          <:subtitle>
            <%= if @mode == "gate" do %>
              全部答对才能融会贯通、解锁下一技巧（正确率 ≥ 80% 且薄弱点清零）
            <% else %>
              随手练，做错自动记入薄弱点；连对 2 轮可消除
            <% end %>
          </:subtitle>
        </.header>

        <div
          id="math-practice"
          phx-hook="MathPractice"
          phx-update="ignore"
          data-tech={@technique.code}
          data-mode={@mode}
          data-questions={Jason.encode!(@technique.questions)}
          class="mt-6"
        >
        </div>
      </div>
    </Layouts.app>
    """
  end
end
