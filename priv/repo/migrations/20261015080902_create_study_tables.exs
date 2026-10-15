defmodule EduBase.Repo.Migrations.CreateStudyTables do
  use Ecto.Migration

  def change do
    # 学习项注册表：指向现有静态资源（词/字/诗/课文），手动「加入学习」或学习行为发生时创建
    create table(:learning_items) do
      add :type, :string, null: false
      add :ref_key, :string, null: false
      add :content_payload, :map

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learning_items, [:type, :ref_key])

    create table(:study_sessions) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :mode, :string, null: false
      add :subject, :string
      add :status, :string, null: false, default: "active"
      add :completed_count, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:study_sessions, [:user_id, :inserted_at])

    create table(:study_attempts) do
      add :study_session_id, references(:study_sessions, on_delete: :delete_all), null: false
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :learning_item_id, references(:learning_items, on_delete: :nilify_all)
      add :user_input, :text
      add :duration_ms, :integer
      add :hint_invocations, :integer, null: false, default: 0
      add :rating, :integer
      add :is_correct, :boolean
      add :evaluation_detail, :map

      timestamps(type: :utc_datetime)
    end

    create index(:study_attempts, [:user_id, :inserted_at])
    create index(:study_attempts, [:study_session_id])
  end
end
