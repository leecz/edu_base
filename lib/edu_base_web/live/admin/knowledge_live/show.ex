defmodule EduBaseWeb.Admin.KnowledgeLive.Show do
  @moduledoc """
  管理端 · 知识点详情：维护先修边（prerequisite_of）与学习项挂载（Q-Matrix）。
  节点基本信息在列表页编辑。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Repo
  alias EduBase.Knowledge
  alias EduBase.Knowledge.{Edge, ItemLink}

  @item_types [
    {"nce_lesson", "课文（NCE）"},
    {"englishpod_episode", "播客（EnglishPod）"},
    {"english_word", "英文单词"},
    {"chinese_char", "汉字"},
    {"chinese_word", "词语/成语"},
    {"poem", "诗词"},
    {"math_technique", "数学技巧"}
  ]

  @roles [{"primary", "主考点"}, {"prerequisite", "先修门槛"}, {"context", "应用背景"}]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:edge_form, to_form(%{"direction" => "incoming", "node_id" => ""}, as: :edge))
     |> assign(
       :link_form,
       to_form(%{"item_type" => "nce_lesson", "role" => "primary", "weight" => "1.0"}, as: :link)
     )}
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    {:noreply, load_node(socket, id)}
  end

  defp load_node(socket, id) do
    node = Knowledge.get_node!(id)

    socket
    |> assign(:page_title, "#{node.name} · 知识点图谱")
    |> assign(:node, node)
    |> assign(:candidates, edge_candidates(node))
  end

  # 可加边的候选节点：同学科、排除自身
  defp edge_candidates(node) do
    node.subject
    |> Knowledge.list_subject_nodes()
    |> Enum.reject(&(&1.id == node.id))
  end

  @impl true
  def handle_event(
        "add_edge",
        %{"edge" => %{"direction" => direction, "node_id" => other}},
        socket
      ) do
    node = socket.assigns.node
    other = String.to_integer(other)

    cond do
      other == node.id ->
        {:noreply, put_flash(socket, :error, "不能与自身建立先修关系")}

      true ->
        {source, target} =
          if direction == "incoming", do: {other, node.id}, else: {node.id, other}

        with %Knowledge.Node{} = source_node <- Repo.get(Knowledge.Node, source),
             %Knowledge.Node{} = target_node <- Repo.get(Knowledge.Node, target),
             {:ok, _edge} <-
               Knowledge.upsert_edge(source_node, target_node, "prerequisite_of") do
          {:noreply, socket |> load_node(node.id) |> put_flash(:info, "先修关系已保存")}
        else
          _ -> {:noreply, put_flash(socket, :error, "保存失败")}
        end
    end
  end

  def handle_event("remove_edge", %{"id" => id}, socket) do
    edge = Repo.get!(Edge, id)
    {:ok, _} = Knowledge.delete_edge(edge)
    {:noreply, load_node(socket, socket.assigns.node.id)}
  end

  def handle_event("add_link", %{"link" => params}, socket) do
    node = socket.assigns.node
    ref_key = String.trim(params["item_ref_key"] || "")

    {weight, _} = Float.parse(params["weight"] || "1.0")

    if ref_key == "" do
      {:noreply, put_flash(socket, :error, "请填写学习项标识（ref_key）")}
    else
      case Knowledge.upsert_link(node, params["item_type"], ref_key, params["role"], weight) do
        {:ok, _link} ->
          {:noreply, socket |> load_node(node.id) |> put_flash(:info, "挂载已保存")}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "保存失败")}
      end
    end
  end

  def handle_event("remove_link", %{"id" => id}, socket) do
    link = Repo.get!(ItemLink, id)
    {:ok, _} = Knowledge.delete_link(link)
    {:noreply, load_node(socket, socket.assigns.node.id)}
  end

  ## 展示辅助

  defp item_type_label(type) do
    @item_types |> Enum.find_value(type, fn {key, label} -> if key == type, do: label end)
  end

  defp role_label(role) do
    @roles |> Enum.find_value(role, fn {key, label} -> if key == role, do: label end)
  end

  # 尽力把 ref_key 解析成可读标题
  defp ref_label("nce_lesson", ref_key) do
    with {id, ""} <- Integer.parse(ref_key),
         %{} = lesson <- Repo.get(EduBase.Courses.Lesson, id) do
      lesson.title
    else
      _ -> ref_key
    end
  end

  defp ref_label("poem", digest) do
    case Repo.get_by(EduBase.Poetry.Poem, digest: digest) do
      nil -> String.slice(digest, 0, 12) <> "…"
      poem -> "#{poem.title}（#{poem.author}）"
    end
  end

  defp ref_label("math_technique", code) do
    case Repo.get_by(EduBase.Math.Technique, code: code) do
      nil -> code
      technique -> "#{technique.name}（#{technique.stage}·#{technique.grade}）"
    end
  end

  defp ref_label(_type, ref_key), do: ref_key

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:item_types, @item_types)
      |> assign(:roles, @roles)

    ~H"""
    <div>
      <div class="mb-6 flex items-center gap-3">
        <.link navigate={~p"/admin/knowledge"} class="text-sm text-base-content/60 hover:text-primary">
          ← 知识点图谱
        </.link>
      </div>

      <.header>
        {@node.name}
        <:subtitle>
          {item_type_label(@node.subject) || @node.subject}
          <span :if={@node.code}> · {@node.code}</span>
          <span :if={@node.summary}> — {@node.summary}</span>
        </:subtitle>
      </.header>

      <section class="mt-8 rounded-2xl border border-base-300 bg-base-100 p-6" id="edges-card">
        <h2 class="font-semibold">先修关系（prerequisite_of）</h2>

        <div class="mt-4 grid gap-6 md:grid-cols-2">
          <div>
            <h3 class="text-sm font-medium text-base-content/60">本节点的先修（先学它们）</h3>
            <ul class="mt-2 space-y-2" id="incoming-edges">
              <li
                :for={edge <- @node.incoming_edges}
                :if={edge.relation_type == "prerequisite_of"}
                id={"edge-#{edge.id}"}
                class="flex items-center gap-2 rounded-lg bg-base-200/60 px-3 py-2 text-sm"
              >
                <.link
                  navigate={~p"/admin/knowledge/#{edge.source_node.id}"}
                  class="link-hover font-medium"
                >
                  {edge.source_node.name}
                </.link>
                <span class="text-xs text-base-content/45">{edge.source_node.code}</span>
                <.button
                  id={"remove-edge-#{edge.id}"}
                  phx-click="remove_edge"
                  phx-value-id={edge.id}
                  class="btn btn-ghost btn-xs btn-circle ml-auto text-error"
                  aria-label="删除先修关系"
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </.button>
              </li>
              <li :if={@node.incoming_edges == []} class="text-sm text-base-content/45">暂无</li>
            </ul>
          </div>

          <div>
            <h3 class="text-sm font-medium text-base-content/60">以本节点为先修（后学它们）</h3>
            <ul class="mt-2 space-y-2" id="outgoing-edges">
              <li
                :for={edge <- @node.outgoing_edges}
                :if={edge.relation_type == "prerequisite_of"}
                id={"edge-#{edge.id}"}
                class="flex items-center gap-2 rounded-lg bg-base-200/60 px-3 py-2 text-sm"
              >
                <.link
                  navigate={~p"/admin/knowledge/#{edge.target_node.id}"}
                  class="link-hover font-medium"
                >
                  {edge.target_node.name}
                </.link>
                <span class="text-xs text-base-content/45">{edge.target_node.code}</span>
                <.button
                  id={"remove-edge-#{edge.id}"}
                  phx-click="remove_edge"
                  phx-value-id={edge.id}
                  class="btn btn-ghost btn-xs btn-circle ml-auto text-error"
                  aria-label="删除先修关系"
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </.button>
              </li>
              <li :if={@node.outgoing_edges == []} class="text-sm text-base-content/45">暂无</li>
            </ul>
          </div>
        </div>

        <.form
          for={@edge_form}
          id="edge-form"
          phx-submit="add_edge"
          class="mt-5 flex flex-wrap items-end gap-3 border-t border-base-300 pt-4"
        >
          <.input
            field={@edge_form[:direction]}
            type="select"
            label="方向"
            options={[{"所选节点是本节点的先修", "incoming"}, {"本节点是所选节点的先修", "outgoing"}]}
          />
          <.input
            field={@edge_form[:node_id]}
            type="select"
            label="节点"
            options={[{"请选择…", ""}] ++ Enum.map(@candidates, &{&1.name, &1.id})}
          />
          <button type="submit" class="btn btn-primary btn-sm" phx-disable-with="保存中…">
            添加先修边
          </button>
        </.form>
      </section>

      <section class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-6" id="links-card">
        <h2 class="font-semibold">学习项挂载（Q-Matrix）</h2>

        <div class="mt-4 overflow-x-auto">
          <table class="table w-full" id="links-table">
            <thead>
              <tr>
                <th>类型</th>
                <th>学习项</th>
                <th>角色</th>
                <th>权重</th>
                <th></th>
              </tr>
            </thead>
            <tbody>
              <tr :if={@node.item_links == []}>
                <td colspan="5" class="py-6 text-center text-base-content/50">还没有挂载</td>
              </tr>
              <tr :for={link <- @node.item_links} id={"link-#{link.id}"}>
                <td>
                  <span class="badge badge-ghost badge-sm">{item_type_label(link.item_type)}</span>
                </td>
                <td class="text-sm">
                  {ref_label(link.item_type, link.item_ref_key)}
                  <span class="ml-1 font-mono text-xs text-base-content/40">{link.item_ref_key}</span>
                </td>
                <td class="text-sm">{role_label(link.role)}</td>
                <td class="tabular-nums text-sm">{link.weight}</td>
                <td>
                  <.button
                    id={"remove-link-#{link.id}"}
                    phx-click="remove_link"
                    phx-value-id={link.id}
                    data-confirm="确定删除该挂载？"
                    class="btn btn-ghost btn-xs text-error"
                  >
                    删除
                  </.button>
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <.form
          for={@link_form}
          id="link-form"
          phx-submit="add_link"
          class="mt-5 grid gap-3 border-t border-base-300 pt-4 sm:grid-cols-5"
        >
          <.input
            field={@link_form[:item_type]}
            type="select"
            label="类型"
            options={@item_types |> Enum.map(fn {k, l} -> {l, k} end)}
          />
          <.input
            field={@link_form[:item_ref_key]}
            type="text"
            label="标识（课文 ID / 单词 / 汉字 / 诗 digest）"
            required
          />
          <.input
            field={@link_form[:role]}
            type="select"
            label="角色"
            options={@roles |> Enum.map(fn {k, l} -> {l, k} end)}
          />
          <.input field={@link_form[:weight]} type="text" label="权重（0.1 ~ 1.0）" />
          <div class="flex items-end">
            <button type="submit" class="btn btn-primary btn-sm" phx-disable-with="保存中…">
              添加挂载
            </button>
          </div>
        </.form>
      </section>
    </div>
    """
  end
end
