defmodule EduBaseWeb.Admin.KnowledgeLive.Index do
  @moduledoc """
  管理端 · 知识点图谱：节点列表（按学科过滤）、新建/编辑/删除节点、重新播种。
  先修边与学习项挂载在节点详情页维护（/admin/knowledge/:id）。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Knowledge
  alias EduBase.Knowledge.Node

  @subjects [{"english", "英语"}, {"chinese", "语文"}, {"math", "数学"}]
  @bloom_levels [{"remember", "记忆"}, {"understand", "理解"}, {"apply", "应用"}, {"analyze", "分析"}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "知识点图谱")
     |> assign(:editing, nil)
     |> assign(:node_form, nil)}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    subject =
      if params["subject"] in ["english", "chinese", "math"], do: params["subject"], else: nil

    {:noreply,
     socket
     |> assign(:subject, subject)
     |> assign(:rows, Knowledge.list_nodes_with_stats(subject))}
  end

  @impl true
  def handle_event("new_node", _params, socket) do
    {:noreply,
     socket
     |> assign(:editing, :new)
     |> assign(
       :node_form,
       to_form(node_params(%Node{subject: socket.assigns.subject || "english"}), as: :node)
     )}
  end

  def handle_event("edit_node", %{"id" => id}, socket) do
    node = Knowledge.get_node!(id)

    {:noreply,
     socket
     |> assign(:editing, node)
     |> assign(:node_form, to_form(node_params(node), as: :node))}
  end

  def handle_event("cancel_form", _params, socket) do
    {:noreply, assign(socket, editing: nil, node_form: nil)}
  end

  def handle_event("save_node", %{"node" => params}, socket) do
    params = normalize_params(params)

    result =
      case socket.assigns.editing do
        :new -> Knowledge.create_node(params)
        %Node{} = node -> Knowledge.update_node(node, params)
      end

    case result do
      {:ok, node} ->
        {:noreply,
         socket
         |> assign(:editing, nil)
         |> assign(:node_form, nil)
         |> assign(:rows, Knowledge.list_nodes_with_stats(socket.assigns.subject))
         |> put_flash(:info, "知识点「#{node.name}」已保存")}

      {:error, changeset} ->
        message = changeset |> Ecto.Changeset.traverse_errors(fn {msg, _} -> msg end) |> inspect()
        {:noreply, put_flash(socket, :error, "保存失败：#{message}")}
    end
  end

  def handle_event("delete_node", %{"id" => id}, socket) do
    node = Knowledge.get_node!(id)
    {:ok, _} = Knowledge.delete_node(node)

    {:noreply,
     socket
     |> assign(:rows, Knowledge.list_nodes_with_stats(socket.assigns.subject))
     |> assign(:editing, nil)
     |> put_flash(:info, "知识点「#{node.name}」已删除（其挂载与先修边一并移除）")}
  end

  def handle_event("run_seed", _params, socket) do
    %{nodes: nodes, links: links, edges: edges, warnings: warnings} =
      Knowledge.Seeder.seed()

    socket =
      socket
      |> assign(:rows, Knowledge.list_nodes_with_stats(socket.assigns.subject))
      |> put_flash(:info, "播种完成：#{nodes} 个节点、#{links} 条挂载、#{edges} 条先修边")

    socket =
      if warnings == [] do
        socket
      else
        put_flash(socket, :error, "部分锚点缺失：" <> Enum.join(warnings, "；"))
      end

    {:noreply, socket}
  end

  defp node_params(node) do
    %{
      "subject" => node.subject,
      "code" => node.code,
      "name" => node.name,
      "summary" => node.summary,
      "stage" => node.stage,
      "bloom_level" => node.bloom_level,
      "common_misconceptions" => Enum.join(node.common_misconceptions || [], "；")
    }
  end

  defp normalize_params(params) do
    misconceptions =
      params
      |> Map.get("common_misconceptions", "")
      |> String.split(~r/[；;，,\n]/u, trim: true)
      |> Enum.map(&String.trim/1)

    params
    |> Map.put("common_misconceptions", misconceptions)
    |> Map.new(fn {k, v} -> {k, if(v == "", do: nil, else: v)} end)
  end

  defp subject_label(subject) do
    @subjects |> Enum.find_value(subject, fn {key, label} -> if key == subject, do: label end)
  end

  defp bloom_label(level) do
    @bloom_levels |> Enum.find_value(level, fn {key, label} -> if key == level, do: label end)
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:subjects, @subjects)
      |> assign(:bloom_levels, @bloom_levels)

    ~H"""
    <div>
      <.header>
        知识点图谱
        <:subtitle>节点维护；先修边与学习项挂载在节点详情页维护</:subtitle>
        <:actions>
          <.button
            id="run-seed"
            phx-click="run_seed"
            data-confirm="重新执行种子数据（幂等 upsert），确认继续？"
            class="btn btn-outline btn-sm"
          >
            <.icon name="hero-arrow-path" class="size-4" /> 重新播种
          </.button>
          <.button id="new-node" phx-click="new_node" class="btn btn-primary btn-sm">
            <.icon name="hero-plus" class="size-4" /> 新建知识点
          </.button>
        </:actions>
      </.header>

      <div class="mt-6 flex gap-2" id="subject-filter">
        <.link
          patch={~p"/admin/knowledge"}
          class={["btn btn-sm", @subject == nil && "btn-primary", @subject && "btn-outline"]}
        >
          全部
        </.link>
        <.link
          :for={{key, label} <- @subjects}
          patch={~p"/admin/knowledge?#{%{subject: key}}"}
          class={["btn btn-sm", @subject == key && "btn-primary", @subject != key && "btn-outline"]}
        >
          {label}
        </.link>
      </div>

      <div
        :if={@editing}
        class="mt-6 rounded-2xl border border-primary/40 bg-base-100 p-6 shadow-sm"
        id="node-form-card"
      >
        <h2 class="font-semibold">{if(@editing == :new, do: "新建知识点", else: "编辑知识点")}</h2>
        <.form
          for={@node_form}
          id="node-form"
          phx-submit="save_node"
          class="mt-4 grid gap-4 sm:grid-cols-2"
        >
          <.input
            field={@node_form[:subject]}
            type="select"
            label="学科"
            options={@subjects |> Enum.map(fn {k, l} -> {l, k} end)}
          />
          <.input field={@node_form[:code]} type="text" label="编码（如 NCE1-L067）" />
          <.input field={@node_form[:name]} type="text" label="名称" required />
          <.input field={@node_form[:stage]} type="text" label="阶段（如 nce / poetry）" />
          <.input
            field={@node_form[:bloom_level]}
            type="select"
            label="认知层级"
            options={@bloom_levels |> Enum.map(fn {k, l} -> {l, k} end)}
          />
          <.input
            field={@node_form[:common_misconceptions]}
            type="text"
            label="常见误区（用；分隔）"
          />
          <div class="sm:col-span-2">
            <.input field={@node_form[:summary]} type="textarea" label="概要" rows="2" />
          </div>
          <div class="flex gap-2 sm:col-span-2">
            <button type="submit" class="btn btn-primary btn-sm" phx-disable-with="保存中…">
              保存
            </button>
            <button type="button" phx-click="cancel_form" class="btn btn-ghost btn-sm">取消</button>
          </div>
        </.form>
      </div>

      <div class="mt-6 overflow-x-auto">
        <table class="table w-full" id="nodes-table">
          <thead>
            <tr>
              <th>名称</th>
              <th>学科</th>
              <th>编码</th>
              <th>认知层级</th>
              <th>挂载</th>
              <th>先修边</th>
              <th>操作</th>
            </tr>
          </thead>
          <tbody>
            <tr :if={@rows == []}>
              <td colspan="7" class="py-8 text-center text-base-content/50">
                还没有知识点，点击「新建知识点」或「重新播种」
              </td>
            </tr>
            <tr :for={%{node: node, links: links, edges: edges} <- @rows} id={"node-#{node.id}"}>
              <td>
                <.link navigate={~p"/admin/knowledge/#{node.id}"} class="font-medium link-hover">
                  {node.name}
                </.link>
                <p
                  :if={node.summary}
                  class="mt-0.5 line-clamp-1 max-w-xs text-xs text-base-content/50"
                >
                  {node.summary}
                </p>
              </td>
              <td><span class="badge badge-ghost badge-sm">{subject_label(node.subject)}</span></td>
              <td class="font-mono text-xs">{node.code}</td>
              <td class="text-sm">{bloom_label(node.bloom_level)}</td>
              <td class="tabular-nums">{links}</td>
              <td class="tabular-nums">{edges}</td>
              <td class="space-x-1 whitespace-nowrap">
                <.link
                  navigate={~p"/admin/knowledge/#{node.id}"}
                  id={"manage-#{node.id}"}
                  class="btn btn-ghost btn-xs"
                >
                  管理
                </.link>
                <.button
                  id={"edit-#{node.id}"}
                  phx-click="edit_node"
                  phx-value-id={node.id}
                  class="btn btn-ghost btn-xs"
                >
                  编辑
                </.button>
                <.button
                  id={"delete-#{node.id}"}
                  phx-click="delete_node"
                  phx-value-id={node.id}
                  data-confirm={"确定删除「#{node.name}」？其挂载与先修边会一并删除。"}
                  class="btn btn-ghost btn-xs text-error"
                >
                  删除
                </.button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </div>
    """
  end
end
