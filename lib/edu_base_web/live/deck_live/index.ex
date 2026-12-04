defmodule EduBaseWeb.DeckLive.Index do
  @moduledoc """
  我的学习集：新建/重命名/删除学习集，附卡片数、已点亮、已掌握、今日到期统计。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Decks
  alias EduBase.Decks.Deck

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "我的学习集")
     |> assign(:decks, Decks.list_decks_with_stats(socket.assigns.current_scope.user))
     |> assign(:new_form, deck_form(%Deck{}))
     |> assign(:editing_deck_id, nil)
     |> assign(:edit_form, nil)}
  end

  @impl true
  def handle_event("create_deck", %{"deck" => params}, socket) do
    user = socket.assigns.current_scope.user

    case Decks.create_deck(user, params) do
      {:ok, _deck} ->
        {:noreply,
         socket
         |> assign(:decks, Decks.list_decks_with_stats(user))
         |> assign(:new_form, deck_form(%Deck{}))}

      {:error, changeset} ->
        {:noreply, assign(socket, :new_form, to_form(changeset))}
    end
  end

  def handle_event("edit_deck", %{"id" => id}, socket) do
    deck = Decks.get_deck!(socket.assigns.current_scope.user, id)

    {:noreply,
     socket
     |> assign(:editing_deck_id, deck.id)
     |> assign(:edit_form, deck_form(deck))}
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, socket |> assign(:editing_deck_id, nil) |> assign(:edit_form, nil)}
  end

  def handle_event("save_deck", %{"deck" => params}, socket) do
    user = socket.assigns.current_scope.user
    deck = Decks.get_deck!(user, socket.assigns.editing_deck_id)

    case Decks.update_deck(deck, params) do
      {:ok, _deck} ->
        {:noreply,
         socket
         |> assign(:decks, Decks.list_decks_with_stats(user))
         |> assign(:editing_deck_id, nil)
         |> assign(:edit_form, nil)}

      {:error, changeset} ->
        {:noreply, assign(socket, :edit_form, to_form(changeset))}
    end
  end

  def handle_event("delete_deck", %{"id" => id}, socket) do
    user = socket.assigns.current_scope.user
    deck = Decks.get_deck!(user, id)
    {:ok, _} = Decks.delete_deck(deck)

    {:noreply, assign(socket, :decks, Decks.list_decks_with_stats(user))}
  end

  defp deck_form(deck), do: to_form(Decks.change_deck(deck), as: :deck)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto w-full max-w-3xl">
        <.header>
          我的学习集
          <:subtitle>自定义问答卡片，加入复习后按 FSRS 调度</:subtitle>
        </.header>

        <.form
          for={@new_form}
          id="new-deck-form"
          phx-submit="create_deck"
          class="mt-6 rounded-2xl border border-base-300 bg-base-100 p-5 shadow-sm"
        >
          <div class="flex flex-wrap items-end gap-3">
            <.input
              field={@new_form[:title]}
              type="text"
              id="new-deck-title"
              label="学习集名称"
              placeholder="如：三年级英语单词"
              required
              class="input input-bordered input-sm w-64"
            />
            <.input
              field={@new_form[:description]}
              type="text"
              id="new-deck-description"
              label="描述（可空）"
              class="input input-bordered input-sm w-64"
            />
            <.button type="submit" id="create-deck" variant="primary" size="sm">
              <.icon name="hero-plus" class="size-4" /> 新建学习集
            </.button>
          </div>
        </.form>

        <div :if={@decks == []} id="decks-empty" class="mt-16 text-center text-base-content/55">
          <.icon name="hero-rectangle-stack" class="mx-auto size-12 text-base-content/30" />
          <p class="mt-4">还没有学习集，先建一个吧</p>
        </div>

        <div id="deck-list" class="mt-6 space-y-4">
          <div
            :for={%{deck: deck, cards: cards, lit: lit, mastered: mastered, due: due} <- @decks}
            id={"deck-#{deck.id}"}
            class="rounded-2xl border border-base-300 bg-base-100 p-5 shadow-sm"
          >
            <%= if @editing_deck_id == deck.id do %>
              <.form for={@edit_form} id="edit-deck-form" phx-submit="save_deck">
                <div class="flex flex-wrap items-end gap-3">
                  <.input
                    field={@edit_form[:title]}
                    type="text"
                    id="edit-deck-title"
                    label="名称"
                    required
                    class="input input-bordered input-sm w-56"
                  />
                  <.input
                    field={@edit_form[:description]}
                    type="text"
                    id="edit-deck-description"
                    label="描述"
                    class="input input-bordered input-sm w-56"
                  />
                  <.button type="submit" id="save-deck" variant="primary" size="sm">保存</.button>
                  <.button
                    type="button"
                    id="cancel-edit"
                    phx-click="cancel_edit"
                    variant="text"
                    size="sm"
                  >
                    取消
                  </.button>
                </div>
              </.form>
            <% else %>
              <div class="flex flex-wrap items-center gap-3">
                <.link navigate={~p"/decks/#{deck.id}"} class="text-lg font-semibold link link-hover">
                  {deck.title}
                </.link>
                <span :if={due > 0} class="badge badge-sm badge-primary">今日到期 {due}</span>
                <div class="ml-auto flex items-center gap-1">
                  <.button
                    type="button"
                    id={"edit-deck-#{deck.id}"}
                    phx-click="edit_deck"
                    phx-value-id={deck.id}
                    variant="text"
                    size="sm"
                  >
                    <.icon name="hero-pencil-square" class="size-4" />
                  </.button>
                  <.button
                    type="button"
                    id={"delete-deck-#{deck.id}"}
                    phx-click="delete_deck"
                    phx-value-id={deck.id}
                    data-confirm="确定删除该学习集及全部卡片？相关卡片将移出复习。"
                    variant="text"
                    size="sm"
                  >
                    <.icon name="hero-trash" class="size-4" />
                  </.button>
                </div>
              </div>
              <p :if={deck.description} class="mt-1 text-sm text-base-content/60">
                {deck.description}
              </p>
              <p class="mt-3 text-sm text-base-content/65">
                卡片 {cards} · 已点亮 {lit} · 已掌握 {mastered}
              </p>
              <.button navigate={~p"/decks/#{deck.id}"} variant="outline" size="sm" class="mt-3">
                管理卡片 →
              </.button>
            <% end %>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
