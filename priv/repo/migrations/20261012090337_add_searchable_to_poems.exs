defmodule EduBase.Repo.Migrations.AddSearchableToPoems do
  use Ecto.Migration

  def change do
    alter table(:poems) do
      add :searchable, :text
    end

    execute(
      "CREATE INDEX poems_searchable_trgm ON poems USING gin (searchable gin_trgm_ops)",
      "DROP INDEX IF EXISTS poems_searchable_trgm"
    )
  end
end
