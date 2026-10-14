defmodule EduBase.Repo.Migrations.CreateCourseTables do
  use Ecto.Migration

  def change do
    create table(:course_books) do
      add :key, :string, null: false
      add :title, :string, null: false
      add :subtitle, :string
      add :level, :string
      add :cover_url, :string
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:course_books, [:key])

    create table(:course_lessons) do
      add :book_id, references(:course_books, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :filename, :string, null: false
      add :audio_url, :string
      # [{"time" => 秒数(float), "english" => "...", "chinese" => "..."}]
      add :sentences, :jsonb, null: false, default: "[]"
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:course_lessons, [:book_id, :filename])
    create index(:course_lessons, [:book_id, :position])
  end
end
