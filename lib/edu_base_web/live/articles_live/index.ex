defmodule EduBaseWeb.ArticlesLive.Index do
  use EduBaseWeb, :live_view

  alias EduBase.Articles

  @subjects [{"english", "英语"}, {"chinese", "语文"}, {"math", "数学"}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    subject = if params["subject"] in ~w(english chinese math), do: params["subject"], else: nil

    {:noreply,
     socket
     |> assign(:page_title, "文章阅读")
     |> assign(:subject, subject)
     |> assign(:subjects, @subjects)
     |> assign(:articles, Articles.list_articles(subject))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-4xl">
        <.header>
          文章阅读
          <:subtitle>分学科阅读材料 · Markdown 排版 · 部分文章支持默写练习</:subtitle>
        </.header>

        <div class="mt-6 flex flex-wrap items-center gap-2">
          <.button
            patch={~p"/articles"}
            size="sm"
            variant={if(@subject == nil, do: "primary", else: "outline")}
          >
            全部
          </.button>
          <.button
            :for={{key, label} <- @subjects}
            patch={~p"/articles?subject=#{key}"}
            size="sm"
            variant={if(@subject == key, do: "primary", else: "outline")}
          >
            {label}
          </.button>
        </div>

        <div :if={@articles == []} class="mt-12 text-center text-base-content/50">
          暂无文章，请先在后台「文章管理」中添加。
        </div>

        <div id="article-list" class="mt-8 grid gap-6 sm:grid-cols-2">
          <.link
            :for={article <- @articles}
            navigate={~p"/articles/#{article.id}"}
            id={"article-#{article.id}"}
            class={[
              "group rounded-2xl border border-base-300 bg-base-100 p-6 shadow-sm",
              "transition-all duration-300 hover:-translate-y-0.5 hover:border-primary hover:shadow-md"
            ]}
          >
            <div class="flex items-center gap-2">
              <span class="rounded-full bg-primary/10 px-3 py-1 text-xs font-medium text-primary">
                {subject_label(article.subject)}
              </span>
              <span
                :if={article.dictation_enabled}
                class="inline-flex items-center gap-1 rounded-full bg-base-200 px-3 py-1 text-xs text-base-content/60"
              >
                <.icon name="hero-pencil-square" class="size-3" /> 可默写
              </span>
            </div>
            <h2 class="mt-4 text-lg font-bold group-hover:text-primary">{article.title}</h2>
            <p :if={article.summary} class="mt-2 line-clamp-2 text-sm text-base-content/60">
              {article.summary}
            </p>
            <div class="mt-5 flex items-center justify-end">
              <span class="inline-flex items-center gap-1 text-sm font-semibold text-primary">
                开始阅读
                <.icon
                  name="hero-arrow-right"
                  class="size-4 transition-transform duration-300 group-hover:translate-x-1"
                />
              </span>
            </div>
          </.link>
        </div>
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
