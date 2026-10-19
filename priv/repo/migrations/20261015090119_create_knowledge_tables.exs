defmodule EduBase.Repo.Migrations.CreateKnowledgeTables do
  use Ecto.Migration

  def change do
    create table(:knowledge_nodes) do
      add :subject, :string, null: false
      add :stage, :string
      add :code, :string
      add :name, :string, null: false
      add :summary, :text
      add :bloom_level, :string
      add :common_misconceptions, {:array, :string}, null: false, default: []

      timestamps(type: :utc_datetime)
    end

    create unique_index(:knowledge_nodes, [:subject, :code])

    create table(:knowledge_edges) do
      add :source_node_id, references(:knowledge_nodes, on_delete: :delete_all), null: false
      add :target_node_id, references(:knowledge_nodes, on_delete: :delete_all), null: false
      add :relation_type, :string, null: false
      add :weight, :float, null: false, default: 1.0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:knowledge_edges, [:source_node_id, :target_node_id, :relation_type])
    create index(:knowledge_edges, [:target_node_id])

    # 挂载用 (item_type, item_ref_key) 而非 learning_items 外键：
    # 学习项是惰性注册的，图谱挂载不应依赖用户行为先发生
    create table(:item_knowledge_links) do
      add :knowledge_node_id, references(:knowledge_nodes, on_delete: :delete_all), null: false
      add :item_type, :string, null: false
      add :item_ref_key, :string, null: false
      add :role, :string, null: false, default: "primary"
      add :weight, :float, null: false, default: 1.0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:item_knowledge_links, [:knowledge_node_id, :item_type, :item_ref_key])
    create index(:item_knowledge_links, [:item_type, :item_ref_key])

    create table(:user_concept_masteries) do
      add :user_id, references(:users, on_delete: :delete_all), null: false

      add :knowledge_node_id, references(:knowledge_nodes, on_delete: :delete_all), null: false

      add :mastery_score, :float, null: false, default: 0.0
      add :confidence_level, :float, null: false, default: 0.1
      add :state, :string, null: false, default: "unlearned"
      add :total_attempts, :integer, null: false, default: 0
      add :success_attempts, :integer, null: false, default: 0
      add :last_evaluated_at, :utc_datetime
      add :identified_gap, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:user_concept_masteries, [:user_id, :knowledge_node_id])
    create index(:user_concept_masteries, [:knowledge_node_id])
  end
end
