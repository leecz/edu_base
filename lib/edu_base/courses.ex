defmodule EduBase.Courses do
  @moduledoc """
  学习课程（数据源：新概念英语在线点读项目，课文音频与逐句中英对照）。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Courses.{Book, Lesson}

  @englishpod_key "ENGLISHPOD"

  @doc "EnglishPod 365 课程的 Book key（有独立入口，不出现在新概念课程列表）。"
  def englishpod_key, do: @englishpod_key

  @doc """
  全部分册，按 position 排序，附课文数（`lesson_count` 虚拟字段）。

  选项：`:except_key` 排除某个 key（EnglishPod 有独立入口，不出现在新概念列表）。
  """
  def list_books(opts \\ []) do
    base =
      from b in Book,
        left_join: l in assoc(b, :lessons),
        group_by: b.id,
        order_by: [asc: b.position],
        select_merge: %{lesson_count: count(l.id)}

    query =
      case Keyword.get(opts, :except_key) do
        nil -> base
        except_key -> where(base, [b, l], b.key != ^except_key)
      end

    Repo.all(query)
  end

  def get_book!(id), do: Repo.get!(Book, id)

  def get_book_by_key(key), do: Repo.get_by(Book, key: key)

  @doc """
  某分册的全部课文，按 position 排序。

  不加载 `sentences` 正文，只带 `sentence_count` 句数统计。
  """
  def list_lessons(book_id) do
    Repo.all(
      from l in Lesson,
        where: l.book_id == ^book_id,
        order_by: [asc: l.position],
        select: %{l | sentences: []},
        select_merge: %{
          sentence_count: fragment("coalesce(jsonb_array_length(?), 0)", l.sentences)
        }
    )
  end

  def get_lesson!(id), do: Repo.get!(Lesson, id)
end
