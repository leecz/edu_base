defmodule EduBaseWeb.Admin.ImportLive.Index do
  use EduBaseWeb, :live_view

  import Ecto.Query

  alias EduBase.Repo
  alias EduBase.Dictionary.ImportRun

  @dataset_names %{
    "chinese_chars" => "中文单字",
    "chinese_words" => "中文词语",
    "chinese_idioms" => "中文成语",
    "strokes" => "笔顺数据",
    "english_words" => "英文词条",
    "audio" => "音频"
  }

  @impl true
  def mount(_params, _session, socket) do
    runs =
      Repo.all(
        from r in ImportRun,
          order_by: [desc: r.inserted_at],
          limit: 50
      )

    {:ok,
     socket
     |> assign(:page_title, "数据导入")
     |> assign(:dataset_names, @dataset_names)
     |> assign(:runs, runs)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.header>
        数据导入
        <:subtitle>
          导入通过命令行执行：<code class="font-mono text-sm">mix edu_base.import &lt;dataset&gt;</code>
          （chinese_chars / chinese_words / chinese_idioms / strokes / all / verify），此处展示导入记录。
        </:subtitle>
      </.header>

      <div class="mt-8">
        <.table id="import-runs-table" rows={@runs} row_id={fn r -> "import-run-#{r.id}" end}>
          <:col :let={run} label="数据集">
            {Map.get(@dataset_names, run.dataset, run.dataset)}
          </:col>
          <:col :let={run} label="状态">
            <span class={[
              "badge",
              if(run.status == "success", do: "badge-success", else: "badge-error")
            ]}>
              {if run.status == "success", do: "成功", else: "失败"}
            </span>
            <p :if={run.error} class="mt-1 max-w-xs truncate text-xs text-error" title={run.error}>
              {run.error}
            </p>
          </:col>
          <:col :let={run} label="条数">{run.records_count}</:col>
          <:col :let={run} label="耗时">{run.duration_ms}ms</:col>
          <:col :let={run} label="来源 hash" class="font-mono text-xs">
            {run.source_hash && String.slice(run.source_hash, 0, 8)}
          </:col>
          <:col :let={run} label="时间">
            {Calendar.strftime(run.inserted_at, "%Y-%m-%d %H:%M:%S")}
          </:col>
          <:empty>还没有导入记录</:empty>
        </.table>
      </div>
    </div>
    """
  end
end
