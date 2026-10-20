defmodule EduBase.Repo.Migrations.CreateMathWeakPoints do
  use Ecto.Migration

  def change do
    create table(:math_weak_points) do
      add :fails, :integer, null: false, default: 0
      add :passes, :integer, null: false, default: 0
      add :cleared, :boolean, null: false, default: false
      add :last_attempt_at, :utc_datetime

      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :technique_id, references(:math_techniques, on_delete: :delete_all), null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:math_weak_points, [:user_id, :technique_id])
  end
end
