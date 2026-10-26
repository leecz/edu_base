defmodule EduBase.Repo.Migrations.CreateArticles do
  use Ecto.Migration

  def change do
    create table(:articles) do
      add :title, :string, null: false
      add :summary, :text
      add :content, :text, null: false
      add :subject, :string, null: false
      add :dictation_enabled, :boolean, null: false, default: false
      add :published, :boolean, null: false, default: true
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create index(:articles, [:subject])
    create index(:articles, [:published, :position])
  end
end
