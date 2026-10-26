defmodule EduBase.Articles do
  @moduledoc """
  文章模块：Markdown 正文的分学科阅读材料，支持「加入学习」与可选的默写练习。
  """

  import Ecto.Query

  alias EduBase.Articles.Article
  alias EduBase.Repo

  ## 前台

  @doc "已发布文章列表，可按学科过滤，按 position / id 排序"
  def list_articles(subject \\ nil) do
    Article
    |> where([a], a.published)
    |> maybe_filter_subject(subject)
    |> order_by([a], asc: a.position, asc: a.id)
    |> Repo.all()
  end

  @doc "取一篇已发布文章，未发布视为不存在"
  def get_published_article!(id) do
    Article
    |> where([a], a.published)
    |> Repo.get!(id)
  end

  ## 管理端

  def list_all_articles do
    Article
    |> order_by([a], asc: a.subject, asc: a.position, asc: a.id)
    |> Repo.all()
  end

  def get_article!(id), do: Repo.get!(Article, id)

  def create_article(attrs) do
    %Article{}
    |> Article.changeset(attrs)
    |> Repo.insert()
  end

  def update_article(%Article{} = article, attrs) do
    article
    |> Article.changeset(attrs)
    |> Repo.update()
  end

  def delete_article(%Article{} = article), do: Repo.delete(article)

  ## 渲染与默写

  @doc "Markdown 正文渲染为安全 HTML（sanitize 后可直接 raw 输出）"
  def render_markdown(content) do
    MDEx.to_html!(content || "",
      extension: [table: true, strikethrough: true, autolink: true],
      sanitize: MDEx.Document.default_sanitize_options()
    )
  end

  @doc """
  把 Markdown 正文切成默写句列表（与新概念课文默写同构）。

  剥离 Markdown 标记后按行、再按句末标点切分；无英文单词的句子
  由前端默写组件自行过滤，这里不做学科判断。
  """
  def dictation_sentences(%Article{content: content}) do
    content
    |> strip_markdown()
    |> String.split("\n")
    |> Enum.map(&strip_line_marker/1)
    |> Enum.flat_map(&split_sentences/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.map(&%{"english" => &1, "chinese" => ""})
  end

  defp strip_markdown(text) do
    text
    |> String.replace(~r/```.*?```/s, " ")
    |> String.replace(~r/`([^`]*)`/, "\\1")
    |> String.replace(~r/!\[([^\]]*)\]\([^)]*\)/, "\\1")
    |> String.replace(~r/\[([^\]]*)\]\([^)]*\)/, "\\1")
    |> String.replace(~r/\*\*(.+?)\*\*/, "\\1")
    |> String.replace(~r/__(.+?)__/, "\\1")
    |> String.replace(~r/(\*|_)(.+?)\1/, "\\2")
  end

  defp strip_line_marker(line) do
    line
    |> String.replace(~r/^\s{0,3}\#{1,6}\s+/, "")
    |> String.replace(~r/^\s*(?:[-*+]|\d+\.)\s+/, "")
    |> String.replace(~r/^\s*>\s?/, "")
  end

  # 英文句末标点后跟空白才切；中文 。！？… 直接切
  defp split_sentences(line) do
    Regex.split(~r/(?<=[.!?])\s+|(?<=[。！？…])/u, line)
  end

  defp maybe_filter_subject(query, subject) when subject in ~w(english chinese math) do
    where(query, [a], a.subject == ^subject)
  end

  defp maybe_filter_subject(query, _), do: query
end
