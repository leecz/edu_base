defmodule EduBaseWeb.LearningLive.Index do
  @moduledoc """
  我的学习：集中展示当前用户全部已加入的学习项（含未到期），
  按类型分组，可移出学习或跳回来源页面。
  """
  use EduBaseWeb, :live_view

  import EduBaseWeb.LearningItems

  alias EduBase.Cognitive

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign_items(socket)}
  end

  @impl true
  def handle_event("remove_item", %{"type" => type, "ref_key" => ref_key}, socket) do
    user = socket.assigns.current_scope.user
    {:ok, :removed} = Cognitive.toggle_item(user, type, ref_key)

    {:noreply,
     socket
     |> assign_items()
     |> put_flash(:info, "已移出学习")}
  end

  defp assign_items(socket) do
    user = socket.assigns.current_scope.user
    items = Cognitive.list_items(user)
    now = DateTime.utc_now()

    groups =
      items
      |> Enum.group_by(fn %{item: item} -> item.type end)

    socket
    |> assign(:page_title, "我的学习")
    |> assign(:total, length(items))
    |> assign(:due_count, Cognitive.due_count(user, now))
    |> assign(:now, now)
    |> assign(:groups, groups)
  end

  defp due?(memory, now), do: DateTime.compare(memory.next_review_at, now) != :gt

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full">
        <.header>
          我的学习
          <:subtitle>
            共 {@total} 项学习中
            <span :if={@due_count > 0} class="text-primary font-medium">
              · {@due_count} 项待复习
            </span>
          </:subtitle>
          <:actions>
            <.button
              :if={@due_count > 0}
              navigate={~p"/review"}
              id="go-review"
              variant="primary"
              size="sm"
            >
              <.icon name="hero-arrow-path" class="size-4" /> 去复习（{@due_count}）
            </.button>
          </:actions>
        </.header>

        <div :if={@total == 0} class="mt-16 text-center" id="learning-empty">
          <.icon name="hero-bookmark" class="mx-auto size-14 text-base-content/30" />
          <p class="mt-4 text-lg font-medium">还没有学习项</p>
          <p class="mt-2 text-sm text-base-content/60">
            在词典、诗词或课文页点击「加入学习」，内容会出现在这里并进入复习队列
          </p>
          <div class="mt-6 flex flex-wrap justify-center gap-3">
            <.button navigate={~p"/dictionary/cn"} variant="outline" size="sm">中文词典</.button>
            <.button navigate={~p"/dictionary/en"} variant="outline" size="sm">英文词典</.button>
            <.button navigate={~p"/poetry"} variant="outline" size="sm">诗词</.button>
            <.button navigate={~p"/courses"} variant="outline" size="sm">新概念英语</.button>
          </div>
        </div>

        <section :for={type <- type_order()} :if={@groups[type] != []} class="mt-10">
          <h2 class="flex items-center gap-2 text-sm font-semibold text-base-content/50 uppercase tracking-wide">
            <span class={["badge badge-sm", type_badge_class(type)]}>{type_label(type)}</span>
            <span>{length(@groups[type] || [])} 项</span>
          </h2>

          <div class="mt-4 grid gap-4 sm:grid-cols-2 xl:grid-cols-3">
            <div
              :for={%{item: item, memory: memory} <- @groups[type] || []}
              id={"learning-item-#{item.id}"}
              class={[
                "rounded-xl border bg-base-100 p-5 transition-all hover:shadow-sm",
                if(due?(memory, @now),
                  do: "border-primary/50 shadow-sm",
                  else: "border-base-300"
                )
              ]}
            >
              <div class="flex items-start gap-2">
                <div class="min-w-0">
                  <%= if path = item_path(item) do %>
                    <.link
                      navigate={path}
                      class="text-lg font-semibold font-serif hover:text-primary transition-colors"
                    >
                      {item_title(item)}
                    </.link>
                  <% else %>
                    <span class="text-lg font-semibold font-serif">{item_title(item)}</span>
                  <% end %>
                  <p :if={item_subtitle(item)} class="mt-0.5 truncate text-sm text-base-content/55">
                    {item_subtitle(item)}
                  </p>
                </div>
                <.button
                  type="button"
                  id={"remove-item-#{item.id}"}
                  phx-click="remove_item"
                  phx-value-type={item.type}
                  phx-value-ref_key={item.ref_key}
                  data-confirm="确定把「#{item_title(item)}」移出学习？记忆进度会一并删除。"
                  aria-label={"移出学习：#{item_title(item)}"}
                  variant="text"
                  size="xs"
                  circle
                  class="ml-auto text-base-content/40 hover:text-error"
                >
                  <.icon name="hero-x-mark" class="size-4" />
                </.button>
              </div>

              <div class="mt-4 flex flex-wrap items-center gap-x-4 gap-y-1 text-xs text-base-content/55">
                <span class={[
                  "badge badge-xs",
                  if(due?(memory, @now), do: "badge-primary", else: "badge-ghost")
                ]}>
                  {due_label(memory.next_review_at, @now)}
                </span>
                <span>复习 {memory.reps} 次</span>
                <span>留存率 {round(memory.retrievability * 100)}%</span>
              </div>

              <div class="mt-3 flex items-center gap-2">
                <div
                  class="h-1.5 flex-1 overflow-hidden rounded-full bg-base-200"
                  role="progressbar"
                  aria-valuenow={memory.micro_score}
                  aria-valuemax="100"
                >
                  <div
                    class={[
                      "h-full rounded-full transition-all",
                      cond do
                        memory.micro_score >= 70 -> "bg-success"
                        memory.micro_score >= 30 -> "bg-warning"
                        true -> "bg-error/70"
                      end
                    ]}
                    style={"width: #{memory.micro_score}%"}
                  />
                </div>
                <span class="text-xs tabular-nums text-base-content/45">
                  掌握 {memory.micro_score}
                </span>
              </div>
            </div>
          </div>
        </section>
      </div>
    </Layouts.app>
    """
  end
end
