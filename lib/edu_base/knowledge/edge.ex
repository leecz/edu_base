defmodule EduBase.Knowledge.Edge do
  @moduledoc """
  知识点拓扑边（DAG）：

  - `prerequisite_of`：先修关系（source 是 target 的先修），用于错因回溯
  - `part_of`：包含关系
  - `associates_with`：联想关系
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "knowledge_edges" do
    field :relation_type, :string
    field :weight, :float, default: 1.0

    belongs_to :source_node, EduBase.Knowledge.Node
    belongs_to :target_node, EduBase.Knowledge.Node

    timestamps(type: :utc_datetime)
  end

  def changeset(edge, attrs) do
    edge
    |> cast(attrs, [:source_node_id, :target_node_id, :relation_type, :weight])
    |> validate_required([:source_node_id, :target_node_id, :relation_type])
    |> validate_inclusion(:relation_type, ~w(prerequisite_of part_of associates_with))
    |> unique_constraint([:source_node_id, :target_node_id, :relation_type])
  end
end
