defmodule EduBase.Dictionary.English do
  @moduledoc """
  英汉词典查询（数据源：ECDICT）。

  搜索大小写不敏感（citext）：精确匹配 > 前缀匹配 > 模糊匹配，
  前缀与模糊结果按当代语料库词频（frq，越小越常用）排序。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Dictionary.English.Word

  @search_limit 50

  # ECDICT exchange 字段类型码 → 中文标签
  @exchange_labels %{
    "p" => "过去式",
    "d" => "过去分词",
    "i" => "现在分词",
    "3" => "第三人称单数",
    "s" => "复数",
    "r" => "比较级",
    "t" => "最高级",
    "0" => "原型",
    "1" => "原型的变换"
  }

  # ECDICT tag 代码 → 中文标签
  @tag_labels %{
    "zk" => "中考",
    "gk" => "高考",
    "cet4" => "四级",
    "cet6" => "六级",
    "ky" => "考研",
    "ielts" => "雅思",
    "toefl" => "托福",
    "gre" => "GRE"
  }

  @doc """
  Searches English words. 大小写不敏感。

  - 英文查询：精确匹配 > 前缀匹配 > 模糊匹配（pg_trgm）
  - 中文查询（含汉字）：按中文释义（translation）子串匹配（中查英）

  同档按当代语料库词频（frq，越小越常用）排序。
  """
  def search(raw_query) when is_binary(raw_query) do
    query = String.trim(raw_query)

    cond do
      query == "" -> []
      cjk?(query) -> search_by_translation(query)
      true -> search_by_word(query)
    end
  end

  defp cjk?(query), do: String.match?(query, ~r/\p{Han}/u)

  defp search_by_word(query) do
    Repo.all(
      from w in Word,
        where:
          w.word == ^query or like(w.word, ^"#{escape_like(query)}%") or
            fragment("similarity(?, ?)", w.word, ^query) > 0.3,
        order_by: [
          asc:
            fragment(
              "CASE WHEN ? = ? THEN 0 WHEN ? LIKE ? THEN 1 ELSE 2 END",
              w.word,
              ^query,
              w.word,
              ^"#{escape_like(query)}%"
            ),
          asc_nulls_last: w.frq,
          asc: w.word
        ],
        limit: ^@search_limit
    )
  end

  defp search_by_translation(query) do
    Repo.all(
      from w in Word,
        where: like(w.translation, ^"%#{escape_like(query)}%"),
        order_by: [asc_nulls_last: w.frq, asc: w.word],
        limit: ^@search_limit
    )
  end

  @doc """
  返回随机一页词条（默认打开页面时展示）。

  表较大，用 id 区间抽样避免全表随机排序。
  """
  def random_page(limit \\ @search_limit) do
    case Repo.aggregate(Word, :max, :id) do
      nil ->
        []

      max_id ->
        start = :rand.uniform(max(max_id - limit, 1))

        Repo.all(from w in Word, where: w.id >= ^start, order_by: [asc: w.id], limit: ^limit)
    end
  end

  @doc """
  Fetches a word entry by its exact spelling (case-insensitive).
  """
  def lookup_word(word) when is_binary(word) do
    Repo.get_by(Word, word: word)
  end

  @doc """
  将 ECDICT exchange 字段（如 `p:perceived/d:perceived/i:perceiving`）
  解析为 `[{"过去式", "perceived"}, ...]`，未知类型忽略。
  """
  def exchanges(%Word{exchange: nil}), do: []
  def exchanges(%Word{exchange: ""}), do: []

  def exchanges(%Word{exchange: exchange}) do
    exchange
    |> String.split("/", trim: true)
    |> Enum.flat_map(fn item ->
      case String.split(item, ":", parts: 2) do
        [type, value] ->
          case Map.fetch(@exchange_labels, type) do
            {:ok, label} -> [{label, value}]
            :error -> []
          end

        _ ->
          []
      end
    end)
  end

  @doc """
  将 ECDICT tag 字段（如 `cet4 cet6`）解析为中文标签列表。
  """
  def tags(%Word{tag: nil}), do: []
  def tags(%Word{tag: ""}), do: []

  def tags(%Word{tag: tag}) do
    tag
    |> String.split(" ", trim: true)
    |> Enum.map(&Map.get(@tag_labels, &1, &1))
  end

  defp escape_like(text) do
    String.replace(text, ~r/[%_\\]/, fn char -> "\\" <> char end)
  end
end
