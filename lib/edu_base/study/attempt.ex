defmodule EduBase.Study.Attempt do
  @moduledoc """
  单次作答流水：默写时每句一条，挂在课文级学习项上，
  句子原文与逐词明细在 `user_input` / `evaluation_detail` 中。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "study_attempts" do
    field :user_input, :string
    field :duration_ms, :integer
    field :hint_invocations, :integer, default: 0
    field :rating, :integer
    field :is_correct, :boolean
    field :evaluation_detail, :map

    belongs_to :study_session, EduBase.Study.Session
    belongs_to :user, EduBase.Accounts.User
    belongs_to :learning_item, EduBase.Learning.Item

    timestamps(type: :utc_datetime)
  end

  def changeset(attempt, attrs) do
    attempt
    |> cast(attrs, [
      :study_session_id,
      :user_id,
      :learning_item_id,
      :user_input,
      :duration_ms,
      :hint_invocations,
      :rating,
      :is_correct,
      :evaluation_detail
    ])
    |> validate_required([:study_session_id, :user_id])
  end
end
