defmodule EduBase.Math.WeakPoint do
  @moduledoc """
  技巧薄弱点：答错即记入；自由练习需连对 2 轮消除，通关测试答对一次即消除。
  通关要求薄弱点清零（对齐原项目 weak 机制，改由服务端持久化）。
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "math_weak_points" do
    field :fails, :integer, default: 0
    field :passes, :integer, default: 0
    field :cleared, :boolean, default: false
    field :last_attempt_at, :utc_datetime

    belongs_to :user, EduBase.Accounts.User
    belongs_to :technique, EduBase.Math.Technique

    timestamps(type: :utc_datetime)
  end

  def changeset(weak_point, attrs) do
    weak_point
    |> cast(attrs, [:user_id, :technique_id, :fails, :passes, :cleared, :last_attempt_at])
    |> validate_required([:user_id, :technique_id])
    |> unique_constraint([:user_id, :technique_id])
  end
end
