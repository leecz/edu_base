defmodule EduBase.Cognitive.ItemMemory do
  @moduledoc """
  用户对某个学习项的记忆状态（SM-2 调度参数与下次复习时间）。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "user_item_memories" do
    field :reps, :integer, default: 0
    field :interval_days, :integer, default: 0
    field :ease_factor, :float, default: 2.5
    field :lapses, :integer, default: 0
    field :consecutive_failures, :integer, default: 0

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
      :last_reviewed_at,
      :next_review_at,
      :retrievability,
      :micro_score
    ])
    |> validate_required([:user_id, :learning_item_id, :next_review_at])
    |> unique_constraint([:user_id, :learning_item_id])
  end
end
