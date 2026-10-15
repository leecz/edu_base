defmodule EduBase.DictionaryFixtures do
  @moduledoc """
  Test helpers for dictionary entries.
  """

  alias EduBase.Dictionary.Chinese.{Character, Word, WordCharacter}
  alias EduBase.Dictionary.English.Word, as: EnglishWord
  alias EduBase.Repo

  # 并发测试会插入相同的字/词（如「学习」），唯一索引上的并发 INSERT 可能死锁，
  # 因此 fixture 一律 upsert（冲突即忽略）后回读。

  def english_word_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    word_text =
      Map.get_lazy(attrs, :word, fn ->
        "word#{System.unique_integer([:positive])}"
      end)

    %EnglishWord{}
    |> EnglishWord.changeset(%{
      word: word_text,
      phonetic: Map.get(attrs, :phonetic, "wɜːd"),
      definition: Map.get(attrs, :definition),
      translation: Map.get(attrs, :translation, "n. 示例释义"),
      pos: Map.get(attrs, :pos),
      collins: Map.get(attrs, :collins),
      oxford: Map.get(attrs, :oxford, false),
      tag: Map.get(attrs, :tag),
      bnc: Map.get(attrs, :bnc),
      frq: Map.get(attrs, :frq),
      exchange: Map.get(attrs, :exchange)
    })
    |> Repo.insert!(on_conflict: :nothing, conflict_target: :word)

    Repo.get_by!(EnglishWord, word: word_text)
  end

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
    |> Repo.insert!(on_conflict: :nothing, conflict_target: :char)

    Repo.get_by!(Character, char: char)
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
    |> Repo.insert!(on_conflict: :nothing, conflict_target: :word)

    Repo.get_by!(Word, word: word_text)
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
