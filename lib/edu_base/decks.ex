defmodule EduBase.Decks do
  @moduledoc """
  用户自定义学习集（Deck）与问答卡片（Card）。

  卡片通过 `learning_items`（type = `"custom_card"`，ref_key = 卡片 id）
  接入统一的 FSRS 记忆调度。删除卡片/学习集只清理用户记忆，
  保留学习项注册表与历史作答流水（外键不炸，重新加入可复用）。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Decks.{Deck, Card}
  alias EduBase.Learning.Item
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Study

  @type_ref "custom_card"
  @learn_batch_limit 100
  @import_line_limit 500

  def type_ref, do: @type_ref
  def learn_batch_limit, do: @learn_batch_limit
  def import_line_limit, do: @import_line_limit

  ## 权限收口的读取

  @doc "按 id 取当前用户的学习集，不存在或不是本人的抛 `Ecto.NoResultsError`。"
  def get_deck!(%User{} = user, id) do
    Repo.one!(from d in Deck, where: d.id == ^id and d.user_id == ^user.id)
  end

  @doc "按 id 取当前用户的卡片（join deck 校验归属）。"
  def get_card!(%User{} = user, id) do
    Repo.one!(
      from c in Card,
        join: d in Deck,
        on: c.deck_id == d.id,
        where: c.id == ^id and d.user_id == ^user.id,
        preload: [:deck]
    )
  end

  def get_card_by_front(deck, front) do
    Repo.get_by(Card, deck_id: deck.id, front: front)
  end

  ## 学习集 CRUD

  def change_deck(%Deck{} = deck, attrs \\ %{}), do: Deck.changeset(deck, attrs)

  def create_deck(%User{} = user, attrs) do
    %Deck{user_id: user.id}
    |> Deck.changeset(attrs)
    |> Repo.insert()
  end

  def update_deck(%Deck{} = deck, attrs) do
    deck
    |> Deck.changeset(attrs)
    |> Repo.update()
  end

  @doc "删除学习集：卡片随外键级联删除，同时清理全部相关记忆（保留学习项与历史流水）。"
  def delete_deck(%Deck{} = deck) do
    Repo.delete_all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id and i.type == @type_ref,
        join: c in Card,
        on: i.ref_key == fragment("cast(? as text)", c.id),
        where: c.deck_id == ^deck.id
    )

    Repo.delete(deck)
  end

  ## 卡片 CRUD

  def change_card(%Card{} = card, attrs \\ %{}), do: Card.changeset(card, attrs)

  def create_card(%Deck{} = deck, attrs) do
    %Card{deck_id: deck.id}
    |> Card.changeset(attrs)
    |> Repo.insert()
  end

  def update_card(%Card{} = card, attrs) do
    case card |> Card.changeset(attrs) |> Repo.update() do
      {:ok, updated} = ok ->
        refresh_payload(updated)
        ok

      error ->
        error
    end
  end

  @doc "删除卡片：清理相关记忆（保留学习项与历史流水）。"
  def delete_card(%Card{} = card) do
    Repo.delete_all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id and i.type == @type_ref,
        where: i.ref_key == ^to_string(card.id)
    )

    Repo.delete(card)
  end

  @doc "学习集卡片列表（按创建顺序），附带当前用户的记忆（未学为 nil）。"
  def list_cards_with_memory(%User{} = user, %Deck{} = deck) do
    Repo.all(
      from c in Card,
        left_join: i in Item,
        on: i.type == @type_ref and i.ref_key == fragment("cast(? as text)", c.id),
        left_join: m in ItemMemory,
        on: m.learning_item_id == i.id and m.user_id == ^user.id,
        where: c.deck_id == ^deck.id,
        order_by: [asc: c.id],
        preload: [:deck],
        select: %{card: c, memory: m}
    )
  end

  ## 学习集统计

  @doc "学习集列表，附统计：`%{deck, cards, lit, mastered, due}`。"
  def list_decks_with_stats(%User{} = user) do
    decks = Repo.all(from d in Deck, where: d.user_id == ^user.id, order_by: [asc: d.id])

    card_counts =
      Repo.all(
        from c in Card,
          join: d in Deck,
          on: c.deck_id == d.id and d.user_id == ^user.id,
          group_by: c.deck_id,
          select: {c.deck_id, count(c.id)}
      )
      |> Map.new()

    memory_stats =
      Repo.all(
        from m in ItemMemory,
          join: i in Item,
          on: i.id == m.learning_item_id and i.type == @type_ref,
          join: c in Card,
          on: i.ref_key == fragment("cast(? as text)", c.id),
          where: m.user_id == ^user.id,
          group_by: c.deck_id,
          select: %{
            deck_id: c.deck_id,
            lit: count(m.id),
            mastered: count(m.id) |> filter(m.stability >= 21.0),
            due: count(m.id) |> filter(m.next_review_at <= ^DateTime.utc_now())
          }
      )
      |> Map.new(&{&1.deck_id, &1})

    Enum.map(decks, fn deck ->
      stats = Map.get(memory_stats, deck.id, %{lit: 0, mastered: 0, due: 0})

      %{
        deck: deck,
        cards: Map.get(card_counts, deck.id, 0),
        lit: stats.lit,
        mastered: stats.mastered,
        due: stats.due
      }
    end)
  end

  @doc "单个学习集的统计：`%{cards, lit, mastered, due}`。"
  def deck_stats(%User{} = user, %Deck{} = deck) do
    [stats] = Enum.filter(list_decks_with_stats(user), &(&1.deck.id == deck.id))
    Map.take(stats, [:cards, :lit, :mastered, :due])
  end

  ## 加入 / 移出学习

  @doc "加入学习（幂等）：注册学习项并创建初始记忆（次日到期）。"
  def learn_card(%User{} = user, %Card{} = card) do
    {:ok, item} = Study.upsert_item(@type_ref, to_string(card.id), payload(card))

    case EduBase.Cognitive.get_memory(user, item) do
      nil ->
        now = DateTime.utc_now()

        %ItemMemory{}
        |> ItemMemory.changeset(%{
          user_id: user.id,
          learning_item_id: item.id,
          next_review_at: DateTime.add(now, 86400, :second)
        })
        |> Repo.insert()

        {:ok, :added}

      %ItemMemory{} ->
        {:ok, :already}
    end
  end

  @doc "移出学习：删除记忆（保留学习项与历史流水）。"
  def unlearn_card(%User{} = user, %Card{} = card) do
    if item = Study.get_item(@type_ref, to_string(card.id)) do
      case EduBase.Cognitive.get_memory(user, item) do
        nil -> :ok
        memory -> Repo.delete(memory)
      end
    end

    :ok
  end

  @doc "当前用户某张卡片的记忆（未加入学习返回 nil）。"
  def memory_for(%User{} = user, %Card{} = card) do
    if item = Study.get_item(@type_ref, to_string(card.id)) do
      EduBase.Cognitive.get_memory(user, item)
    end
  end

  @doc """
  整集增量加入学习：只加入未学的卡片，一次最多 #{@learn_batch_limit} 张。
  返回 `{实际加入数, 剩余未学数}`。
  """
  def learn_deck(%User{} = user, %Deck{} = deck, limit \\ @learn_batch_limit) do
    cards =
      Repo.all(
        from c in Card,
          left_join: i in Item,
          on: i.type == @type_ref and i.ref_key == fragment("cast(? as text)", c.id),
          left_join: m in ItemMemory,
          on: m.learning_item_id == i.id and m.user_id == ^user.id,
          where: c.deck_id == ^deck.id and is_nil(m.id),
          order_by: [asc: c.id],
          limit: ^limit,
          preload: [:deck]
      )

    added = Enum.count(cards, fn card -> match?({:ok, _}, learn_card(user, card)) end)
    {added, unlearned_count(user, deck)}
  end

  @doc "学习集中尚未加入学习的卡片数。"
  def unlearned_count(%User{} = user, %Deck{} = deck) do
    Repo.one(
      from c in Card,
        left_join: i in Item,
        on: i.type == @type_ref and i.ref_key == fragment("cast(? as text)", c.id),
        left_join: m in ItemMemory,
        on: m.learning_item_id == i.id and m.user_id == ^user.id,
        where: c.deck_id == ^deck.id and is_nil(m.id),
        select: count(c.id)
    )
  end

  ## 批量导入

  @doc """
  批量粘贴导入：每行 `正面｜背面｜备注`（全角/半角竖线均可，备注可省）。
  按 `(deck_id, front)` 幂等 upsert：新正面新增，已有正面更新背面与备注。
  返回 `%{inserted, updated, errors: [{行号, 原文}]}`；超过 #{@import_line_limit} 行报 `{:error, :too_many_lines}`。
  """
  def import_cards(%Deck{} = deck, text) do
    lines = text |> String.split(~r/\r\n|\n|\r/) |> Enum.with_index(1)

    if length(lines) > @import_line_limit do
      {:error, :too_many_lines}
    else
      result =
        Enum.reduce(lines, %{inserted: 0, updated: 0, errors: []}, fn {line, no}, acc ->
          case parse_line(line) do
            :skip ->
              acc

            :error ->
              %{acc | errors: acc.errors ++ [{no, line}]}

            {front, back, note} ->
              case get_card_by_front(deck, front) do
                nil ->
                  case create_card(deck, %{"front" => front, "back" => back, "note" => note}) do
                    {:ok, _} -> %{acc | inserted: acc.inserted + 1}
                    {:error, _} -> %{acc | errors: acc.errors ++ [{no, line}]}
                  end

                %Card{} = card ->
                  # 没有备注列时保留原备注，只更新背面
                  attrs =
                    if is_nil(note),
                      do: %{"back" => back},
                      else: %{"back" => back, "note" => note}

                  case update_card(card, attrs) do
                    {:ok, _} -> %{acc | updated: acc.updated + 1}
                    {:error, _} -> %{acc | errors: acc.errors ++ [{no, line}]}
                  end
              end
          end
        end)

      {:ok, result}
    end
  end

  defp parse_line(line) do
    case String.split(line, ~r/[｜|]/u, parts: 3) do
      [front, back] -> validate_line(front, back, nil)
      [front, back, note] -> validate_line(front, back, note)
      _ -> if String.trim(line) == "", do: :skip, else: :error
    end
  end

  defp validate_line(front, back, note) do
    front = String.trim(front)
    back = String.trim(back)
    note = if note, do: String.trim(note)

    if front == "" or back == "" do
      :error
    else
      {front, back, note}
    end
  end

  ## 展示摘要（learning_items.content_payload）

  def payload(%Card{} = card) do
    deck = if Ecto.assoc_loaded?(card.deck), do: card.deck, else: Repo.get!(Deck, card.deck_id)

    %{
      "front" => card.front,
      "back" => card.back,
      "note" => card.note,
      "deck" => deck.title,
      "deck_id" => deck.id
    }
  end

  # 编辑卡片后刷新复习页展示摘要（仅当学习项已存在）
  defp refresh_payload(%Card{} = card) do
    if Study.get_item(@type_ref, to_string(card.id)) do
      {:ok, _} = Study.upsert_item(@type_ref, to_string(card.id), payload(card))
    end

    :ok
  end
end
