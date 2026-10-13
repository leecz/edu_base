defmodule EduBase.Repo.Migrations.AddSectionsToPoems do
  use Ecto.Migration

  def change do
    alter table(:poems) do
      add :pinyin, :text
      add :translation, :text
      add :appreciation, :text
      add :notes, :text
    end
  end
end
