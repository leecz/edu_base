defmodule EduBase.Cognitive do
  @moduledoc """
  认知层：用户与学习项（Learning.Item）的记忆状态管理与到期复习调度。

  学习项是全局注册表（`learning_items`），不随词典导入批量注册，
  由用户手动「加入学习」或学习行为触发；记忆状态（`user_item_memories`）
  才是用户级数据，用 FSRS-6 调度（见 `EduBase.Cognitive.Scheduler`）。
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

  @doc "全站学习统计：到期数、已点亮、已掌握（稳定度≥21）、连续天数（按全部作答流水）。"
  def stats(%User{} = user) do
    %{
      due: due_count(user),
      lit: Repo.aggregate(from(m in ItemMemory, where: m.user_id == ^user.id), :count),
      mastered:
        Repo.aggregate(
          from(m in ItemMemory, where: m.user_id == ^user.id and m.stability >= 21.0),
          :count
        ),
      streak: streak(user)
    }
  end

  # 连续学习天数：今天有作答从今天往回数，否则从昨天起（按全部作答流水）
  defp streak(%User{} = user) do
    today = Date.utc_today()

    dates =
      Repo.all(
        from a in EduBase.Study.Attempt,
          where: a.user_id == ^user.id,
          group_by: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at),
          order_by: [desc: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at)],
          select: fragment("(? AT TIME ZONE 'UTC')::date", a.inserted_at)
      )

    case dates do
      [] ->
        0

      [latest | _] ->
        if Date.diff(today, latest) > 1 do
          0
        else
          start = if latest == today, do: today, else: Date.add(today, -1)
          count_streak(MapSet.new(dates), start, 0)
        end
    end
  end

  defp count_streak(dates, date, acc) do
    if MapSet.member?(dates, date) do
      count_streak(dates, Date.add(date, -1), acc + 1)
    else
      acc
    end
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

  @doc """
  按评级（1 遗忘 ~ 4 轻松）推进记忆调度并保存，同时刷新关联知识点掌握度。

  返回 `{:ok, memory, gaps}`；连续「遗忘」触发断层回溯时，
  `gaps` 为非空列表（`%{node, cards}`），先修卡片已自动加入学习并立即到期。
  """
  def record_review(%ItemMemory{} = memory, rating, now \\ DateTime.utc_now())
      when rating in 1..4 do
    attrs = Scheduler.next(memory, rating, now)

    case memory |> ItemMemory.changeset(attrs) |> Repo.update() do
      {:ok, updated} ->
        refresh_item_masteries(updated)

        gaps =
          if rating == 1 do
            case Repo.get(Item, updated.learning_item_id) do
              %Item{} = item -> gap_rescue(%User{id: updated.user_id}, item)
              _ -> []
            end
          else
            []
          end

        {:ok, updated, gaps}

      error ->
        error
    end
  end

  defp refresh_item_masteries(%ItemMemory{} = memory) do
    with %Item{} = item <- Repo.get(Item, memory.learning_item_id),
         %User{} = user <- Repo.get(User, memory.user_id) do
      EduBase.Knowledge.refresh_masteries_for_item(user, item.type, item.ref_key)
    end

    :ok
  end

  ## 断层救砖

  @doc """
  对连续失败的学习项做先修回溯（`EduBase.Knowledge.detect_gaps/2`），
  并把先修知识点挂载的学习项自动加入学习、立即到期。
  返回 `[%{%Node{} => node, cards: [%{item, memory, gap: true}]}]`。
  """
  def gap_rescue(%User{} = user, %Item{} = item) do
    user
    |> EduBase.Knowledge.detect_gaps(item)
    |> Enum.map(fn %{node: node, links: links} = gap ->
      cards =
        links
        |> Enum.filter(&(&1.role == "primary"))
        |> Enum.take(2)
        |> Enum.map(fn link ->
          {:ok, card_item, memory} = learn_item_now(user, link.item_type, link.item_ref_key)
          %{item: card_item, memory: memory, gap: true}
        end)

      %{node: node, score: gap.score, cards: cards}
    end)
  end

  @doc """
  把某个学习项立即加入学习并排入今日复习（断层救砖用）。
  已加入的项只把到期时间拨到现在；未注册的项尽力补全展示摘要。
  返回 `{:ok, item, memory}`。
  """
  def learn_item_now(%User{} = user, type, ref_key) do
    item =
      case EduBase.Study.get_item(type, ref_key) do
        nil ->
          {:ok, item} = EduBase.Study.upsert_item(type, ref_key, resolve_payload(type, ref_key))
          item

        existing ->
          existing
      end

    now = DateTime.utc_now()

    memory =
      case get_memory(user, item) do
        nil ->
          %ItemMemory{}
          |> ItemMemory.changeset(%{
            user_id: user.id,
            learning_item_id: item.id,
            next_review_at: now
          })
          |> Repo.insert!()

        existing ->
          existing
          |> ItemMemory.changeset(%{next_review_at: now})
          |> Repo.update!()
      end

    {:ok, item, memory}
  end

  # 救砖卡片的展示摘要，尽力从各数据源补全（失败则降级为 ref_key）
  defp resolve_payload("nce_lesson", ref_key) do
    with {id, ""} <- Integer.parse(ref_key),
         %EduBase.Courses.Lesson{} = lesson <- Repo.get(EduBase.Courses.Lesson, id),
         %EduBase.Courses.Book{} = book <- Repo.get(EduBase.Courses.Book, lesson.book_id) do
      %{"title" => lesson.title, "book" => book.title, "book_id" => book.id}
    else
      _ -> nil
    end
  end

  defp resolve_payload("englishpod_episode", ref_key) do
    with {id, ""} <- Integer.parse(ref_key),
         %EduBase.Courses.Lesson{} = lesson <- Repo.get(EduBase.Courses.Lesson, id),
         %EduBase.Courses.Book{} = book <- Repo.get(EduBase.Courses.Book, lesson.book_id) do
      %{"title" => lesson.title, "book" => book.title}
    else
      _ -> nil
    end
  end

  defp resolve_payload("poem", digest) do
    case Repo.get_by(EduBase.Poetry.Poem, digest: digest) do
      nil ->
        nil

      poem ->
        %{
          "title" => poem.title,
          "author" => poem.author,
          "collection" => poem.collection,
          "content" => poem.content
        }
    end
  end

  defp resolve_payload("chinese_char", ref_key) do
    case EduBase.Dictionary.Chinese.lookup_character(ref_key) do
      nil -> nil
      char -> %{"char" => char.char, "pinyin" => char.pinyin, "definition" => char.definition}
    end
  end

  defp resolve_payload("chinese_word", ref_key) do
    case EduBase.Dictionary.Chinese.lookup_word(ref_key) do
      nil -> nil
      word -> %{"word" => word.word, "pinyin" => word.pinyin, "definition" => word.definition}
    end
  end

  defp resolve_payload("english_word", ref_key) do
    case EduBase.Dictionary.English.lookup_word(ref_key) do
      nil ->
        nil

      word ->
        %{"word" => word.word, "phonetic" => word.phonetic, "translation" => word.translation}
    end
  end

  defp resolve_payload("math_technique", code) do
    case Repo.get_by(EduBase.Math.Technique, code: code) do
      nil ->
        nil

      technique ->
        %{
          "name" => technique.name,
          "stage" => technique.stage,
          "grade" => technique.grade
        }
    end
  end

  defp resolve_payload("article", ref_key) do
    with {id, ""} <- Integer.parse(ref_key),
         %EduBase.Articles.Article{} = article <- Repo.get(EduBase.Articles.Article, id) do
      %{
        "title" => article.title,
        "subject" => article.subject,
        "summary" => article.summary
      }
    else
      _ -> nil
    end
  end

  defp resolve_payload("ielts_word", ref_key) do
    case EduBase.Ielts.get_word(ref_key) do
      nil -> nil
      word -> EduBase.Ielts.payload(word)
    end
  end

  defp resolve_payload("custom_card", ref_key) do
    with {id, ""} <- Integer.parse(ref_key),
         %EduBase.Decks.Card{} = card <- Repo.get(EduBase.Decks.Card, id) do
      EduBase.Decks.payload(card)
    else
      _ -> nil
    end
  end

  defp resolve_payload(_type, _ref_key), do: nil
end
