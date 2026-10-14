defmodule EduBase.Repo.Migrations.CreateEnglishWords do
  use Ecto.Migration

  def change do
    # citext 让单词查询/唯一约束不区分大小写；pg_trgm 支撑前缀与模糊搜索
    execute "CREATE EXTENSION IF NOT EXISTS citext", "DROP EXTENSION IF EXISTS citext"
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm", "DROP EXTENSION IF EXISTS pg_trgm"

    create table(:english_words) do
      add :word, :citext, null: false
      add :phonetic, :string
      add :definition, :text
      add :translation, :text
      add :pos, :string
      add :collins, :integer
      add :oxford, :boolean, default: false, null: false
      add :tag, :string
      add :bnc, :integer
      add :frq, :integer
      add :exchange, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:english_words, :word)

    create index(:english_words, ["word gin_trgm_ops"],
             using: :gin,
             name: :english_words_word_trgm_index
           )
  end
end
