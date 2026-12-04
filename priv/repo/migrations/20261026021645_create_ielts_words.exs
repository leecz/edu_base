defmodule EduBase.Repo.Migrations.CreateIeltsWords do
  use Ecto.Migration

  def change do
    create table(:ielts_words) do
      add :slug, :string, null: false
      add :word, :string, null: false
      add :uk, :string
      add :us, :string
      add :senses, :map, null: false
      add :examples, :map, null: false
      add :collocations, :map
      add :family, :map
      add :synonyms, :map
      add :antonyms, :map
      add :tip, :string
      add :note, :string
      add :cefr, :string, null: false
      add :topic, :string, null: false
      add :media, :integer, null: false, default: 0
      add :path_order, :integer, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:ielts_words, [:slug])
    create unique_index(:ielts_words, [:path_order])
    create index(:ielts_words, [:cefr])
    create index(:ielts_words, [:topic])
    create index(:ielts_words, [:word])

    create table(:ielts_user_settings) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :daily_new, :integer, null: false, default: 10
      add :start_cefr, :string, null: false, default: "A1"

      timestamps(type: :utc_datetime)
    end

    create unique_index(:ielts_user_settings, [:user_id])
  end
end
