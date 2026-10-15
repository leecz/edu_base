defmodule EduBase.Repo.Migrations.CreateUserItemMemories do
  use Ecto.Migration

  def change do
    create table(:user_item_memories) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :learning_item_id, references(:learning_items, on_delete: :delete_all), null: false

      add :reps, :integer, null: false, default: 0
      add :interval_days, :integer, null: false, default: 0
      add :ease_factor, :float, null: false, default: 2.5
      add :lapses, :integer, null: false, default: 0

      add :last_reviewed_at, :utc_datetime
      add :next_review_at, :utc_datetime, null: false
      add :retrievability, :float, null: false, default: 1.0
      add :micro_score, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:user_item_memories, [:user_id, :learning_item_id])
    create index(:user_item_memories, [:user_id, :next_review_at])
  end
end
