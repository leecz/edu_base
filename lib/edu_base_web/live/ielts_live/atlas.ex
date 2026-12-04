defmodule EduBaseWeb.IeltsLive.Atlas do
  @moduledoc """
  雅思图鉴：搜索（中英）、CEFR / 话题 / 学习状态筛选，分页浏览，
  点词条进入词卡详情。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.IeltsLive.Components

  alias EduBase.Ielts

  @states [
    {"all", "全部"},
    {"unseen", "未学"},
    {"learning", "学习中"},
    {"mastered", "已掌握"}
  ]

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  @impl true
  def handle_params(params, _uri, socket) do
    user = socket.assigns.current_scope.user

    filters = %{
      q: Map.get(params, "q", "") |> String.trim(),
      cefr: Map.get(params, "cefr"),
      topic: Map.get(params, "topic"),
      state: Map.get(params, "state", "all"),
      page: parse_page(params["page"])
    }

    result = Ielts.search(user, Map.put(filters, :per_page, 24))

    {:noreply,
     socket
     |> assign(:page_title, "雅思图鉴")
     |> assign(:filters, filters)
     |> assign(:search_form, to_form(%{"q" => filters.q}))
     |> assign(:result, result)
     |> assign(:topics, Ielts.topics())}
  end

  @impl true
  def handle_event("search", %{"q" => q}, socket) do
    {:noreply, push_patch(socket, to: build_path(%{socket.assigns.filters | q: q, page: 1}))}
  end

  def handle_event("filter", params, socket) do
    filters = %{
      socket.assigns.filters
      | cefr: blank_to_nil(params["cefr"]),
        topic: blank_to_nil(params["topic"]),
        state: params["state"] || "all",
        page: 1
    }

    {:noreply, push_patch(socket, to: build_path(filters))}
  end

  def handle_event("page", %{"page" => page}, socket) do
    filters = %{socket.assigns.filters | page: String.to_integer(page)}
    {:noreply, push_patch(socket, to: build_path(filters))}
  end

  defp blank_to_nil(nil), do: nil
  defp blank_to_nil(""), do: nil
  defp blank_to_nil(v), do: v

  defp parse_page(nil), do: 1

  defp parse_page(page) do
    case Integer.parse(page) do
      {n, ""} when n > 0 -> n
      _ -> 1
    end
  end

  defp build_path(filters) do
    query =
      %{
        q: filters.q,
        cefr: filters.cefr,
        topic: filters.topic,
        state: if(filters.state == "all", do: nil, else: filters.state),
        page: if(filters.page == 1, do: nil, else: filters.page)
      }
      |> Enum.reject(fn {_k, v} -> is_nil(v) or v == "" end)
      |> Map.new()

    ~p"/ielts/atlas?#{query}"
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-5xl">
        <.header>
          雅思图鉴
          <:subtitle>共 {plural(@result.total)} 个词条</:subtitle>
          <:actions>
            <.button navigate={~p"/ielts"} id="today-link" variant="outline" size="sm">
              <.icon name="hero-home" class="size-4" /> 今日
            </.button>
          </:actions>
        </.header>

        <.form for={@search_form} id="atlas-search-form" phx-submit="search" class="mt-6">
          <div class="flex items-center gap-3 rounded-full border border-base-300 bg-base-100 py-2 pl-5 pr-2 shadow-sm focus-within:border-primary/60">
            <.icon name="hero-magnifying-glass" class="size-5 shrink-0 text-base-content/40" />
            <input
              type="search"
              name="q"
              value={@filters.q}
              placeholder="搜英文单词或中文释义…"
              autocomplete="off"
              spellcheck="false"
              class="w-full bg-transparent text-base outline-none placeholder:text-base-content/40"
            />
            <.button type="submit" variant="primary" size="sm" class="rounded-full">搜索</.button>
          </div>
        </.form>

        <div id="atlas-filters" class="mt-4 space-y-2">
          <div class="flex flex-wrap gap-1.5">
            <.filter_chip
              active={is_nil(@filters.cefr)}
              event_value={%{"cefr" => "", "topic" => @filters.topic, "state" => @filters.state}}
              label="全部级别"
            />
            <.filter_chip
              :for={level <- Ielts.cefr_levels()}
              active={@filters.cefr == level}
              event_value={%{"cefr" => level, "topic" => @filters.topic, "state" => @filters.state}}
              label={level}
            />
          </div>
          <div class="flex flex-wrap gap-1.5">
            <.filter_chip
              active={is_nil(@filters.topic)}
              event_value={%{"cefr" => @filters.cefr, "topic" => "", "state" => @filters.state}}
              label="全部话题"
            />
            <.filter_chip
              :for={{key, label} <- @topics}
              active={@filters.topic == key}
              event_value={%{"cefr" => @filters.cefr, "topic" => key, "state" => @filters.state}}
              label={label}
            />
          </div>
          <div class="flex flex-wrap gap-1.5">
            <.filter_chip
              :for={{key, label} <- states()}
              active={@filters.state == key}
              event_value={%{"cefr" => @filters.cefr, "topic" => @filters.topic, "state" => key}}
              label={label}
            />
          </div>
        </div>

        <div
          :if={@result.entries == []}
          id="atlas-empty"
          class="mt-16 text-center text-base-content/50"
        >
          <.icon name="hero-magnifying-glass" class="mx-auto size-10" />
          <p class="mt-3">没有匹配的词条，换个条件试试</p>
        </div>

        <div id="atlas-grid" class="mt-6 grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
          <.link
            :for={%{word: word, memory: memory} <- @result.entries}
            navigate={~p"/ielts/word/#{word.slug}"}
            id={"word-card-#{word.slug}"}
            class="group overflow-hidden rounded-2xl border border-base-300 bg-base-100 shadow-sm transition-all hover:border-primary hover:shadow-md"
          >
            <div class="aspect-square overflow-hidden bg-base-200">
              <img
                :if={EduBase.Ielts.Word.has_media?(word, :img)}
                src={thumb_url(word)}
                alt={word.word}
                loading="lazy"
                class="h-full w-full object-cover transition-transform duration-300 group-hover:scale-105"
              />
            </div>
            <div class="p-3">
              <div class="flex items-center justify-between gap-2">
                <p class="truncate font-semibold">{word.word}</p>
                <span class="badge badge-xs badge-ghost shrink-0">{word.cefr}</span>
              </div>
              <p class="mt-0.5 truncate text-xs text-base-content/55">
                {EduBase.Ielts.Session.sense_pos(word)} {EduBase.Ielts.Session.sense_zh(word)}
              </p>
              <div class="mt-1.5">
                <.state_badge memory={memory} />
              </div>
            </div>
          </.link>
        </div>

        <div :if={total_pages(@result) > 1} class="mt-8 flex items-center justify-center gap-4">
          <.button
            :if={@result.page > 1}
            id="prev-page"
            phx-click="page"
            phx-value-page={@result.page - 1}
            variant="outline"
            size="sm"
          >
            <.icon name="hero-chevron-left" class="size-4" /> 上一页
          </.button>
          <span class="text-sm text-base-content/60">
            {@result.page} / {total_pages(@result)} 页
          </span>
          <.button
            :if={@result.page < total_pages(@result)}
            id="next-page"
            phx-click="page"
            phx-value-page={@result.page + 1}
            variant="outline"
            size="sm"
          >
            下一页 <.icon name="hero-chevron-right" class="size-4" />
          </.button>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp states, do: @states

  attr :active, :boolean, required: true
  attr :event_value, :map, required: true
  attr :label, :string, required: true

  defp filter_chip(assigns) do
    ~H"""
    <button
      type="button"
      phx-click="filter"
      {event_attrs(@event_value)}
      class={[
        "rounded-full border px-2.5 py-0.5 text-xs transition-colors",
        if(@active,
          do: "border-primary bg-primary/10 text-primary",
          else: "border-base-300 text-base-content/65 hover:border-primary/60 hover:text-primary"
        )
      ]}
    >
      {@label}
    </button>
    """
  end

  defp event_attrs(values) do
    Map.new(values, fn
      {k, nil} -> {String.to_atom("phx-value-#{k}"), ""}
      {k, v} -> {String.to_atom("phx-value-#{k}"), v}
    end)
  end

  defp total_pages(%{total: total, per_page: per_page}), do: ceil(total / per_page)

  defp plural(n), do: :erlang.integer_to_binary(n)
end
