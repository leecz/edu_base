defmodule EduBase.Cognitive.ItemMemory do
  @moduledoc """
  用户对某个学习项的记忆状态（FSRS-6 调度参数与下次复习时间）。

  `stability`（稳定度，R=90% 时的间隔天数）与 `difficulty`（难度 1~10）
  是 FSRS 的核心状态；`interval_days` 为派生的整数天数（展示用）；
  `ease_factor` 是 SM-2 遗留字段，已弃用（仅为兼容旧数据保留）。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "user_item_memories" do
    field :reps, :integer, default: 0
    field :interval_days, :integer, default: 0
    field :ease_factor, :float, default: 2.5
    field :lapses, :integer, default: 0
    field :consecutive_failures, :integer, default: 0
    field :stability, :float, default: 0.0
    field :difficulty, :float, default: 0.0

    field :last_reviewed_at, :utc_datetime
    field :next_review_at, :utc_datetime
    field :retrievability, :float, default: 1.0
    field :micro_score, :integer, default: 0

    belongs_to :user, EduBase.Accounts.User
    belongs_to :learning_item, EduBase.Learning.Item

    timestamps(type: :utc_datetime)
  end

  def changeset(memory, attrs) do
    memory
    |> cast(attrs, [
      :user_id,
      :learning_item_id,
      :reps,
      :interval_days,
      :ease_factor,
      :lapses,
      :consecutive_failures,
      :stability,
      :difficulty,
      :last_reviewed_at,
      :next_review_at,
      :retrievability,
      :micro_score
    ])
    |> validate_required([:user_id, :learning_item_id, :next_review_at])
    |> unique_constraint([:user_id, :learning_item_id])
  end
end
