defmodule EduBase.Knowledge.ItemLink do
  @moduledoc """
  学习项与知识点的挂载（Q-Matrix）。

  用 `(item_type, item_ref_key)` 定位学习项而不是 `learning_items` 外键：
  学习项是惰性注册的（用户加入学习或练习时才建行），
  图谱挂载（seed / 内容运营）必须先于任何用户行为发生。
  """
  use Ecto.Schema
  import Ecto.Changeset

  @roles ~w(primary prerequisite context)

  schema "item_knowledge_links" do
    field :item_type, :string
    field :item_ref_key, :string
    field :role, :string, default: "primary"
    field :weight, :float, default: 1.0

    belongs_to :knowledge_node, EduBase.Knowledge.Node

    timestamps(type: :utc_datetime)
  end

  def changeset(link, attrs) do
    link
    |> cast(attrs, [:knowledge_node_id, :item_type, :item_ref_key, :role, :weight])
    |> validate_required([:knowledge_node_id, :item_type, :item_ref_key])
    |> validate_inclusion(:role, @roles)
    |> unique_constraint([:knowledge_node_id, :item_type, :item_ref_key])
  end
end
