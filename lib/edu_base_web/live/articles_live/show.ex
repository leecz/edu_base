defmodule EduBaseWeb.ArticlesLive.Show do
  use EduBaseWeb, :live_view

  alias EduBase.Accounts.User
  alias EduBase.Articles
  alias EduBase.Cognitive

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    article = Articles.get_published_article!(id)

    {:noreply,
     socket
     |> assign(:page_title, article.title)
     |> assign(:article, article)
     |> assign(:content_html, Articles.render_markdown(article.content))
     |> assign(:article_learned, learned?(socket, article))}
  end

  @impl true
  def handle_event("toggle_learn", %{"type" => "article", "ref_key" => ref_key}, socket) do
    with %User{} = user <- current_user(socket),
         true <- ref_key == to_string(socket.assigns.article.id) do
      article = socket.assigns.article

      payload = %{
        "title" => article.title,
        "subject" => article.subject,
        "summary" => article.summary
      }

      {:ok, action} = Cognitive.toggle_item(user, "article", ref_key, payload)

      {:noreply,
       socket
       |> assign(:article_learned, action == :added)
       |> put_flash(:info, if(action == :added, do: "已加入学习", else: "已移出学习"))}
    else
      _ -> {:noreply, socket}
    end
  end

  defp learned?(socket, article) do
    case current_user(socket) do
      nil -> nil
      user -> Cognitive.learning?(user, "article", to_string(article.id))
    end
  end

  defp current_user(socket) do
    socket.assigns.current_scope && socket.assigns.current_scope.user
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <div class="flex flex-wrap items-center gap-3">
          <.link
            navigate={~p"/articles"}
            class="inline-flex items-center gap-1 text-sm text-base-content/60 transition-colors hover:text-primary"
          >
            <.icon name="hero-arrow-left" class="size-4" /> 返回文章列表
          </.link>
        </div>

        <div class="mt-6 flex flex-wrap items-start justify-between gap-3">
          <div>
            <div class="flex items-center gap-2">
              <span class="rounded-full bg-primary/10 px-3 py-1 text-xs font-medium text-primary">
                {subject_label(@article.subject)}
              </span>
            </div>
            <h1 class="mt-3 text-2xl font-bold">{@article.title}</h1>
            <p :if={@article.summary} class="mt-2 text-sm text-base-content/60">
              {@article.summary}
            </p>
          </div>
          <div class="flex shrink-0 items-center gap-2">
            <.button
              :if={@article.dictation_enabled}
              navigate={~p"/articles/#{@article.id}/dictation"}
              id="dictation-link"
              variant="primary"
              size="sm"
            >
              <.icon name="hero-pencil-square" class="size-4" /> 默写练习
            </.button>
            <.learn_button
              type="article"
              ref_key={to_string(@article.id)}
              learned={@article_learned}
            />
          </div>
        </div>

        <article
          id="article-content"
          class={[
            "mt-8 leading-relaxed text-base-content/90",
            "[&_h1]:mt-8 [&_h1]:text-2xl [&_h1]:font-bold",
            "[&_h2]:mt-8 [&_h2]:text-xl [&_h2]:font-bold",
            "[&_h3]:mt-6 [&_h3]:text-lg [&_h3]:font-semibold",
            "[&_p]:my-4 [&_ul]:my-4 [&_ul]:list-disc [&_ul]:pl-6",
            "[&_ol]:my-4 [&_ol]:list-decimal [&_ol]:pl-6",
            "[&_blockquote]:border-l-4 [&_blockquote]:border-base-300 [&_blockquote]:pl-4 [&_blockquote]:text-base-content/60",
            "[&_code]:rounded [&_code]:bg-base-200 [&_code]:px-1 [&_code]:py-0.5 [&_code]:text-sm",
            "[&_pre]:my-4 [&_pre]:overflow-x-auto [&_pre]:rounded-xl [&_pre]:bg-base-200 [&_pre]:p-4",
            "[&_a]:text-primary [&_a]:underline",
            "[&_table]:my-4 [&_table]:w-full [&_th]:py-1 [&_th]:text-left [&_td]:py-1",
            "[&_hr]:my-8 [&_hr]:border-base-300"
          ]}
        >
          {Phoenix.HTML.raw(@content_html)}
        </article>
      </div>
    </Layouts.app>
    """
  end

  defp subject_label(subject) do
    case subject do
      "english" -> "英语"
      "chinese" -> "语文"
      "math" -> "数学"
      other -> other
    end
  end
end
