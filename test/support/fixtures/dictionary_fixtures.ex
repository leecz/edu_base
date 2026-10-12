defmodule EduBase.DictionaryFixtures do
  @moduledoc """
  Test helpers for dictionary entries.
  """

  alias EduBase.Dictionary.Chinese.{Character, Word, WordCharacter}
  alias EduBase.Repo

  def character_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    char =
      Map.get_lazy(attrs, :char, fn ->
        <<Enum.random(0x4E00..0x9FFF)::utf8>>
      end)

    %Character{}
    |> Character.changeset(%{
      char: char,
      pinyin: Map.get(attrs, :pinyin, "yǒng"),
      pinyin_plain: Map.get(attrs, :pinyin_plain, "yong"),
      radical: Map.get(attrs, :radical, "水"),
      stroke_count: Map.get(attrs, :stroke_count, 5),
      structure: Map.get(attrs, :structure, "独体"),
      definition: Map.get(attrs, :definition, "示例释义")
    })
    |> Repo.insert!()
  end

  def word_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    word_text =
      Map.get_lazy(attrs, :word, fn ->
        "词语#{System.unique_integer([:positive])}"
      end)

    %Word{}
    |> Word.changeset(%{
      word: word_text,
      pinyin: Map.get(attrs, :pinyin, "cí yǔ"),
      pinyin_plain: Map.get(attrs, :pinyin_plain, "ciyu"),
      type: Map.get(attrs, :type, "word"),
      definition: Map.get(attrs, :definition, "示例释义"),
      example: Map.get(attrs, :example),
      source: Map.get(attrs, :source)
    })
    |> Repo.insert!()
  end

  def word_character_fixture(word, character, position) do
    %WordCharacter{}
    |> WordCharacter.changeset(%{
      word_id: word.id,
      character_id: character.id,
      position: position
    })
    |> Repo.insert!()
  end
end
