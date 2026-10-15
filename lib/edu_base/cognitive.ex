defmodule EduBase.Cognitive do
  @moduledoc """
  认知层：用户与学习项（Learning.Item）的记忆状态管理与到期复习调度。

  学习项是全局注册表（`learning_items`），不随词典导入批量注册，
  由用户手动「加入学习」或学习行为触发；记忆状态（`user_item_memories`）
  才是用户级数据，用 SM-2 变体调度（见 `EduBase.Cognitive.Scheduler`）。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Learning.Item
  alias EduBase.Cognitive.{ItemMemory, Scheduler}

  ## 加入 / 移出学习

  @doc """
  切换某个学习项的学习状态。已加入则移出（删除记忆状态），
  未加入则注册学习项并创建初始记忆（次日到期）。
  返回 `{:ok, :added}` 或 `{:ok, :removed}`。
  """
  def toggle_item(%User{} = user, type, ref_key, payload \\ nil) do
    with {:ok, item} <- EduBase.Study.upsert_item(type, ref_key, payload) do
      case get_memory(user, item) do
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

        memory ->
          Repo.delete(memory)
          {:ok, :removed}
      end
    end
  end

  @doc "用户是否已把 `(type, ref_key)` 加入学习。"
  def learning?(%User{} = user, type, ref_key) do
    Repo.exists?(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id,
        where: m.user_id == ^user.id and i.type == ^type and i.ref_key == ^ref_key
    )
  end

  def get_memory(%User{} = user, %Item{} = item) do
    Repo.get_by(ItemMemory, user_id: user.id, learning_item_id: item.id)
  end

  ## 到期队列

  @doc """
  当前用户已到期的复习队列（按到期时间升序），
  返回 `[%{item: %Item{}, memory: %ItemMemory{}}]`。
  """
  def due_items(%User{} = user, now \\ DateTime.utc_now()) do
    Repo.all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id,
        where: m.user_id == ^user.id and m.next_review_at <= ^now,
        order_by: [asc: m.next_review_at],
        select: %{item: i, memory: m}
    )
  end

  def due_count(%User{} = user, now \\ DateTime.utc_now()) do
    Repo.one(
      from m in ItemMemory,
        where: m.user_id == ^user.id and m.next_review_at <= ^now,
        select: count(m.id)
    )
  end

  @doc """
  当前用户的全部学习项（含未到期），按类型与到期时间排序，
  返回 `[%{item: %Item{}, memory: %ItemMemory{}}]`。
  """
  def list_items(%User{} = user) do
    Repo.all(
      from m in ItemMemory,
        join: i in Item,
        on: i.id == m.learning_item_id,
        where: m.user_id == ^user.id,
        order_by: [asc: i.type, asc: m.next_review_at],
        select: %{item: i, memory: m}
    )
  end

  ## 复习记录

  @doc "按评级（1 遗忘 ~ 4 轻松）推进记忆调度并保存。"
  def record_review(%ItemMemory{} = memory, rating, now \\ DateTime.utc_now())
      when rating in 1..4 do
    attrs = Scheduler.next(memory, rating, now)

    memory
    |> ItemMemory.changeset(attrs)
    |> Repo.update()
  end
end
