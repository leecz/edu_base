defmodule EduBase.Courses.Lesson do
  @moduledoc """
  课程课文。`sentences` 为逐句对照列表：

      [%{"time" => 2.71, "english" => "Excuse me!", "chinese" => "打扰一下！"}]

  `time` 是该句在音频中的起始秒数，用于单句点读与播放高亮。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "course_lessons" do
    field :title, :string
    field :filename, :string
    field :audio_url, :string
    field :sentences, EduBase.Courses.Sentences, default: []
    field :position, :integer, default: 0

    # 播客课程（EnglishPod）：分类、核心对话与词汇表
    field :category, :string
    field :dialogue, {:array, :map}, default: []
    field :vocab, {:array, :map}, default: []

    field :sentence_count, :integer, virtual: true

    belongs_to :book, EduBase.Courses.Book

    timestamps(type: :utc_datetime)
  end

  @doc """
  拆分课文标题为课次编号与标题：
  `"001&002.Excuse Me"` → `{"001·002", "Excuse Me"}`；
  无法识别编号时返回 `{nil, 原标题}`。
  """
  def number_and_title(%__MODULE__{title: title}) do
    case String.split(title, ".", parts: 2) do
      [number, rest] ->
        if String.match?(number, ~r/^[\d&]+$/) and String.trim(rest) != "" do
          {String.replace(number, "&", "·"), String.trim(rest)}
        else
          {nil, title}
        end

      _ ->
        {nil, title}
    end
  end

  def changeset(lesson, attrs) do
    lesson
    |> cast(attrs, [
      :book_id,
      :title,
      :filename,
      :audio_url,
      :sentences,
      :position,
      :category,
      :dialogue,
      :vocab
    ])
    |> validate_required([:book_id, :title, :filename])
    |> unique_constraint([:book_id, :filename])
  end
end
