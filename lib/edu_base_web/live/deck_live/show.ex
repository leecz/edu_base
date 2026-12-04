defmodule EduBaseWeb.DeckLive.Show do
  @moduledoc """
  学习集卡片管理：逐条增删改、批量粘贴导入、增量加入学习。
  卡片编辑后同步刷新复习页展示摘要；删除卡片/移出学习只清理记忆。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Decks
  alias EduBase.Decks.Card

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    user = socket.assigns.current_scope.user
    deck = Decks.get_deck!(user, id)
    entries = entries(user, deck)

    {:ok,
     socket
     |> assign(:page_title, deck.title)
     |> assign(:deck, deck)
     |> assign(:stats, Decks.deck_stats(user, deck))
     |> assign(:unlearned, Decks.unlearned_count(user, deck))
     |> assign(:new_card_form, card_form(%Card{}))
     |> assign(:editing_card_id, nil)
     |> assign(:edit_form, nil)
     |> assign(:import_form, to_form(%{"text" => ""}, as: :import))
     |> assign(:import_result, nil)
     |> stream(:cards, entries)}
  end

  @impl true
  def handle_event("create_card", %{"card" => params}, socket) do
    %{deck: deck} = socket.assigns
    user = socket.assigns.current_scope.user

    case Decks.create_card(deck, params) do
      {:ok, card} ->
        {:noreply,
         socket
         |> stream_insert(:cards, entry(user, card))
         |> assign(:new_card_form, card_form(%Card{}))
         |> refresh_stats(deck)}

      {:error, changeset} ->
        {:noreply, assign(socket, :new_card_form, to_form(changeset))}
    end
  end

  def handle_event("edit_card", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    card = Decks.get_card!(user, id)

    # stream 内的内容变化必须 re-stream 该卡片才会重渲染出编辑表单
    {:noreply,
     socket
     |> stream_insert(:cards, entry(user, card))
     |> assign(:editing_card_id, card.id)
     |> assign(:edit_form, card_form(card))}
  end

  def handle_event("cancel_edit_card", _params, socket) do
    user = socket.assigns.current_scope.user
    card = Decks.get_card!(user, socket.assigns.editing_card_id)

    {:noreply,
     socket
     |> stream_insert(:cards, entry(user, card))
     |> assign(:editing_card_id, nil)
     |> assign(:edit_form, nil)}
  end

  def handle_event("save_card", %{"card" => params}, socket) do
    user = socket.assigns.current_scope.user
    card = Decks.get_card!(user, socket.assigns.editing_card_id)

    case Decks.update_card(card, params) do
      {:ok, updated} ->
        {:noreply,
         socket
         |> stream_insert(:cards, entry(user, updated))
         |> assign(:editing_card_id, nil)
         |> assign(:edit_form, nil)}

      {:error, changeset} ->
        {:noreply, assign(socket, :edit_form, to_form(changeset))}
    end
  end

  def handle_event("delete_card", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    card = Decks.get_card!(user, id)
    {:ok, _} = Decks.delete_card(card)

    {:noreply,
     socket
     |> stream_delete(:cards, %{id: card.id, card: card, memory: nil})
     |> refresh_stats(socket.assigns.deck)}
  end

  def handle_event("toggle_learn", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    card = Decks.get_card!(user, id)

    if Decks.memory_for(user, card) do
      Decks.unlearn_card(user, card)
    else
      {:ok, _} = Decks.learn_card(user, card)
    end

    {:noreply,
     socket
     |> stream_insert(:cards, entry(user, card))
     |> refresh_stats(socket.assigns.deck)}
  end

  def handle_event("learn_deck", _params, socket) do
    %{deck: deck} = socket.assigns
    user = socket.assigns.current_scope.user
    {added, remaining} = Decks.learn_deck(user, deck)

    {:noreply,
     socket
     |> stream(:cards, entries(user, deck), reset: true)
     |> refresh_stats(deck)
     |> put_flash(:info, "已加入 #{added} 张卡片，剩余未学 #{remaining} 张")}
  end

  def handle_event("import", %{"import" => %{"text" => text}}, socket) do
    %{deck: deck} = socket.assigns
    user = socket.assigns.current_scope.user

    case Decks.import_cards(deck, text) do
      {:ok, result} ->
        {:noreply,
         socket
         |> stream(:cards, entries(user, deck), reset: true)
         |> refresh_stats(deck)
         |> assign(:import_result, result)
         |> assign(:import_form, to_form(%{"text" => ""}, as: :import))}

      {:error, :too_many_lines} ->
        {:noreply, put_flash(socket, :error, "一次最多导入 #{Decks.import_line_limit()} 行，请分批粘贴")}
    end
  end

  defp refresh_stats(socket, deck) do
    user = socket.assigns.current_scope.user

    socket
    |> assign(:stats, Decks.deck_stats(user, deck))
    |> assign(:unlearned, Decks.unlearned_count(user, deck))
  end

  defp entries(user, deck) do
    Enum.map(Decks.list_cards_with_memory(user, deck), fn %{card: card, memory: memory} ->
      %{id: card.id, card: card, memory: memory}
    end)
  end

  defp entry(user, card) do
    %{id: card.id, card: card, memory: Decks.memory_for(user, card)}
  end

  defp card_form(card), do: to_form(Decks.change_card(card), as: :card)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <div class="flex items-center gap-3 text-sm">
          <.link navigate={~p"/decks"} class="link link-hover text-base-content/60">← 我的学习集</.link>
        </div>

        <.header>
          {@deck.title}
          <:subtitle>
            卡片 {@stats.cards} · 已点亮 {@stats.lit} · 已掌握 {@stats.mastered}
            <span :if={@stats.due > 0}> · 今日到期 {@stats.due}</span>
          </:subtitle>
          <:actions>
            <.button
              :if={@unlearned > 0}
              type="button"
              id="learn-deck"
              phx-click="learn_deck"
              variant="primary"
              size="sm"
            >
              <.icon name="hero-bookmark" class="size-4" /> 加入学习（未学 {@unlearned} 张）
            </.button>
          </:actions>
        </.header>

        <.form
          for={@new_card_form}
          id="new-card-form"
          phx-submit="create_card"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-5 shadow-sm"
        >
          <div class="grid gap-3 sm:grid-cols-2">
            <.input
              field={@new_card_form[:front]}
              type="text"
              id="new-card-front"
              label="正面（问题）"
              placeholder="如：photosynthesis"
              required
              class="input input-bordered input-sm"
            />
            <.input
              field={@new_card_form[:back]}
              type="text"
              id="new-card-back"
              label="背面（答案）"
              placeholder="如：光合作用"
              required
              class="input input-bordered input-sm"
            />
          </div>
          <div class="mt-3 flex flex-wrap items-end gap-3">
            <.input
              field={@new_card_form[:note]}
              type="text"
              id="new-card-note"
              label="备注（可空，如例句/出处）"
              class="input input-bordered input-sm w-80"
            />
            <.button type="submit" id="create-card" variant="primary" size="sm">
              <.icon name="hero-plus" class="size-4" /> 添加卡片
            </.button>
          </div>
        </.form>

        <details
          class="mt-4 rounded-2xl border border-base-300 bg-base-100 p-5 shadow-sm"
          id="import-box"
        >
          <summary class="cursor-pointer text-sm font-medium text-base-content/70">
            批量粘贴导入（每行「正面｜背面｜备注」，备注可省，重复正面自动更新）
          </summary>
          <.form for={@import_form} id="import-form" phx-submit="import" class="mt-4">
            <textarea
              name="import[text]"
              rows="5"
              class="w-full rounded-xl border border-base-300 bg-base-100 p-3 font-mono text-sm"
              placeholder="photosynthesis｜光合作用｜Plants make food.\nmitochondria｜线粒体"
            ><%= @import_form[:text].value %></textarea>
            <.button type="submit" id="import-submit" variant="outline" size="sm" class="mt-2">
              导入
            </.button>
          </.form>
          <div :if={@import_result} id="import-result" class="mt-3 text-sm">
            <p class="text-success">
              新增 {@import_result.inserted} 张，更新 {@import_result.updated} 张
            </p>
            <div :if={@import_result.errors != []} class="mt-2 text-error">
              <p>跳过 {length(@import_result.errors)} 行格式错误：</p>
              <p :for={{no, line} <- Enum.take(@import_result.errors, 3)} class="text-xs">
                第 {no} 行：{line}
              </p>
            </div>
          </div>
        </details>

        <div id="cards" phx-update="stream" class="mt-6 space-y-3">
          <div class="hidden only:block text-center text-base-content/55" id="cards-empty">
            还没有卡片，先添加一张或批量导入
          </div>
          <div
            :for={{dom_id, %{card: card, memory: memory}} <- @streams.cards}
            id={dom_id}
            class="rounded-2xl border border-base-300 bg-base-100 p-4 shadow-sm"
          >
            <%= if @editing_card_id == card.id do %>
              <.form for={@edit_form} id="edit-card-form" phx-submit="save_card">
                <div class="grid gap-3 sm:grid-cols-2">
                  <.input
                    field={@edit_form[:front]}
                    type="text"
                    id="edit-card-front"
                    label="正面"
                    required
                    class="input input-bordered input-sm"
                  />
                  <.input
                    field={@edit_form[:back]}
                    type="text"
                    id="edit-card-back"
                    label="背面"
                    required
                    class="input input-bordered input-sm"
                  />
                </div>
                <div class="mt-3 flex flex-wrap items-end gap-3">
                  <.input
                    field={@edit_form[:note]}
                    type="text"
                    id="edit-card-note"
                    label="备注"
                    class="input input-bordered input-sm w-72"
                  />
                  <.button type="submit" id="save-card" variant="primary" size="sm">保存</.button>
                  <.button
                    type="button"
                    id="cancel-edit-card"
                    phx-click="cancel_edit_card"
                    variant="text"
                    size="sm"
                  >
                    取消
                  </.button>
                </div>
              </.form>
            <% else %>
              <div class="flex items-start justify-between gap-3">
                <div class="min-w-0">
                  <p class="font-semibold whitespace-pre-line">{card.front}</p>
                  <p class="mt-1 text-sm text-base-content/75 whitespace-pre-line">{card.back}</p>
                  <p
                    :if={card.note && card.note != ""}
                    class="mt-1 text-xs text-base-content/55 whitespace-pre-line"
                  >
                    {card.note}
                  </p>
                  <div class="mt-2 flex flex-wrap items-center gap-2 text-xs text-base-content/50">
                    <span
                      :if={memory && memory.stability >= 21.0}
                      class="badge badge-xs badge-success"
                    >
                      已掌握
                    </span>
                    <span
                      :if={memory && memory.stability < 21.0}
                      class="badge badge-xs badge-warning badge-outline"
                    >
                      学习中
                    </span>
                    <span :if={memory}>复习 {memory.reps} 次</span>
                  </div>
                </div>
                <div class="flex shrink-0 items-center gap-1">
                  <.button
                    type="button"
                    id={"toggle-learn-#{card.id}"}
                    phx-click="toggle_learn"
                    phx-value-id={card.id}
                    variant="text"
                    size="sm"
                    class={!memory && "text-base-content/50"}
                  >
                    <.icon
                      name={if(memory, do: "hero-bookmark-solid", else: "hero-bookmark")}
                      class="size-4"
                    />
                    {if(memory, do: "移出学习", else: "加入学习")}
                  </.button>
                  <.button
                    type="button"
                    id={"edit-card-#{card.id}"}
                    phx-click="edit_card"
                    phx-value-id={card.id}
                    variant="text"
                    size="sm"
                  >
                    <.icon name="hero-pencil-square" class="size-4" />
                  </.button>
                  <.button
                    type="button"
                    id={"delete-card-#{card.id}"}
                    phx-click="delete_card"
                    phx-value-id={card.id}
                    data-confirm="确定删除这张卡片？将同时移出复习。"
                    variant="text"
                    size="sm"
                  >
                    <.icon name="hero-trash" class="size-4" />
                  </.button>
                </div>
              </div>
            <% end %>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
