defmodule EduBaseWeb.LearningItems do
  @moduledoc """
  学习项展示辅助：类型标签、到期文案、来源页跳转链接。
  供复习页（ReviewLive）与学习项列表页（LearningLive）共用。
  """

  @type_order [
    "chinese_char",
    "chinese_word",
    "english_word",
    "ielts_word",
    "custom_card",
    "poem",
    "nce_lesson",
    "englishpod_episode",
    "math_technique",
    "article"
  ]

  @doc "固定的类型分组顺序。"
  def type_order, do: @type_order

  def type_label("english_word"), do: "单词"
  def type_label("ielts_word"), do: "雅思"
  def type_label("custom_card"), do: "自定义"
  def type_label("chinese_char"), do: "汉字"
  def type_label("chinese_word"), do: "词语"
  def type_label("poem"), do: "诗词"
  def type_label("nce_lesson"), do: "课文"
  def type_label("englishpod_episode"), do: "播客"
  def type_label("math_technique"), do: "数学技巧"
  def type_label("article"), do: "文章"
  def type_label(type), do: type

  def type_badge_class("english_word"), do: "badge-primary"
  def type_badge_class("ielts_word"), do: "badge-accent badge-outline"
  def type_badge_class("custom_card"), do: "badge-info"
  def type_badge_class("chinese_char"), do: "badge-secondary"
  def type_badge_class("chinese_word"), do: "badge-secondary badge-outline"
  def type_badge_class("poem"), do: "badge-accent"
  def type_badge_class("nce_lesson"), do: "badge-info"
  def type_badge_class("englishpod_episode"), do: "badge-secondary"
  def type_badge_class("math_technique"), do: "badge-warning"
  def type_badge_class("article"), do: "badge-info badge-outline"
  def type_badge_class(_), do: "badge-ghost"

  @doc "到期时间的展示文案：今天到期 / 已逾期 N 天 / 明天 / N 天后。"
  def due_label(next_review_at, now \\ DateTime.utc_now()) do
    diff_days = DateTime.diff(next_review_at, now, :day)

    cond do
      DateTime.compare(next_review_at, now) != :gt -> overdue_label(now, next_review_at)
      diff_days <= 1 -> "明天复习"
      true -> "#{diff_days} 天后复习"
    end
  end

  defp overdue_label(now, next_review_at) do
    days = DateTime.diff(now, next_review_at, :day)

    if days <= 0, do: "今天到期", else: "已逾期 #{days} 天"
  end

  @doc "学习项的主标题（从 content_payload 摘要中取）。"
  def item_title(%{type: "english_word", content_payload: p}), do: p["word"]
  def item_title(%{type: "ielts_word", content_payload: p}), do: p["word"]

  def item_title(%{type: "custom_card", content_payload: p}) do
    front = p["front"] || ""
    if String.length(front) > 40, do: String.slice(front, 0, 40) <> "…", else: front
  end

  def item_title(%{type: "chinese_char", content_payload: p}), do: p["char"]
  def item_title(%{type: "chinese_word", content_payload: p}), do: p["word"]
  def item_title(%{type: "poem", content_payload: p}), do: p["title"]
  def item_title(%{type: "nce_lesson", content_payload: p}), do: p["title"]
  def item_title(%{type: "englishpod_episode", content_payload: p}), do: p["title"]
  def item_title(%{type: "math_technique", content_payload: p}), do: p["name"]
  def item_title(%{type: "article", content_payload: p}), do: p["title"]
  def item_title(%{ref_key: ref_key}), do: ref_key

  @doc "学习项的副标题（拼音、作者、所属书等）。"
  def item_subtitle(%{type: "english_word", content_payload: p}) do
    if p["phonetic"], do: "/#{p["phonetic"]}/", else: nil
  end

  def item_subtitle(%{type: "ielts_word", content_payload: p}) do
    [p["cefr"], p["zh"]] |> Enum.reject(&is_nil/1) |> Enum.join(" · ")
  end

  def item_subtitle(%{type: "custom_card", content_payload: p}), do: p["deck"]

  def item_subtitle(%{type: type, content_payload: p}) when type in ~w(chinese_char chinese_word),
    do: p["pinyin"]

  def item_subtitle(%{type: "poem", content_payload: p}) do
    [p["author"], p["collection"]] |> Enum.reject(&is_nil/1) |> Enum.join(" · ")
  end

  def item_subtitle(%{type: "nce_lesson", content_payload: p}), do: p["book"]
  def item_subtitle(%{type: "englishpod_episode", content_payload: p}), do: p["book"]

  def item_subtitle(%{type: "math_technique", content_payload: p}) do
    [p["stage"], p["grade"]] |> Enum.reject(&is_nil/1) |> Enum.join(" · ")
  end

  def item_subtitle(%{type: "article", content_payload: p}) do
    case p["subject"] do
      "english" -> "英语"
      "chinese" -> "语文"
      "math" -> "数学"
      _ -> nil
    end
  end

  def item_subtitle(_), do: nil

  @doc "跳回来源页面的路径，无法构造时返回 nil。"
  def item_path(%{type: type, ref_key: ref_key}) when type in ~w(chinese_char chinese_word),
    do: "/dictionary/zh/#{URI.encode(ref_key)}"

  def item_path(%{type: "english_word", ref_key: ref_key}),
    do: "/dictionary/en?#{URI.encode_query(%{q: ref_key})}"

  def item_path(%{type: "ielts_word", ref_key: ref_key}),
    do: "/ielts/word/#{URI.encode(ref_key)}"

  def item_path(%{type: "custom_card", content_payload: p}) do
    if p["deck_id"], do: "/decks/#{p["deck_id"]}", else: "/decks"
  end

  def item_path(%{type: "poem", content_payload: p}) do
    if p["title"], do: "/poetry?#{URI.encode_query(%{q: p["title"]})}", else: "/poetry"
  end

  def item_path(%{type: "nce_lesson", ref_key: ref_key, content_payload: p}) do
    if p["book_id"], do: "/courses/#{p["book_id"]}/lessons/#{ref_key}", else: "/courses"
  end

  def item_path(%{type: "englishpod_episode", ref_key: ref_key}),
    do: "/englishpod/episodes/#{ref_key}"

  def item_path(%{type: "math_technique", ref_key: ref_key}),
    do: "/math/#{ref_key}"

  def item_path(%{type: "article", ref_key: ref_key}),
    do: "/articles/#{ref_key}"

  def item_path(_), do: nil
end
