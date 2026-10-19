defmodule Mix.Tasks.EduBase.Knowledge.Seed do
  @shortdoc "Seeds the knowledge graph (NCE grammar points + poem imagery)"

  @moduledoc """
  播种知识点图谱小样（docs/07 阶段 C），幂等可重复执行。
  实际逻辑在 `EduBase.Knowledge.Seeder`（管理端「重新播种」按钮也走它）。

      mix edu_base.knowledge.seed
  """

  use Mix.Task

  @impl true
  def run(_args) do
    Mix.Task.run("app.start")

    %{nodes: nodes, links: links, edges: edges, warnings: warnings} =
      EduBase.Knowledge.Seeder.seed()

    Enum.each(warnings, &Mix.shell().error("[knowledge] 警告：#{&1}"))
    Mix.shell().info("[knowledge] 播种完成：#{nodes} 个节点，#{links} 条挂载，#{edges} 条先修边")
  end
end
