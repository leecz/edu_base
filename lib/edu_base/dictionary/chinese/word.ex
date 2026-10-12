defmodule EduBase.Dictionary.Chinese.Word do
  use Ecto.Schema
  import Ecto.Changeset

  @types ~w(word idiom)

  schema "chinese_words" do
    field :word, :string
    field :pinyin, :string
    field :pinyin_plain, :string
    field :type, :string, default: "word"
    field :definition, :string
    field :example, :string
    field :source, :string

    has_many :word_characters, EduBase.Dictionary.Chinese.WordCharacter

    timestamps(type: :utc_datetime)
  end

  def types, do: @types

  def idiom?(%__MODULE__{type: "idiom"}), do: true
  def idiom?(_), do: false

  @doc """
  Returns the example sentences parsed from the stored JSON array.
  """
  def examples(%__MODULE__{example: nil}), do: []

  def examples(%__MODULE__{example: json}) do
    case Jason.decode(json) do
      {:ok, list} when is_list(list) -> list
      _ -> []
    end
  end

  def changeset(word, attrs) do
    word
    |> cast(attrs, [:word, :pinyin, :pinyin_plain, :type, :definition, :example, :source])
    |> validate_required([:word])
    |> validate_inclusion(:type, @types)
    |> unique_constraint(:word)
  end
end
