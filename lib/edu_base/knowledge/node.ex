defmodule EduBase.Knowledge.Node do
  @moduledoc """
  知识点节点：概念坐标（如「一般过去时」「月亮意象」），不存放题目正文。
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "knowledge_nodes" do
    field :subject, :string
    field :stage, :string
    field :code, :string
    field :name, :string
    field :summary, :string
    field :bloom_level, :string
    field :common_misconceptions, {:array, :string}, default: []

    has_many :outgoing_edges, EduBase.Knowledge.Edge, foreign_key: :source_node_id
    has_many :incoming_edges, EduBase.Knowledge.Edge, foreign_key: :target_node_id
    has_many :item_links, EduBase.Knowledge.ItemLink, foreign_key: :knowledge_node_id

    timestamps(type: :utc_datetime)
  end

  def changeset(node, attrs) do
    node
    |> cast(attrs, [
      :subject,
      :stage,
      :code,
      :name,
      :summary,
      :bloom_level,
      :common_misconceptions
    ])
    |> validate_required([:subject, :name])
    |> unique_constraint([:subject, :code])
  end
end
