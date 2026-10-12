defmodule EduBase.Dictionary.Chinese.WordCharacter do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  schema "chinese_word_chars" do
    belongs_to :word, EduBase.Dictionary.Chinese.Word
    belongs_to :character, EduBase.Dictionary.Chinese.Character
    field :position, :integer
  end

  def changeset(word_character, attrs) do
    word_character
    |> cast(attrs, [:word_id, :character_id, :position])
    |> validate_required([:word_id, :character_id, :position])
    |> unique_constraint([:word_id, :character_id, :position])
  end
end
