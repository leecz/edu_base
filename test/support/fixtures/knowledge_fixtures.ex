defmodule EduBase.KnowledgeFixtures do
  @moduledoc """
  Test helpers for knowledge graph nodes, edges and links.
  """

  alias EduBase.Knowledge

  def node_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    {:ok, node} =
      Knowledge.upsert_node(%{
        subject: Map.get(attrs, :subject, "english"),
        code: Map.get(attrs, :code, "TEST-#{System.unique_integer([:positive])}"),
        name: Map.get(attrs, :name, "测试知识点"),
        summary: Map.get(attrs, :summary, "用于测试的知识点")
      })

    node
  end

  def link_fixture(node, item_type, item_ref_key, attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    {:ok, link} =
      Knowledge.upsert_link(
        node,
        item_type,
        item_ref_key,
        Map.get(attrs, :role, "primary"),
        Map.get(attrs, :weight, 1.0)
      )

    link
  end
end
