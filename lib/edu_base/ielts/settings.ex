defmodule EduBase.Ielts.Settings do
  @moduledoc """
  雅思词汇的每用户设置：每日新词数与学习起点（CEFR）。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "ielts_user_settings" do
    field :daily_new, :integer, default: 10
    field :start_cefr, :string, default: "A1"

    belongs_to :user, EduBase.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(settings, attrs) do
    settings
    |> cast(attrs, [:user_id, :daily_new, :start_cefr])
    |> validate_required([:user_id, :daily_new, :start_cefr])
    |> validate_number(:daily_new, greater_than_or_equal_to: 1, less_than_or_equal_to: 50)
    |> validate_inclusion(:start_cefr, ~w(A1 A2 B1 B2 C1 C2))
    |> unique_constraint(:user_id)
  end
end
