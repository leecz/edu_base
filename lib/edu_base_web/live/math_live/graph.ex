defmodule EduBaseWeb.MathLive.Graph do
  @moduledoc "Algebrica 高等数学与原文阅读。"
  use EduBaseWeb, :live_view

  alias EduBase.Algebrica

  @impl true
  def mount(_params, _session, socket), do: {:ok, socket}

  @impl true
  def handle_params(params, _uri, socket) do
    graph = Algebrica.graph()

    filters = %{
      q: Map.get(params, "q", "") |> String.trim(),
      category: blank_to_nil(params["category"]),
      language: Map.get(params, "language", "all")
    }

    filters =
      if filters.language in ~w(all en it), do: filters, else: %{filters | language: "all"}

    result = Algebrica.filter(graph, filters)
    selected = select_entry(params, socket, result, graph)

    content_language =
      if socket.assigns.live_action == :read do
        normalize_content_language(params["lang"])
      else
        socket.assigns[:content_language] || "en"
      end

    socket =
      socket
      |> assign(
        :page_title,
        if(socket.assigns.live_action == :read && selected,
          do: Algebrica.content_for(selected, content_language).title,
          else: "高等数学"
        )
      )
      |> assign(:filters, filters)
      |> assign(:search_form, to_form(%{"q" => filters.q}))
      |> assign(
        :filter_form,
        to_form(%{"category" => filters.category || "all", "language" => filters.language})
      )
      |> assign(:stats, graph.stats)
      |> assign(:categories, graph.categories)
      |> assign(:entries, result.entries)
      |> assign(:selected, selected)
      |> assign(
        :related,
        if(selected, do: Algebrica.related_entries(selected.id, graph), else: [])
      )
      |> assign(:graph_payload, graph_payload(result, selected))
      |> assign(:visible_ids, MapSet.new(result.entries, & &1.id))
      |> assign(:content_language, content_language)
      |> assign(:content_html, nil)
      |> assign(:clear_selection, false)

    socket =
      if socket.assigns.live_action == :read && selected do
        content = Algebrica.content_for(selected, content_language)
        assign(socket, :content_html, Algebrica.render_entry(content, graph))
      else
        socket
      end

    {:noreply,
     if connected?(socket) && socket.assigns.live_action != :read do
       push_event(socket, "graph:update", socket.assigns.graph_payload)
     else
       socket
     end}
  end

  @impl true
  def handle_event("search", %{"q" => q}, socket) do
    filters = %{socket.assigns.filters | q: String.trim(q)}
    {:noreply, push_patch(socket, to: graph_path(filters))}
  end

  def handle_event("filter", params, socket) do
    filters = %{
      socket.assigns.filters
      | category: blank_to_nil(params["category"]),
        language: params["language"] || "all"
    }

    {:noreply, push_patch(socket, to: graph_path(filters))}
  end

  def handle_event("select_node", %{"id" => id}, socket) do
    if MapSet.member?(socket.assigns.visible_ids, id) do
      {:noreply, put_selection(socket, Algebrica.get_entry!(id))}
    else
      {:noreply, socket}
    end
  end

  def handle_event("clear_selection", _params, socket) do
    {:noreply, put_selection(socket, nil)}
  end

  def handle_event("change_language", %{"language" => language}, socket) do
    selected = socket.assigns.selected

    if selected && language in Algebrica.available_languages(selected) do
      socket = assign(socket, :content_language, language)

      socket =
        if socket.assigns.live_action == :read do
          content = Algebrica.content_for(selected, language)

          assign(socket,
            content_html: Algebrica.render_entry(content),
            page_title: content.title
          )
        else
          socket
        end

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  defp put_selection(socket, selected) do
    graph = Algebrica.graph()
    payload = %{socket.assigns.graph_payload | selected_id: selected && selected.id}

    content_language =
      if not is_nil(selected) && socket.assigns[:content_language] == "zh-CN" &&
           "zh-CN" in Algebrica.available_languages(selected) do
        "zh-CN"
      else
        "en"
      end

    socket
    |> assign(:selected, selected)
    |> assign(:related, if(selected, do: Algebrica.related_entries(selected.id, graph), else: []))
    |> assign(:graph_payload, payload)
    |> assign(:content_language, content_language)
    |> assign(:clear_selection, is_nil(selected))
    |> push_event("graph:update", payload)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} wide={@live_action != :read}>
      <%= if @live_action == :read && @selected do %>
        <.reader
          entry={@selected}
          content_html={@content_html}
          content_language={@content_language}
          related={@related}
          filters={@filters}
        />
      <% else %>
        <.graph_workspace
          stats={@stats}
          categories={@categories}
          filters={@filters}
          search_form={@search_form}
          filter_form={@filter_form}
          entries={@entries}
          selected={@selected}
          related={@related}
          graph_payload={@graph_payload}
          content_language={@content_language}
        />
      <% end %>
    </Layouts.app>
    """
  end

  defp graph_workspace(assigns) do
    ~H"""
    <div id="math-graph-page" class="space-y-5">
      <header class="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
        <div>
          <h1 class="text-2xl font-semibold tracking-tight">高等数学</h1>
          <p class="mt-1 text-sm text-base-content/65">
            Algebrica 大学数学知识库 · {@stats.documents} 篇内容 · {@stats.connections} 条关联 · {@stats.media} 幅插图
          </p>
        </div>
        <.button
          :if={@selected}
          id="read-selected"
          navigate={reader_path(@selected, @content_language)}
          variant="primary"
          size="sm"
        >
          阅读当前条目 <.icon name="hero-arrow-right" class="size-4" />
        </.button>
      </header>

      <div class="grid gap-3 lg:grid-cols-[minmax(0,1fr)_auto]">
        <.form for={@search_form} id="math-graph-search" phx-submit="search" class="flex gap-2">
          <div class="relative min-w-0 flex-1">
            <.icon
              name="hero-magnifying-glass"
              class="pointer-events-none absolute left-3 top-1/2 z-10 size-4 -translate-y-1/2 text-base-content/45"
            />
            <.input
              field={@search_form[:q]}
              type="search"
              placeholder="搜索概念、标签或摘要，如 chain rule"
              autocomplete="off"
              class="w-full rounded-md border border-base-300 bg-base-100 py-2 pl-9 pr-3 text-sm outline-none transition-colors focus:border-primary"
            />
          </div>
          <.button type="submit" variant="outline">搜索</.button>
        </.form>

        <.form for={@filter_form} id="math-graph-filters" phx-change="filter" class="flex">
          <.input
            field={@filter_form[:category]}
            type="select"
            options={[{"全部领域", "all"} | Enum.map(@categories, &{&1.label, &1.id})]}
            aria-label="按数学领域筛选"
          />
        </.form>
      </div>

      <div class="grid items-start gap-5 xl:grid-cols-[minmax(0,1fr)_320px]">
        <section
          id="concept-network"
          class="overflow-hidden rounded-lg border border-base-300 bg-base-100"
        >
          <div class="flex items-center justify-between gap-3 border-b border-base-300 px-4 py-3">
            <div>
              <h2 class="text-base font-semibold">概念网络</h2>
              <p class="mt-0.5 text-xs text-base-content/60">拖动旋转三维网络，使用按钮或滚轮缩放，点击节点查看关联</p>
            </div>
            <span id="graph-result-count" class="shrink-0 text-sm tabular-nums text-base-content/65">
              {length(@entries)} 个节点
            </span>
          </div>

          <div
            id="math-knowledge-graph"
            phx-hook="MathKnowledgeGraph"
            phx-update="ignore"
            data-graph={Jason.encode!(@graph_payload)}
            class="relative h-[520px] w-full overflow-hidden bg-base-100 sm:h-[620px]"
            aria-label="可交互的数学概念关系图"
          >
            <p class="absolute inset-0 grid place-items-center text-sm text-base-content/60">
              正在整理概念网络…
            </p>
            <div class="absolute right-3 top-3 z-10 flex overflow-hidden rounded-md border border-base-300 bg-base-100">
              <button
                type="button"
                data-graph-action="zoom-in"
                class="grid size-9 place-items-center hover:bg-base-200"
                aria-label="放大图谱"
              >
                <.icon name="hero-plus" class="size-4" />
              </button>
              <button
                type="button"
                data-graph-action="zoom-out"
                class="grid size-9 place-items-center border-l border-base-300 hover:bg-base-200"
                aria-label="缩小图谱"
              >
                <.icon name="hero-minus" class="size-4" />
              </button>
              <button
                type="button"
                data-graph-action="fit"
                class="grid size-9 place-items-center border-l border-base-300 hover:bg-base-200"
                aria-label="显示全部节点"
              >
                <.icon name="hero-arrows-pointing-out" class="size-4" />
              </button>
            </div>
            <div id="graph-empty" class="absolute inset-0 hidden place-items-center p-8 text-center">
              <p class="text-sm text-base-content/60">没有匹配的概念，请调整搜索或筛选条件。</p>
            </div>
          </div>
        </section>

        <.node_panel
          :if={@selected}
          entry={@selected}
          related={@related}
          filters={@filters}
          content_language={@content_language}
        />

        <section
          :if={!@selected}
          id="graph-no-selection"
          class="rounded-lg border border-base-300 bg-base-100 p-5"
        >
          <h2 class="text-base font-semibold">
            {if @entries == [], do: "未找到条目", else: "未选择节点"}
          </h2>
          <p class="mt-2 text-sm text-base-content/65">
            {if @entries == [],
              do: "换一个关键词，或清除筛选后浏览完整图谱。",
              else: "点击图中的节点查看摘要、关联概念与完整原文。"}
          </p>
          <.button
            :if={@entries == []}
            id="clear-filters"
            navigate={~p"/advanced-math"}
            variant="outline"
            size="sm"
            class="mt-4"
          >
            清除筛选
          </.button>
        </section>
      </div>

      <footer class="flex flex-col gap-2 text-xs text-base-content/60 sm:flex-row sm:items-center sm:justify-between">
        <p>节点与关联由原始 Markdown 自动生成，当前展示 {length(@entries)} 篇英文内容。</p>
        <a
          href="https://algebrica.org"
          target="_blank"
          rel="noopener noreferrer"
          class="inline-flex items-center gap-1 hover:text-primary"
        >
          内容来源 Algebrica · CC BY-NC 4.0
          <.icon name="hero-arrow-top-right-on-square" class="size-3.5" />
        </a>
      </footer>
    </div>
    """
  end

  defp node_panel(assigns) do
    assigns =
      assign(
        assigns,
        :content,
        Algebrica.content_for(assigns.entry, assigns.content_language)
      )

    ~H"""
    <aside id="graph-node-panel" class="overflow-hidden rounded-lg border border-base-300 bg-base-100">
      <div class="p-5">
        <div class="flex flex-wrap items-center gap-2 text-xs text-base-content/60">
          <span>{@entry.category_label}</span>
          <span aria-hidden="true">·</span>
          <span>{language_label(@content_language)}</span>
          <span aria-hidden="true">·</span>
          <span class="tabular-nums">{@entry.degree} 条关联</span>
        </div>
        <h2 id="selected-node-title" class="mt-2 text-xl font-semibold tracking-tight">
          {@content.title}
        </h2>
        <p class="mt-3 text-sm leading-6 text-base-content/75">{@content.summary}</p>
        <div :if={@content.tags != []} class="mt-4 flex flex-wrap gap-1.5">
          <span
            :for={tag <- Enum.take(@content.tags, 6)}
            class="rounded bg-base-200 px-2 py-1 text-xs text-base-content/70"
          >
            {tag}
          </span>
        </div>
        <.language_switch
          id="node-language"
          languages={Algebrica.available_languages(@entry)}
          current={@content_language}
        />
        <.button
          id="read-node"
          navigate={reader_path(@entry, @content_language)}
          variant="primary"
          size="sm"
          class="mt-5 w-full"
        >
          阅读全文 <.icon name="hero-book-open" class="size-4" />
        </.button>
      </div>
      <div class="border-t border-base-300 p-5">
        <h3 class="text-sm font-semibold">直接关联</h3>
        <div :if={@related == []} class="mt-3 text-sm text-base-content/60">这是一个独立条目，暂无内部链接。</div>
        <nav class="mt-2 space-y-1" aria-label="直接关联概念">
          <button
            :for={entry <- Enum.take(@related, 8)}
            type="button"
            phx-click="select_node"
            phx-value-id={entry.id}
            id={"related-#{entry.id}"}
            class="group flex w-full items-center gap-2 rounded-md px-2 py-2 text-left text-sm hover:bg-base-200"
          >
            <span class="min-w-0 flex-1 truncate group-hover:text-primary">{entry.title}</span>
            <span class="shrink-0 text-xs tabular-nums text-base-content/50">{entry.degree}</span>
          </button>
        </nav>
      </div>
    </aside>
    """
  end

  defp reader(assigns) do
    assigns =
      assign(
        assigns,
        :content,
        Algebrica.content_for(assigns.entry, assigns.content_language)
      )

    ~H"""
    <div id="math-graph-reader" class="space-y-6">
      <div>
        <.link
          navigate={graph_path(@filters, @entry.id)}
          id="back-to-graph"
          class="inline-flex items-center gap-1.5 text-sm text-base-content/65 hover:text-primary"
        >
          <.icon name="hero-arrow-left" class="size-4" /> 返回高等数学
        </.link>
      </div>

      <div class="grid items-start gap-8 xl:grid-cols-[minmax(0,1fr)_280px]">
        <article class="min-w-0">
          <header class="border-b border-base-300 pb-5">
            <p class="text-sm text-base-content/60">
              {@entry.category_label} · {language_label(@content_language)}
            </p>
            <h1 class="mt-2 text-3xl font-semibold tracking-tight">{@content.title}</h1>
            <div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-2 text-sm">
              <a
                :if={@entry.source}
                href={@entry.source}
                target="_blank"
                rel="noopener noreferrer"
                class="inline-flex items-center gap-1 text-primary hover:underline"
              >
                查看 Algebrica 原页 <.icon name="hero-arrow-top-right-on-square" class="size-3.5" />
              </a>
              <span class="text-base-content/55">{@entry.license || "CC BY-NC 4.0"}</span>
            </div>
            <.language_switch
              id="reader-language"
              languages={Algebrica.available_languages(@entry)}
              current={@content_language}
            />
          </header>

          <div id="algebrica-content" class="algebrica-prose mt-6">
            {raw(@content_html)}
          </div>

          <footer class="mt-10 rounded-lg bg-base-100 p-4 text-sm text-base-content/65">
            本文内容由 Algebrica 发布，依据 CC BY-NC 4.0 署名—非商业性使用许可接入。
          </footer>
        </article>

        <aside class="rounded-lg border border-base-300 bg-base-100 p-4 xl:sticky xl:top-24">
          <h2 class="text-sm font-semibold">继续探索</h2>
          <nav class="mt-2 space-y-1" aria-label="相关数学条目">
            <.link
              :for={entry <- Enum.take(@related, 12)}
              navigate={reader_path(entry, @content_language)}
              id={"reader-related-#{entry.id}"}
              class="block rounded-md px-2 py-2 text-sm hover:bg-base-200 hover:text-primary"
            >
              {entry.title}
            </.link>
          </nav>
        </aside>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :languages, :list, required: true
  attr :current, :string, required: true

  defp language_switch(assigns) do
    ~H"""
    <div
      :if={length(@languages) > 1}
      id={@id}
      class="mt-4 inline-flex overflow-hidden rounded-md border border-base-300"
      aria-label="内容语言"
    >
      <button
        :for={language <- @languages}
        type="button"
        id={"#{@id}-#{language}"}
        phx-click="change_language"
        phx-value-language={language}
        aria-pressed={if(@current == language, do: "true", else: "false")}
        class={[
          "px-3 py-1.5 text-xs transition-colors",
          if(@current == language,
            do: "bg-base-300 font-medium text-base-content",
            else: "bg-base-100 text-base-content/60 hover:bg-base-200"
          )
        ]}
      >
        {language_label(language)}
      </button>
    </div>
    """
  end

  defp select_entry(params, socket, result, graph) do
    requested_id = params["id"]
    previous_id = socket.assigns[:selected] && socket.assigns.selected.id
    available_ids = MapSet.new(result.entries, & &1.id)

    cond do
      requested_id ->
        Algebrica.get_entry!(requested_id, graph)

      socket.assigns[:clear_selection] ->
        nil

      previous_id && MapSet.member?(available_ids, previous_id) ->
        Algebrica.get_entry(previous_id, graph)

      socket.assigns.live_action == :read ->
        nil

      MapSet.member?(available_ids, "derivatives") ->
        Algebrica.get_entry("derivatives", graph)

      true ->
        List.first(result.entries)
    end
  end

  defp graph_payload(result, selected) do
    layout = Algebrica.layout_3d()

    %{
      nodes:
        Enum.map(result.entries, fn entry ->
          coordinates = Map.get(layout, entry.id, %{})

          %{
            id: entry.id,
            title: entry.title,
            category: entry.category,
            category_label: entry.category_label,
            language: entry.language,
            degree: entry.degree,
            x: coordinates[:x],
            y: coordinates[:y],
            z: coordinates[:z],
            difficulty: coordinates[:difficulty]
          }
        end),
      edges: result.edges,
      selected_id: selected && selected.id
    }
  end

  defp graph_path(filters, id \\ nil) do
    query =
      %{q: filters.q, category: filters.category, language: filters.language}
      |> Enum.reject(fn {_key, value} -> value in [nil, "", "all"] end)
      |> Map.new()

    if id do
      ~p"/advanced-math/#{id}?#{query}"
    else
      ~p"/advanced-math?#{query}"
    end
  end

  defp reader_path(entry, language) do
    query = if language == "en", do: %{}, else: %{lang: language}
    ~p"/advanced-math/#{entry.id}/read?#{query}"
  end

  defp normalize_content_language("zh-CN"), do: "zh-CN"
  defp normalize_content_language(_), do: "en"
  defp language_label("zh-CN"), do: "中文"
  defp language_label(_), do: "English"

  defp blank_to_nil(value) when value in [nil, "", "all"], do: nil
  defp blank_to_nil(value), do: value
end
