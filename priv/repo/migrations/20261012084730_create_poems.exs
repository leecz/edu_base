defmodule EduBase.Repo.Migrations.CreatePoems do
  use Ecto.Migration

  def change do
    create table(:poems) do
      add :title, :string, null: false
      add :author, :string
      add :collection, :string, null: false
      add :content, :text, null: false
      add :digest, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:poems, [:digest])
    create index(:poems, [:collection])

    execute(
      "CREATE INDEX poems_title_trgm ON poems USING gin (title gin_trgm_ops)",
      "DROP INDEX IF EXISTS poems_title_trgm"
    )

    execute(
      "CREATE INDEX poems_author_trgm ON poems USING gin (author gin_trgm_ops)",
      "DROP INDEX IF EXISTS poems_author_trgm"
    )

    execute(
      "CREATE INDEX poems_content_trgm ON poems USING gin (content gin_trgm_ops)",
      "DROP INDEX IF EXISTS poems_content_trgm"
    )
  end
end
