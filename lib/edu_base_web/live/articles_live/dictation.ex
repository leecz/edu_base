defmodule EduBaseWeb.ArticlesLive.Dictation do
  @moduledoc """
  文章默写练习：与新概念课文默写共用 Dictation hook（assets/js/dictation.js）。
  句子由 Articles.dictation_sentences/1 从 Markdown 正文切分。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Accounts.User
  alias EduBase.Articles
  alias EduBase.Study

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, session: nil, article_item: nil)}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    article = Articles.get_published_article!(id)

    if article.dictation_enabled do
      {:noreply,
       socket
       |> assign(:page_title, "默写练习 · #{article.title}")
       |> assign(:article, article)
       |> assign(:sentences, Articles.dictation_sentences(article))
       |> maybe_start_session(article)}
    else
      {:noreply,
       socket
       |> put_flash(:error, "该文章未开启默写练习")
       |> push_navigate(to: ~p"/articles/#{article.id}")}
    end
  end

  # 登录用户： upsert 文章学习项并开启默写会话；匿名用户可正常练习但不落库。
  # 仅在 websocket 已连接时创建，避免初始 HTTP 渲染产生空会话。
  defp maybe_start_session(socket, article) do
    if connected?(socket) and is_nil(socket.assigns.session) do
      case socket.assigns.current_scope && socket.assigns.current_scope.user do
        %User{} = user ->
          {:ok, item} =
            Study.upsert_item("article", to_string(article.id), %{
              "title" => article.title,
              "subject" => article.subject
            })

          {:ok, session} = Study.start_session(user, "dictation", article.subject)

          socket
          |> assign(:article_item, item)
          |> assign(:session, session)

        _ ->
          socket
      end
    else
      socket
    end
  end

  @impl true
  def handle_event("sentence_done", params, socket) do
    case {socket.assigns.session, socket.assigns.article_item} do
      {%Study.Session{} = session, %EduBase.Learning.Item{} = item} ->
        user = socket.assigns.current_scope.user

        {:ok, attempt} =
          Study.record_attempt(
            session,
            user,
            item,
            %{
              user_input: params["user_input"],
              evaluation_detail: %{"index" => params["index"], "english" => params["english"]}
            },
            %{
              mistakes: params["mistakes"] || 0,
              hints: params["hints"] || 0,
              skipped: params["skipped"] || false,
              duration_ms: params["duration_ms"],
              word_count: params["word_count"]
            }
          )

        socket =
          if attempt.rating == 1 do
            case EduBase.Cognitive.gap_rescue(user, item) do
              [] ->
                socket

              gaps ->
                names = Enum.map_join(gaps, "、", & &1.node.name)
                put_flash(socket, :info, "检测到先修知识薄弱：#{names}，已加入今日复习")
            end
          else
            socket
          end

        {:noreply, socket}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("finish", _params, socket) do
    if session = socket.assigns.session do
      Study.complete_session(session)
      sync_article_memory(socket, session)
    end

    {:noreply, socket}
  end

  # 默写完成后，若文章已加入学习，用整篇平均评级推进记忆调度
  defp sync_article_memory(socket, session) do
    with %User{} = user <- socket.assigns.current_scope && socket.assigns.current_scope.user,
         %EduBase.Learning.Item{} = item <- socket.assigns.article_item,
         %EduBase.Cognitive.ItemMemory{} = memory <-
           EduBase.Cognitive.get_memory(user, item),
         %{attempts: attempts, avg_rating: avg} when attempts > 0 <-
           Study.session_stats(session.id) do
      rating = avg |> Kernel.round() |> max(1) |> min(4)
      EduBase.Cognitive.record_review(memory, rating)
    else
      _ -> :ok
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <div class="flex flex-wrap items-center gap-3">
          <.link
            navigate={~p"/articles/#{@article.id}"}
            class="inline-flex items-center gap-1 text-sm text-base-content/60 transition-colors hover:text-primary"
          >
            <.icon name="hero-arrow-left" class="size-4" /> 返回文章
          </.link>
          <span class="text-sm font-semibold text-base-content">
            {@article.title}
          </span>
        </div>

        <%= if @sentences == [] do %>
          <p class="mt-16 text-center text-base-content/60">
            正文没有可默写的英文句子，请返回文章阅读。
          </p>
        <% else %>
          <div
            id="dictation-app"
            phx-hook="Dictation"
            phx-update="ignore"
            data-sentences={Jason.encode!(@sentences)}
            class="mt-8"
          >
            <div class="flex flex-wrap items-center gap-2">
              <span data-progress class="text-sm font-medium tabular-nums text-base-content/60"></span>
              <div class="ml-auto flex items-center gap-2">
                <.button type="button" data-sound variant="outline" size="sm">音效：开</.button>
                <.button type="button" data-hint variant="outline" size="sm">提示</.button>
                <.button type="button" data-skip variant="outline" size="sm">跳过</.button>
              </div>
            </div>

            <div data-playground class="mt-8">
              <p class="text-sm font-semibold text-base-content/50 tracking-wide">中文</p>
              <p data-cn class="mt-2 text-xl leading-relaxed"></p>

              <p class="mt-8 text-sm font-semibold text-base-content/50 tracking-wide">
                默写英文（空格跳到下一个单词）
              </p>
              <div data-words class="mt-4 flex flex-wrap items-end gap-x-3 gap-y-5"></div>

              <p
                data-result
                class="mt-8 hidden rounded-xl bg-success/10 px-4 py-3 text-lg font-medium text-success"
              >
              </p>

              <div class="mt-6 hidden" data-next-wrap>
                <.button type="button" data-next variant="primary">下一句</.button>
              </div>
            </div>

            <div data-done class="mt-16 hidden text-center">
              <div class="text-5xl">🎉</div>
              <h2 class="mt-4 text-2xl font-bold">本篇默写完成！</h2>
              <p data-stats class="mt-2 text-base-content/60"></p>
              <div class="mt-6 flex items-center justify-center gap-3">
                <.button type="button" data-restart variant="primary">再来一遍</.button>
                <.button navigate={~p"/articles/#{@article.id}"} variant="outline">
                  返回文章
                </.button>
              </div>
            </div>
          </div>
        <% end %>
      </div>
    </Layouts.app>
    """
  end
end
