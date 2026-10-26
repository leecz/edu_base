defmodule EduBase.Articles.Article do
  @moduledoc """
  文章：Markdown 正文的分学科阅读材料，可选提供默写练习。
  """
  use Ecto.Schema
  import Ecto.Changeset

  @subjects ~w(english chinese math)

  schema "articles" do
    field :title, :string
    field :summary, :string
    field :content, :string
    field :subject, :string
    field :dictation_enabled, :boolean, default: false
    field :published, :boolean, default: true
    field :position, :integer, default: 0

    timestamps(type: :utc_datetime)
  end

  def subjects, do: @subjects

  def changeset(article, attrs) do
    article
    |> cast(attrs, [
      :title,
      :summary,
      :content,
      :subject,
      :dictation_enabled,
      :published,
      :position
    ])
    |> validate_required([:title, :content, :subject])
    |> validate_inclusion(:subject, @subjects)
  end
end
