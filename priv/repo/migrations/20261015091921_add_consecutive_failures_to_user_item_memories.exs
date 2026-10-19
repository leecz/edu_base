defmodule EduBase.Repo.Migrations.AddConsecutiveFailuresToUserItemMemories do
  use Ecto.Migration

  def change do
    alter table(:user_item_memories) do
      add :consecutive_failures, :integer, null: false, default: 0
    end
  end
end
