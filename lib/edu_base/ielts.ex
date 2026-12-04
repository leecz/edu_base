defmodule EduBase.Ielts do
  @moduledoc """
  雅思词汇（词光 Word Atlas 词库移植）：词条查询、学习路径、统计与用户设置。

  词条是全局静态数据（`ielts_words` 表）；用户级记忆状态复用认知层
  （`learning_items` type = `"ielts_word"`，`ref_key` = 词条 slug），
  调度由 `EduBase.Cognitive`（FSRS-6）负责。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Ielts.{Word, Settings}
  alias EduBase.Learning.Item
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Study.Attempt

  @type_ref "ielts_word"

  @cefr_levels ~w(A1 A2 B1 B2 C1 C2)

  @topics [
    {"education", "教育"},
    {"work", "职场"},
    {"technology", "科技"},
    {"science", "科学"},
    {"environment", "环境"},
    {"health", "健康"},
    {"society", "社会"},
    {"government", "政法"},
    {"economy", "经济"},
    {"media", "媒体"},
    {"arts", "艺术"},
    {"travel", "旅行"},
    {"city", "城市"},
    {"nature", "自然"},
    {"daily", "生活"},
    {"emotion", "情感"},
    {"thinking", "思维"},
    {"sport", "运动"},
    {"history", "历史"}
  ]

  @mastered_stability 21.0

  def type_ref, do: @type_ref
  def cefr_levels, do: @cefr_levels
  def topics, do: @topics
  def mastered_stability, do: @mastered_stability

  def topic_label(key) do
    case Enum.find(@topics, fn {k, _} -> k == key end) do
      {_, label} -> label
      nil -> key
    end
  end

  ## 词条查询

  def get_word(slug), do: Repo.get_by(Word, slug: slug)

  def get_word!(slug), do: Repo.get_by!(Word, slug: slug)

  @doc "学习路径上 path_order 相邻的词条（上一词/下一词）。"
  def neighbor_word(%Word{path_order: order}, :prev) do
    Repo.one(
      from w in Word, where: w.path_order < ^order, order_by: [desc: w.path_order], limit: 1
    )
  end

  def neighbor_word(%Word{path_order: order}, :next) do
    Repo.one(
      from w in Word, where: w.path_order > ^order, order_by: [asc: w.path_order], limit: 1
    )
  end

  @doc "干扰项候选池：学习路径 ±400 窗口内的词条。"
  def distractor_pool(%Word{path_order: order}, window \\ 400) do
    Repo.all(
      from w in Word,
        where: w.path_order >= ^(order - window) and w.path_order <= ^(order + window),
        order_by: [asc: w.path_order]
    )
  end

  ## 图鉴搜索

  @doc """
  图鉴筛选分页。`params` 支持：`q`（中英模糊）、`cefr`、`topic`、
  `state`（all/unseen/learning/mastered，后三者基于用户记忆状态）、
  `page`、`per_page`。返回 `%{entries, total, page, per_page}`，
  entries 为 `%{word, memory}`（memory 可能为 nil）。
  """
  def search(%User{} = user, params \\ %{}) do
    page = max(1, params[:page] || 1)
    per_page = min(60, max(1, params[:per_page] || 24))
    state = params[:state] || "all"

    base =
      from w in Word,
        left_join: i in Item,
        on: i.type == ^@type_ref and i.ref_key == w.slug,
        left_join: m in ItemMemory,
        on: m.learning_item_id == i.id and m.user_id == ^user.id

    base =
      base
      |> filter_query(params[:q])
      |> filter_cefr(params[:cefr])
      |> filter_topic(params[:topic])
      |> filter_state(state)

    total = Repo.aggregate(base, :count)

    entries =
      Repo.all(
        from [w, i, m] in base,
          order_by: [asc: w.path_order],
          limit: ^per_page,
          offset: ^((page - 1) * per_page),
          select: %{word: w, memory: m}
      )

    %{entries: entries, total: total, page: page, per_page: per_page}
  end

  defp filter_query(query, nil), do: query
  defp filter_query(query, ""), do: query

  defp filter_query(query, q) do
    like = "%#{q}%"

    if String.match?(q, ~r/[\x{4e00}-\x{9fff}]/u) do
      from [w] in query,
        where: like(fragment("cast(? as text)", w.senses), ^like)
    else
      from [w] in query, where: ilike(w.word, ^like)
    end
  end

  defp filter_cefr(query, cefr) when cefr in @cefr_levels,
    do: from([w] in query, where: w.cefr == ^cefr)

  defp filter_cefr(query, _), do: query

  defp filter_topic(query, nil), do: query

  defp filter_topic(query, topic) do
    if Enum.any?(@topics, fn {k, _} -> k == topic end) do
      from([w] in query, where: w.topic == ^topic)
    else
      query
    end
  end

  defp filter_state(query, "unseen"), do: from([w, i, m] in query, where: is_nil(m.id))

  defp filter_state(query, "learning"),
    do: from([w, i, m] in query, where: not is_nil(m.id) and m.stability < @mastered_stability)

  defp filter_state(query, "mastered"),
    do: from([w, i, m] in query, where: not is_nil(m.id) and m.stability >= @mastered_stability)

  defp filter_state(query, _), do: query

  ## 今日计划

  @doc "用户已到期的雅思词条（按到期时间升序），返回 `%{word, memory}` 列表。"
  def due_entries(%User{} = user, now \\ DateTime.utc_now()) do
    Repo.all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id and i.type == ^@type_ref,
        join: w in Word,
        on: w.slug == i.ref_key,
        where: m.user_id == ^user.id and m.next_review_at <= ^now,
        order_by: [asc: m.next_review_at],
        select: %{word: w, memory: m}
    )
  end

  @doc """
  学习路径上的下一批新词：从起点 CEFR 起，跳过已点亮的词；
  不足时从 A1 起补齐（照词光 `nextNew` 的两趟扫描）。
  """
  def next_new_words(%User{} = user, %Settings{} = settings, count) when count > 0 do
    learned = learned_slugs(user)
    start_idx = Enum.find_index(@cefr_levels, &(&1 == settings.start_cefr)) || 0
    start_levels = Enum.drop(@cefr_levels, start_idx)

    first_pass = fetch_new(learned, [], start_levels, count)

    if length(first_pass) >= count do
      first_pass
    else
      rest =
        fetch_new(
          learned,
          Enum.map(first_pass, & &1.slug),
          @cefr_levels,
          count - length(first_pass)
        )

      first_pass ++ rest
    end
  end

  def next_new_words(_user, _settings, _count), do: []

  defp fetch_new(_learned, _exclude, _levels, 0), do: []

  defp fetch_new(learned, exclude, levels, count) do
    Repo.all(
      from w in Word,
        where: w.cefr in ^levels,
        where: w.slug not in ^learned and w.slug not in ^exclude,
        order_by: [asc: w.path_order],
        limit: ^count
    )
  end

  defp learned_slugs(%User{} = user) do
    Repo.all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id and i.type == ^@type_ref,
        where: m.user_id == ^user.id,
        select: i.ref_key
    )
  end

  @doc "今日已学新词数（今天首次创建记忆的雅思词条数）。"
  def today_new_count(%User{} = user, date \\ Date.utc_today()) do
    {from_dt, to_dt} = day_bounds(date)

    Repo.one(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id and i.type == ^@type_ref,
        where: m.user_id == ^user.id and m.inserted_at >= ^from_dt and m.inserted_at < ^to_dt,
        select: count(m.id)
    )
  end

  @doc "今日计划：到期数、新词数（按设置减去今日已学）、预估分钟。"
  def today_plan(%User{} = user, %Settings{} = settings) do
    due = due_entries(user)
    fresh_left = max(0, settings.daily_new - today_new_count(user))
    fresh = next_new_words(user, settings, fresh_left)

    %{
      due: due,
      fresh: fresh,
      minutes: max(1, round(length(due) * 0.25 + length(fresh) * 0.9))
    }
  end

  ## 统计

  @doc "已点亮（已加入学习）的雅思词条数。"
  def lit_count(%User{} = user) do
    user
    |> memories_query()
    |> Repo.aggregate(:count)
  end

  @doc "已掌握数（FSRS 稳定度 ≥ #{@mastered_stability} 天）。"
  def mastered_count(%User{} = user) do
    user
    |> memories_query()
    |> where([m], m.stability >= ^@mastered_stability)
    |> Repo.aggregate(:count)
  end

  @doc "按 CEFR 的学习进度：`%{level => %{total, lit, mastered}}`。"
  def cefr_progress(%User{} = user) do
    totals =
      Repo.all(from w in Word, group_by: w.cefr, select: {w.cefr, count(w.slug)})
      |> Map.new()

    progress =
      Repo.all(
        from m in memories_query(user),
          join: i in Item,
          on: i.id == m.learning_item_id,
          join: w in Word,
          on: w.slug == i.ref_key,
          group_by: w.cefr,
          select: %{
            cefr: w.cefr,
            lit: count(m.id),
            mastered: count(m.id) |> filter(m.stability >= @mastered_stability)
          }
      )
      |> Map.new(&{&1.cefr, &1})

    Map.new(@cefr_levels, fn level ->
      p = Map.get(progress, level, %{lit: 0, mastered: 0})
      {level, %{total: Map.get(totals, level, 0), lit: p.lit, mastered: p.mastered}}
    end)
  end

  @doc """
  连续学习天数：今天有作答从今天往回数，否则从昨天起。
  依据雅思词条的作答流水（study_attempts）。
  """
  def streak(%User{} = user, today \\ Date.utc_today()) do
    dates =
      Repo.all(
        from a in attempts_query(user),
          group_by: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at),
          order_by: [desc: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at)],
          select: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at)
      )

    case dates do
      [] ->
        0

      [latest | _] ->
        if Date.diff(today, latest) > 1 do
          0
        else
          start = if latest == today, do: today, else: Date.add(today, -1)
          count_streak(MapSet.new(dates), start, 0)
        end
    end
  end

  defp count_streak(dates, date, acc) do
    if MapSet.member?(dates, date) do
      count_streak(dates, Date.add(date, -1), acc + 1)
    else
      acc
    end
  end

  @doc "首次作答正确率（全部雅思作答）：`%{attempts, correct, accuracy}`。"
  def overall_accuracy(%User{} = user) do
    row =
      Repo.one(
        from a in attempts_query(user),
          select: %{attempts: count(a.id), correct: count(a.id) |> filter(a.is_correct)}
      )

    accuracy = if row.attempts > 0, do: round(row.correct / row.attempts * 100), else: 0
    %{attempts: row.attempts, correct: row.correct, accuracy: accuracy}
  end

  @doc "近 N 天每日作答数（含今天，日期升序）：`[%{date, count}]`。"
  def daily_activity(%User{} = user, days \\ 7, today \\ Date.utc_today()) do
    from_date = Date.add(today, -(days - 1))
    {from_dt, _} = day_bounds(from_date)

    counts =
      Repo.all(
        from a in attempts_query(user),
          where: a.inserted_at >= ^from_dt,
          group_by: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at),
          select: {fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at), count(a.id)}
      )
      |> Map.new()

    Enum.map(0..(days - 1), fn offset ->
      date = Date.add(from_date, offset)
      %{date: date, count: Map.get(counts, date, 0)}
    end)
  end

  @doc "未来 N 天每日到期复习量预测：`[%{date, count}]`。"
  def due_forecast(%User{} = user, days \\ 7, today \\ Date.utc_today()) do
    {_, to_dt} = day_bounds(Date.add(today, days))

    Repo.all(
      from m in memories_query(user),
        where: m.next_review_at < ^to_dt,
        group_by: fragment("(? AT TIME ZONE 'UTC')::date", m.next_review_at),
        order_by: [asc: fragment("(? AT TIME ZONE 'UTC')::date", m.next_review_at)],
        select: {fragment("(? AT TIME ZONE 'UTC')::date", m.next_review_at), count(m.id)}
    )
    |> Map.new()
    |> then(fn counts ->
      Enum.map(0..(days - 1), fn offset ->
        date = Date.add(today, offset)
        %{date: date, count: Map.get(counts, date, 0)}
      end)
    end)
  end

  @doc "用户某词条的记忆状态（未加入学习返回 nil）。"
  def memory_for(%User{} = user, slug) do
    Repo.one(
      from m in memories_query(user),
        join: i in Item,
        on: i.id == m.learning_item_id,
        where: i.ref_key == ^slug,
        select: m
    )
  end

  @doc "已掌握判定：FSRS 稳定度 ≥ #{@mastered_stability} 天。"
  def mastered?(%ItemMemory{stability: stability}), do: stability >= @mastered_stability
  def mastered?(nil), do: false

  ## 学习项展示摘要（Cognitive.resolve_payload 用）

  @doc "按 slug 批量取词条（错词重练等场景），保持传入顺序。"
  def words_by_slugs(slugs) when is_list(slugs) do
    words = Repo.all(from w in Word, where: w.slug in ^slugs)
    by_slug = Map.new(words, &{&1.slug, &1})
    slugs |> Enum.map(&Map.get(by_slug, &1)) |> Enum.reject(&is_nil/1)
  end

  def payload(%Word{} = w) do
    first_sense = List.first(w.senses) || %{}

    %{
      "word" => w.word,
      "uk" => w.uk,
      "zh" => first_sense["zh"],
      "pos" => first_sense["pos"],
      "cefr" => w.cefr,
      "topic" => w.topic
    }
  end

  ## 用户设置

  @doc "读取用户设置，没有则返回默认值（不落库）。"
  def get_settings(%User{} = user) do
    Repo.get_by(Settings, user_id: user.id) || %Settings{user_id: user.id}
  end

  def update_settings(%User{} = user, attrs) do
    user
    |> get_settings()
    |> Settings.changeset(Map.put(attrs, :user_id, user.id))
    |> Repo.insert_or_update()
  end

  ## 内部

  defp memories_query(%User{} = user) do
    from m in ItemMemory,
      join: i in Item,
      on: i.id == m.learning_item_id and i.type == ^@type_ref,
      where: m.user_id == ^user.id
  end

  defp attempts_query(%User{} = user) do
    from a in Attempt,
      join: i in Item,
      on: i.id == a.learning_item_id and i.type == ^@type_ref,
      where: a.user_id == ^user.id
  end

  defp day_bounds(date) do
    from_dt = DateTime.new!(date, ~T[00:00:00], "Etc/UTC")
    {from_dt, DateTime.add(from_dt, 86400, :second)}
  end
end
