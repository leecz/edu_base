defmodule EduBase.Dictionary.Chinese.Character do
  use Ecto.Schema
  import Ecto.Changeset

  schema "chinese_characters" do
    field :char, :string
    field :pinyin, :string
    field :pinyin_plain, :string
    field :radical, :string
    field :stroke_count, :integer
    field :structure, :string
    field :definition, :string

    has_many :word_characters, EduBase.Dictionary.Chinese.WordCharacter

    timestamps(type: :utc_datetime)
  end

  def changeset(character, attrs) do
    character
    |> cast(attrs, [
      :char,
      :pinyin,
      :pinyin_plain,
      :radical,
      :stroke_count,
      :structure,
      :definition
    ])
    |> validate_required([:char])
    |> validate_length(:char, max: 4)
    |> unique_constraint(:char)
  end
end
