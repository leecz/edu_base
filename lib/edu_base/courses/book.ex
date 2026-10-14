defmodule EduBase.Courses.Book do
  @moduledoc """
  课程分册（如新概念英语第一册）。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "course_books" do
    field :key, :string
    field :title, :string
    field :subtitle, :string
    field :level, :string
    field :cover_url, :string
    field :position, :integer, default: 0

    field :lesson_count, :integer, virtual: true

    has_many :lessons, EduBase.Courses.Lesson

    timestamps(type: :utc_datetime)
  end

  def changeset(book, attrs) do
    book
    |> cast(attrs, [:key, :title, :subtitle, :level, :cover_url, :position])
    |> validate_required([:key, :title])
    |> unique_constraint(:key)
  end
end
