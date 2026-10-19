defmodule EduBase.CoursesFixtures do
  @moduledoc """
  Test helpers for course books and lessons.
  """

  alias EduBase.Courses.{Book, Lesson}
  alias EduBase.Repo

  def book_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    %Book{}
    |> Book.changeset(%{
      key: Map.get(attrs, :key, "BOOK#{System.unique_integer([:positive])}"),
      title: Map.get(attrs, :title, "新概念英语 第一册"),
      subtitle: Map.get(attrs, :subtitle, "First Things First · 英语初阶"),
      level: Map.get(attrs, :level, "1st Level"),
      position: Map.get(attrs, :position, 1)
    })
    |> Repo.insert!()
  end

  def lesson_fixture(book, attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    %Lesson{}
    |> Lesson.changeset(%{
      book_id: book.id,
      title: Map.get(attrs, :title, "Lesson #{System.unique_integer([:positive])}"),
      filename: "lesson-#{System.unique_integer([:positive])}",
      audio_url: Map.get(attrs, :audio_url, "https://example.com/audio.mp3"),
      sentences:
        Map.get(attrs, :sentences, [
          %{"time" => 0.5, "english" => "Excuse me!", "chinese" => "打扰一下！"},
          %{"time" => 2.0, "english" => "Yes?", "chinese" => "什么事？"}
        ]),
      position: Map.get(attrs, :position, 1),
      category: Map.get(attrs, :category),
      dialogue: Map.get(attrs, :dialogue, []),
      vocab: Map.get(attrs, :vocab, [])
    })
    |> Repo.insert!()
  end
end
