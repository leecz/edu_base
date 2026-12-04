defmodule Mix.Tasks.EduBase.Algebrica.Layout do
  @shortdoc "预计算 Algebrica 图谱的三维坐标"
  use Mix.Task

  @requirements ["app.start"]

  @impl true
  def run(_args) do
    graph = EduBase.Algebrica.graph()

    input = %{
      nodes: Enum.map(graph.entries, &Map.take(&1, [:id, :category, :language, :degree])),
      edges: graph.edges
    }

    script = Path.expand("assets/scripts/build_math_graph_3d.mjs", File.cwd!())
    input_path = Path.expand("data/algebrica/.layout-input.json", File.cwd!())
    File.write!(input_path, Jason.encode!(input))

    try do
      {output, 0} = System.cmd("node", [script, input_path], stderr_to_stdout: true)
      destination = Path.expand("priv/static/graph/algebrica-3d.json", File.cwd!())
      File.mkdir_p!(Path.dirname(destination))
      File.write!(destination, output)
      Mix.shell().info("已生成 #{length(graph.entries)} 个节点的三维布局：#{destination}")
    after
      File.rm(input_path)
    end
  end
end
