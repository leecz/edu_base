defmodule EduBase.Study.Session do
  @moduledoc """
  学习会话：一次默写/复习的完整过程。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "study_sessions" do
    field :mode, :string
    field :subject, :string
    field :status, :string, default: "active"
    field :completed_count, :integer, default: 0

    belongs_to :user, EduBase.Accounts.User
    has_many :attempts, EduBase.Study.Attempt, foreign_key: :study_session_id

    timestamps(type: :utc_datetime)
  end

  def changeset(session, attrs) do
    session
    |> cast(attrs, [:user_id, :mode, :subject, :status, :completed_count])
    |> validate_required([:user_id, :mode])
    |> validate_inclusion(:status, ["active", "completed", "abandoned"])
  end
end
