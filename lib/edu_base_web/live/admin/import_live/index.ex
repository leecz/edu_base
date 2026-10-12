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
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <.header>
        数据导入
        <:subtitle>
          导入通过命令行执行：<code class="font-mono text-sm">mix edu_base.import &lt;dataset&gt;</code>
          （chinese_chars / chinese_words / chinese_idioms / strokes / all / verify），此处展示导入记录。
        </:subtitle>
      </.header>

      <div class="mt-8 overflow-x-auto">
        <table class="table w-full" id="import-runs-table">
          <thead>
            <tr>
              <th>数据集</th>
              <th>状态</th>
              <th>条数</th>
              <th>耗时</th>
              <th>来源 hash</th>
              <th>时间</th>
            </tr>
          </thead>
          <tbody>
            <tr :if={@runs == []}>
              <td colspan="6" class="text-center text-base-content/50 py-8">还没有导入记录</td>
            </tr>
            <tr :for={run <- @runs} id={"import-run-#{run.id}"}>
              <td>{Map.get(@dataset_names, run.dataset, run.dataset)}</td>
              <td>
                <span class={[
                  "badge",
                  if(run.status == "success", do: "badge-success", else: "badge-error")
                ]}>
                  {if run.status == "success", do: "成功", else: "失败"}
                </span>
                <p :if={run.error} class="mt-1 text-xs text-error max-w-xs truncate" title={run.error}>
                  {run.error}
                </p>
              </td>
              <td>{run.records_count}</td>
              <td>{run.duration_ms}ms</td>
              <td class="font-mono text-xs">
                {run.source_hash && String.slice(run.source_hash, 0, 8)}
              </td>
              <td>{Calendar.strftime(run.inserted_at, "%Y-%m-%d %H:%M:%S")}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </Layouts.app>
    """
  end
end
