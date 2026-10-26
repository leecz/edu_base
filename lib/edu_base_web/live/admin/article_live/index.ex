defmodule EduBaseWeb.Admin.ArticleLive.Index do
  @moduledoc """
  管理端 · 文章管理：列表（按学科过滤）、新建/编辑/删除文章。
  正文为 Markdown；勾选「默写」后前台详情页提供默写练习入口。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Articles
  alias EduBase.Articles.Article

  @subjects [{"english", "英语"}, {"chinese", "语文"}, {"math", "数学"}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "文章管理")
     |> assign(:editing, nil)
     |> assign(:article_form, nil)
     |> assign(:viewing, nil)
     |> assign(:preview_html, nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    subject =
      if params["subject"] in ~w(english chinese math), do: params["subject"], else: nil

    {:noreply,
     socket
     |> assign(:subject, subject)
     |> assign(:rows, list_rows(subject))}
  end

  @impl true
  def handle_event("new_article", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing, :new)
     |> assign(
       :article_form,
       to_form(article_params(%Article{subject: socket.assigns.subject || "english"}),
         as: :article
       )
     )}
  end

  def handle_event("edit_article", %{"id" => id}, socket) do
    article = Articles.get_article!(id)

    {:noreply,
     socket
     |> assign(:viewing, nil)
     |> assign(:editing, article)
     |> assign(:article_form, to_form(article_params(article), as: :article))}
  end

  def handle_event("view_article", %{"id" => id}, socket) do
    article = Articles.get_article!(id)

    {:noreply,
     socket
     |> assign(:editing, nil)
     |> assign(:article_form, nil)
     |> assign(:viewing, article)
     |> assign(:preview_html, Articles.render_markdown(article.content))}
  end

  def handle_event("close_preview", _params, socket) do
    {:noreply, assign(socket, viewing: nil, preview_html: nil)}
  end

  def handle_event("cancel_form", _params, socket) do
    {:noreply, assign(socket, editing: nil, article_form: nil)}
  end

  def handle_event("save_article", %{"article" => params}, socket) do
    params = normalize_params(params)

    result =
      case socket.assigns.editing do
        :new -> Articles.create_article(params)
        %Article{} = article -> Articles.update_article(article, params)
      end

    case result do
      {:ok, article} ->
        {:noreply,
         socket
         |> assign(:editing, nil)
         |> assign(:article_form, nil)
         |> assign(:rows, list_rows(socket.assigns.subject))
         |> put_flash(:info, "文章「#{article.title}」已保存")}

      {:error, changeset} ->
        message = changeset |> Ecto.Changeset.traverse_errors(fn {msg, _} -> msg end) |> inspect()
        {:noreply, put_flash(socket, :error, "保存失败：#{message}")}
    end
  end

  def handle_event("delete_article", %{"id" => id}, socket) do
    article = Articles.get_article!(id)
    {:ok, _} = Articles.delete_article(article)

    {:noreply,
     socket
     |> assign(:rows, list_rows(socket.assigns.subject))
     |> assign(:editing, nil)
     |> assign(:viewing, nil)
     |> put_flash(:info, "文章「#{article.title}」已删除")}
  end

  defp list_rows(nil), do: Articles.list_all_articles()

  defp list_rows(subject) do
    Articles.list_all_articles() |> Enum.filter(&(&1.subject == subject))
  end

  defp article_params(article) do
    %{
      "title" => article.title,
      "summary" => article.summary,
      "subject" => article.subject,
      "content" => article.content,
      "dictation_enabled" => article.dictation_enabled,
      "published" => article.published,
      "position" => article.position
    }
  end

  defp normalize_params(params) do
    params
    |> Map.update("summary", nil, fn
      "" -> nil
      value -> value
    end)
    |> then(fn params ->
      if params["position"] in [nil, ""], do: Map.delete(params, "position"), else: params
    end)
  end

  defp subject_label(subject) do
    @subjects |> Enum.find_value(subject, fn {key, label} -> if key == subject, do: label end)
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :subjects, @subjects)

    ~H"""
    <div>
      <.header>
        文章管理
        <:subtitle>Markdown 正文的分学科阅读材料；勾选「默写」后前台提供默写练习</:subtitle>
        <:actions>
          <.button id="new-article" phx-click="new_article" variant="primary" size="sm">
            <.icon name="hero-plus" class="size-4" /> 新建文章
          </.button>
        </:actions>
      </.header>

      <div class="mt-6 flex gap-2" id="subject-filter">
        <.button
          patch={~p"/admin/articles"}
          size="sm"
          variant={if(@subject == nil, do: "primary", else: "outline")}
        >
          全部
        </.button>
        <.button
          :for={{key, label} <- @subjects}
          patch={~p"/admin/articles?#{%{subject: key}}"}
          size="sm"
          variant={if(@subject == key, do: "primary", else: "outline")}
        >
          {label}
        </.button>
      </div>

      <.drawer
        id="article-drawer"
        show={@editing != nil}
        size="lg"
        title={if(@editing == :new, do: "新建文章", else: "编辑文章")}
        on_cancel={JS.push("cancel_form")}
      >
        <.form for={@article_form} id="article-form" phx-submit="save_article" class="grid gap-4">
          <.input field={@article_form[:title]} type="text" label="标题" required />
          <.input
            field={@article_form[:summary]}
            type="textarea"
            label="摘要（列表页展示）"
            rows="2"
          />
          <.input
            field={@article_form[:subject]}
            type="select"
            label="学科"
            options={@subjects |> Enum.map(fn {k, l} -> {l, k} end)}
          />
          <.input
            field={@article_form[:content]}
            type="textarea"
            label="正文（Markdown）"
            rows="14"
            required
          />
          <.input field={@article_form[:position]} type="number" label="排序（小的在前）" />
          <.input
            field={@article_form[:dictation_enabled]}
            type="checkbox"
            label="提供默写练习（逐词输入英文，建议仅英语文章开启）"
          />
          <.input
            field={@article_form[:published]}
            type="checkbox"
            label="发布（取消勾选则前台不可见）"
          />
        </.form>
        <:footer>
          <.button type="button" phx-click="cancel_form" variant="text" size="sm">取消</.button>
          <.button
            type="submit"
            form="article-form"
            variant="primary"
            size="sm"
            phx-disable-with="保存中…"
          >
            保存
          </.button>
        </:footer>
      </.drawer>

      <.drawer
        :if={@viewing}
        id="article-preview"
        show={true}
        size="lg"
        title={@viewing.title}
        on_cancel={JS.push("close_preview")}
      >
        <div class="flex flex-wrap items-center gap-2">
          <span class="badge badge-ghost badge-sm">{subject_label(@viewing.subject)}</span>
          <span :if={@viewing.dictation_enabled} class="badge badge-primary badge-sm">
            可默写
          </span>
          <span class={[
            "badge badge-sm",
            if(@viewing.published, do: "badge-success", else: "badge-ghost")
          ]}>
            {if(@viewing.published, do: "已发布", else: "草稿")}
          </span>
          <span class="text-xs text-base-content/50">
            排序 {@viewing.position} · 更新于 {Calendar.strftime(@viewing.updated_at, "%Y-%m-%d %H:%M")}
          </span>
        </div>
        <p :if={@viewing.summary} class="mt-3 text-sm text-base-content/60">
          {@viewing.summary}
        </p>
        <article
          id="article-preview-content"
          class={[
            "mt-4 border-t border-base-300 pt-4 leading-relaxed text-base-content/90",
            "[&_h1]:mt-6 [&_h1]:text-xl [&_h1]:font-bold",
            "[&_h2]:mt-6 [&_h2]:text-lg [&_h2]:font-bold",
            "[&_h3]:mt-4 [&_h3]:font-semibold",
            "[&_p]:my-3 [&_ul]:my-3 [&_ul]:list-disc [&_ul]:pl-6",
            "[&_ol]:my-3 [&_ol]:list-decimal [&_ol]:pl-6",
            "[&_blockquote]:border-l-4 [&_blockquote]:border-base-300 [&_blockquote]:pl-4 [&_blockquote]:text-base-content/60",
            "[&_code]:rounded [&_code]:bg-base-200 [&_code]:px-1 [&_code]:py-0.5 [&_code]:text-sm",
            "[&_pre]:my-3 [&_pre]:overflow-x-auto [&_pre]:rounded-xl [&_pre]:bg-base-200 [&_pre]:p-4",
            "[&_a]:text-primary [&_a]:underline",
            "[&_table]:my-3 [&_table]:w-full [&_th]:py-1 [&_th]:text-left [&_td]:py-1"
          ]}
        >
          {Phoenix.HTML.raw(@preview_html)}
        </article>
        <:footer>
          <.button
            :if={@viewing.published}
            href={~p"/articles/#{@viewing.id}"}
            target="_blank"
            variant="text"
            size="sm"
          >
            前台打开
          </.button>
          <.button
            type="button"
            id="preview-edit"
            phx-click="edit_article"
            phx-value-id={@viewing.id}
            variant="primary"
            size="sm"
          >
            编辑
          </.button>
        </:footer>
      </.drawer>

      <div class="mt-6">
        <.table
          id="articles-table"
          rows={@rows}
          row_id={fn article -> "article-#{article.id}" end}
        >
          <:col :let={article} label="标题">
            <span class="font-medium">{article.title}</span>
            <p
              :if={article.summary}
              class="mt-0.5 line-clamp-1 max-w-xs text-xs text-base-content/50"
            >
              {article.summary}
            </p>
          </:col>
          <:col :let={article} label="学科">
            <span class="badge badge-ghost badge-sm">{subject_label(article.subject)}</span>
          </:col>
          <:col :let={article} label="默写">
            <.icon
              :if={article.dictation_enabled}
              name="hero-pencil-square"
              class="size-4 text-primary"
            />
          </:col>
          <:col :let={article} label="状态">
            <span class={[
              "badge badge-sm",
              if(article.published, do: "badge-success", else: "badge-ghost")
            ]}>
              {if(article.published, do: "已发布", else: "草稿")}
            </span>
          </:col>
          <:col :let={article} label="排序" class="tabular-nums">{article.position}</:col>
          <:col :let={article} label="更新时间" class="text-xs text-base-content/50">
            {Calendar.strftime(article.updated_at, "%Y-%m-%d %H:%M")}
          </:col>
          <:action :let={article}>
            <.button
              id={"view-#{article.id}"}
              phx-click="view_article"
              phx-value-id={article.id}
              variant="text"
              size="xs"
            >
              查看
            </.button>
            <.button
              id={"edit-#{article.id}"}
              phx-click="edit_article"
              phx-value-id={article.id}
              variant="text"
              size="xs"
            >
              编辑
            </.button>
            <.button
              id={"delete-#{article.id}"}
              phx-click="delete_article"
              phx-value-id={article.id}
              data-confirm={"确定删除「#{article.title}」？"}
              variant="text"
              size="xs"
              status="danger"
            >
              删除
            </.button>
          </:action>
          <:empty>还没有文章，点击「新建文章」</:empty>
        </.table>
      </div>
    </div>
    """
  end
end
