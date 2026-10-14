defmodule EduBase.Poetry do
  @moduledoc """
  诗词查询：按标题、作者、正文搜索（数据源：chinese-poetry 开源项目）。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Poetry.Poem
  alias EduBase.Poetry.Pinyin

  @search_limit 50

  @doc """
  每页默认返回的条数（「加载更多」分页的页大小）。
  """
  def page_size, do: @search_limit

  @doc """
  Searches poems by title, author or content.

  `scope` 为 `:author` 时只按作者搜索，默认 `:all` 搜索全部字段。
  支持 `:limit` / `:offset` 选项做分页（默认取前 #{@search_limit} 条）。

  支持多关键词：按空格拆分后每个关键词都须命中（AND），
  单个关键词匹配标题 / 作者 / 正文任一字段即可（OR）。
  例如「李白 静夜思」命中作者为李白且标题含静夜思的诗。

  基于 pg_trgm：LIKE 匹配由 GIN 三元组索引加速，同档内按
  `similarity/2` 相似度打分排序。

  排序：标题精确匹配 > 作者精确匹配 > 标题包含 > 作者包含 > 正文包含，
  同档按相似度降序、标题升序；`:author` 范围下作者精确匹配优先，
  同档按相似度降序、作者和标题升序。
  """
  def search(raw_query, scope \\ :all, opts \\ []) when is_binary(raw_query) do
    case String.trim(raw_query) do
      "" ->
        []

      query ->
        terms = String.split(query, ~r/\s+/, trim: true)
        limit = Keyword.get(opts, :limit, @search_limit)
        offset = Keyword.get(opts, :offset, 0)

        terms
        |> match_query(scope)
        |> order_results(query, scope)
        |> limit(^limit)
        |> offset(^offset)
        |> Repo.all()
    end
  end

  @doc """
  返回匹配的总条数，参数与 `search/3` 相同。
  """
  def count(raw_query, scope \\ :all) when is_binary(raw_query) do
    case String.trim(raw_query) do
      "" ->
        0

      query ->
        query
        |> String.split(~r/\s+/, trim: true)
        |> match_query(scope)
        |> Repo.aggregate(:count)
    end
  end

  @doc """
  返回随机一页诗词（默认打开页面时展示）。

  表较大，用 id 区间抽样避免全表随机排序。
  """
  def random_page(limit \\ @search_limit) do
    case Repo.aggregate(Poem, :max, :id) do
      nil ->
        []

      max_id ->
        start = :rand.uniform(max(max_id - limit, 1))

        Repo.all(from p in Poem, where: p.id >= ^start, order_by: [asc: p.id], limit: ^limit)
    end
  end

  defp match_query(terms, :author) do
    Enum.reduce(terms, Poem, fn term, acc ->
      from p in acc, where: like(p.author, ^"%#{escape_like(term)}%")
    end)
  end

  defp match_query(terms, _all) do
    Enum.reduce(terms, Poem, fn term, acc ->
      pattern = "%" <> escape_like(term) <> "%"

      from p in acc,
        where:
          like(p.title, ^pattern) or like(p.author, ^pattern) or
            like(p.content, ^pattern) or like(p.searchable, ^pattern)
    end)
  end

  defp order_results(queryable, query, :author) do
    from p in queryable,
      order_by: [
        asc: fragment("CASE WHEN ? = ? THEN 0 ELSE 1 END", p.author, ^query),
        desc: fragment("similarity(?, ?)", p.author, ^query),
        asc: p.author,
        asc: p.title
      ]
  end

  defp order_results(queryable, query, _all) do
    full_pattern = "%" <> escape_like(query) <> "%"

    from p in queryable,
      order_by: [
        asc:
          fragment(
            """
            CASE WHEN ? = ? THEN 0 WHEN ? = ? THEN 1 WHEN ? LIKE ? THEN 2
            WHEN ? LIKE ? THEN 3 ELSE 4 END
            """,
            p.title,
            ^query,
            p.author,
            ^query,
            p.title,
            ^full_pattern,
            p.author,
            ^full_pattern
          ),
        desc: fragment("similarity(?, ?)", p.searchable, ^query),
        asc: p.title
      ]
  end

  @doc """
  将正文与拼音按行、逐字对齐，返回 `[[{字, 带声调拼音 | nil}]]`。

  拼音数据与正文按行对应，行内 token 与字符（含标点）一一对应；
  标点等非音节 token 的拼音为 nil。行数或字数不一致时多余的字拼音为 nil。
  """
  def aligned_lines(content, pinyin) when is_binary(content) and is_binary(pinyin) do
    pinyin_tokens =
      pinyin
      |> String.split("\n", trim: true)
      |> Enum.map(&String.split(&1, " ", trim: true))

    content
    |> String.split("\n", trim: true)
    |> Enum.map(&String.graphemes/1)
    |> Enum.with_index()
    |> Enum.map(fn {chars, index} ->
      tokens = Enum.at(pinyin_tokens, index, [])
      padded = tokens ++ List.duplicate(nil, length(chars))

      Enum.zip_with(chars, padded, fn char, token ->
        {char, tone_marked(token)}
      end)
    end)
  end

  defp tone_marked(nil), do: nil

  defp tone_marked(token) do
    if Regex.match?(~r/[1-5]$/, token), do: Pinyin.with_tone_marks(token), else: nil
  end

  defp escape_like(text) do
    String.replace(text, ~r/[%_\\]/, fn char -> "\\" <> char end)
  end
end
