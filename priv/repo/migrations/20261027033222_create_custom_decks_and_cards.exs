defmodule EduBase.Repo.Migrations.CreateCustomDecksAndCards do
  use Ecto.Migration

  def change do
    create table(:custom_decks) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :title, :string, null: false
      add :description, :string

      timestamps(type: :utc_datetime)
    end

    create index(:custom_decks, [:user_id])

    create table(:custom_cards) do
      add :deck_id, references(:custom_decks, on_delete: :delete_all), null: false
      add :front, :text, null: false
      add :back, :text, null: false
      add :note, :text

      timestamps(type: :utc_datetime)
    end

    create index(:custom_cards, [:deck_id])
    create unique_index(:custom_cards, [:deck_id, :front], name: :custom_cards_deck_front_index)
  end
end
