defmodule EduBase.Repo.Migrations.AddTrigramIndexesToPoems do
  use Ecto.Migration

  def change do
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm", "DROP EXTENSION IF EXISTS pg_trgm"

    create index(:poems, ["title gin_trgm_ops"], using: :gin, name: :poems_title_trgm_index)
    create index(:poems, ["author gin_trgm_ops"], using: :gin, name: :poems_author_trgm_index)
    create index(:poems, ["content gin_trgm_ops"], using: :gin, name: :poems_content_trgm_index)

    create index(:poems, ["searchable gin_trgm_ops"],
             using: :gin,
             name: :poems_searchable_trgm_index
           )
  end
end
