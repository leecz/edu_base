defmodule EduBase.Study do
  @moduledoc """
  学习执行层：会话（Session）与作答流水（Attempt）。

  评级约定（rating 1~4，对应遗忘/困难/良好/轻松）：
  默写一句的评级由 `{错误词数, 提示次数, 是否跳过, 耗时}` 换算，见 `rate/1`。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Learning.Item
  alias EduBase.Study.{Session, Attempt}

  ## 学习项

  @doc """
  按 `(type, ref_key)` 找到或创建学习项，并刷新展示摘要。
  """
  def upsert_item(type, ref_key, payload \\ nil) do
    %Item{}
    |> Item.changeset(%{type: type, ref_key: ref_key, content_payload: payload})
    |> Repo.insert(
      on_conflict: {:replace, [:content_payload, :updated_at]},
      conflict_target: [:type, :ref_key],
      returning: true
    )
  end

  def get_item(type, ref_key), do: Repo.get_by(Item, type: type, ref_key: ref_key)

  ## 会话

  def start_session(%User{} = user, mode, subject \\ nil) do
    %Session{}
    |> Session.changeset(%{user_id: user.id, mode: mode, subject: subject})
    |> Repo.insert()
  end

  def complete_session(%Session{} = session) do
    session
    |> Session.changeset(%{status: "completed"})
    |> Repo.update()
  end

  ## 作答流水

  @doc """
  记录一条作答，并按 `rate/1` 换算评级。`metrics` 包含
  `mistakes`、`hints`、`skipped`、`duration_ms`、`word_count`。
  """
  def record_attempt(%Session{} = session, %User{} = user, %Item{} = item, attrs, metrics) do
    {rating, is_correct} = rate(metrics)

    Repo.insert(
      Attempt.changeset(%Attempt{}, %{
        study_session_id: session.id,
        user_id: user.id,
        learning_item_id: item.id,
        user_input: attrs[:user_input],
        duration_ms: metrics[:duration_ms],
        hint_invocations: metrics[:hints] || 0,
        rating: rating,
        is_correct: is_correct,
        evaluation_detail: attrs[:evaluation_detail]
      })
    )
    |> case do
      {:ok, attempt} ->
        bump_completed_count(session)
        EduBase.Knowledge.refresh_masteries_for_item(user, item.type, item.ref_key)
        {:ok, attempt}

      error ->
        error
    end
  end

  defp bump_completed_count(session) do
    Repo.update_all(
      from(s in Session, where: s.id == ^session.id),
      inc: [completed_count: 1]
    )
  end

  @doc """
  记录一条显式评级的作答（评级由调用方算出，如雅思四题型测验的
  `EduBase.Ielts.Session.grade_for/4`），不经 `rate/1` 换算。
  `attrs` 包含 `:user_input`、`:duration_ms`、`:hints`、`:rating`、
  `:is_correct`、`:evaluation_detail`。
  """
  def record_graded_attempt(%Session{} = session, %User{} = user, %Item{} = item, attrs) do
    Repo.insert(
      Attempt.changeset(%Attempt{}, %{
        study_session_id: session.id,
        user_id: user.id,
        learning_item_id: item.id,
        user_input: attrs[:user_input],
        duration_ms: attrs[:duration_ms],
        hint_invocations: attrs[:hints] || 0,
        rating: attrs[:rating],
        is_correct: attrs[:is_correct],
        evaluation_detail: attrs[:evaluation_detail]
      })
    )
    |> case do
      {:ok, attempt} ->
        bump_completed_count(session)
        EduBase.Knowledge.refresh_masteries_for_item(user, item.type, item.ref_key)
        {:ok, attempt}

      error ->
        error
    end
  end

  @doc """
  默写单句评级：

  - 跳过 → 1（遗忘）
  - 无错误无提示且平均每词 ≤ 2.5 秒 → 4（轻松）
  - 无错误无提示 → 3（良好）
  - 错误 ≤ 2 个或用过提示 → 2（困难）
  - 更多错误 → 1（遗忘）
  """
  def rate(%{skipped: true}), do: {1, false}

  def rate(%{mistakes: mistakes, hints: hints} = metrics) do
    duration_ms = metrics[:duration_ms] || 0
    word_count = max(metrics[:word_count] || 1, 1)

    cond do
      mistakes == 0 and hints == 0 and duration_ms <= word_count * 2500 -> {4, true}
      mistakes == 0 and hints == 0 -> {3, true}
      mistakes <= 2 -> {2, false}
      true -> {1, false}
    end
  end

  ## 成绩查询

  @doc """
  当前用户对某个学习项最近一次包含作答的会话（用于课文页成绩徽章）。
  """
  def latest_session_for_item(%User{} = user, %Item{} = item) do
    Repo.one(
      from s in Session,
        join: a in Attempt,
        on: a.study_session_id == s.id,
        where: s.user_id == ^user.id and a.learning_item_id == ^item.id,
        group_by: s.id,
        order_by: [desc: max(a.id)],
        limit: 1
    )
  end

  @doc """
  某会话的成绩概览：`%{attempts: n, correct: n, avg_rating: float}`。
  """
  def session_stats(session_id) do
    Repo.one(
      from a in Attempt,
        where: a.study_session_id == ^session_id,
        select: %{
          attempts: count(a.id),
          correct: count(a.id) |> filter(a.is_correct),
          avg_rating: type(avg(a.rating), :float)
        }
    )
  end

  @doc """
  当前用户的学习会话列表（新的在前），附成绩概览（virtual 字段塞进 map）。
  """
  def list_sessions(%User{} = user) do
    Repo.all(
      from s in Session,
        left_join: a in Attempt,
        on: a.study_session_id == s.id,
        where: s.user_id == ^user.id,
        group_by: s.id,
        order_by: [desc: s.inserted_at],
        select: %{
          session: s,
          attempts: count(a.id),
          correct: count(a.id) |> filter(a.is_correct),
          avg_rating: type(avg(a.rating), :float)
        }
    )
  end

  def get_session!(%User{} = user, id) do
    ordered =
      from a in Attempt, order_by: [asc: a.id], preload: [:learning_item]

    Repo.one!(
      from s in Session,
        where: s.id == ^id and s.user_id == ^user.id,
        preload: [attempts: ^ordered]
    )
  end
end
