defmodule EduBase.Repo.Migrations.CreateChineseDictionaryTables do
  use Ecto.Migration

  def change do
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm", "DROP EXTENSION IF EXISTS pg_trgm"

    create table(:chinese_characters) do
      add :char, :string, null: false
      add :pinyin, :string
      add :pinyin_plain, :string
      add :radical, :string
      add :stroke_count, :integer
      add :structure, :string
      add :definition, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:chinese_characters, [:char])
    create index(:chinese_characters, [:radical, :stroke_count])

    execute(
      "CREATE INDEX chinese_characters_pinyin_plain_trgm ON chinese_characters USING gin (pinyin_plain gin_trgm_ops)",
      "DROP INDEX IF EXISTS chinese_characters_pinyin_plain_trgm"
    )

    create table(:chinese_words) do
      add :word, :string, null: false
      add :pinyin, :string
      add :pinyin_plain, :string
      add :type, :string, null: false, default: "word"
      add :definition, :text
      add :example, :text
      add :source, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:chinese_words, [:word])

    execute(
      "CREATE INDEX chinese_words_word_trgm ON chinese_words USING gin (word gin_trgm_ops)",
      "DROP INDEX IF EXISTS chinese_words_word_trgm"
    )

    execute(
      "CREATE INDEX chinese_words_pinyin_plain_trgm ON chinese_words USING gin (pinyin_plain gin_trgm_ops)",
      "DROP INDEX IF EXISTS chinese_words_pinyin_plain_trgm"
    )

    create table(:chinese_word_chars, primary_key: false) do
      add :word_id, references(:chinese_words, on_delete: :delete_all), null: false
      add :character_id, references(:chinese_characters, on_delete: :delete_all), null: false
      add :position, :integer, null: false
    end

    create unique_index(:chinese_word_chars, [:word_id, :character_id, :position])
    create index(:chinese_word_chars, [:character_id])

    create table(:import_runs) do
      add :dataset, :string, null: false
      add :status, :string, null: false
      add :records_count, :integer
      add :duration_ms, :integer
      add :source_hash, :string
      add :error, :text

      timestamps(type: :utc_datetime, updated_at: false)
    end

    create index(:import_runs, [:dataset, :inserted_at])
  end
end
