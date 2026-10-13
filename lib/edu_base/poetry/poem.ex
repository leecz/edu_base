defmodule EduBase.Poetry.Poem do
  use Ecto.Schema
  import Ecto.Changeset

  schema "poems" do
    field :title, :string
    field :author, :string
    field :collection, :string
    field :content, :string
    field :digest, :string
    field :searchable, :string
    field :pinyin, :string
    field :translation, :string
    field :appreciation, :string
    field :notes, :string

    timestamps(type: :utc_datetime)
  end

  def changeset(poem, attrs) do
    poem
    |> cast(attrs, [
      :title,
      :author,
      :collection,
      :content,
      :digest,
      :searchable,
      :pinyin,
      :translation,
      :appreciation,
      :notes
    ])
    |> validate_required([:title, :collection, :content, :digest])
    |> unique_constraint(:digest)
  end
end
