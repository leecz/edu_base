defmodule EduBase.Dictionary.EnglishTest do
  use EduBase.DataCase, async: true

  import EduBase.DictionaryFixtures

  alias EduBase.Dictionary.English

  describe "search/1" do
    test "finds words case-insensitively with exact match first" do
      apple = english_word_fixture(%{word: "apple", frq: 500})
      english_word_fixture(%{word: "applecart", frq: 99999})
      english_word_fixture(%{word: "banana"})

      results = English.search("Apple")

      assert Enum.map(results, & &1.id) |> hd() == apple.id
      assert Enum.map(results, & &1.word) == ["apple", "applecart"]
    end

    test "prefix matches rank by frequency" do
      english_word_fixture(%{word: "givable", frq: 80000})
      english_word_fixture(%{word: "give", frq: 300})
      english_word_fixture(%{word: "given", frq: 900})

      results = English.search("giv")

      assert Enum.map(results, & &1.word) == ["give", "given", "givable"]
    end

    test "words without frequency rank last" do
      english_word_fixture(%{word: "zztop"})
      english_word_fixture(%{word: "zzt", frq: 100})

      results = English.search("zzt")

      assert Enum.map(results, & &1.word) == ["zzt", "zztop"]
    end

    test "finds misspelled words via trigram similarity" do
      english_word_fixture(%{word: "receive"})

      assert Enum.map(English.search("recieve"), & &1.word) == ["receive"]
    end

    test "returns empty for blank query" do
      assert English.search("  ") == []
    end

    test "chinese query matches the translation field" do
      english_word_fixture(%{word: "apple", translation: "n. 苹果；苹果公司", frq: 500})
      english_word_fixture(%{word: "applecart", translation: "n. 苹果车", frq: 9000})
      english_word_fixture(%{word: "banana", translation: "n. 香蕉"})

      results = English.search("苹果")

      assert Enum.map(results, & &1.word) == ["apple", "applecart"]
    end
  end

  describe "lookup_word/1" do
    test "is case-insensitive" do
      english_word_fixture(%{word: "apple"})

      assert English.lookup_word("APPLE").word == "apple"
    end

    test "returns nil when missing" do
      assert English.lookup_word("nonexistent") == nil
    end
  end

  describe "exchanges/1" do
    test "parses inflections with Chinese labels" do
      word = english_word_fixture(%{exchange: "d:perceived/p:perceived/3:perceives/i:perceiving"})

      assert English.exchanges(word) == [
               {"过去分词", "perceived"},
               {"过去式", "perceived"},
               {"第三人称单数", "perceives"},
               {"现在分词", "perceiving"}
             ]
    end

    test "returns empty list when no exchange data" do
      assert English.exchanges(english_word_fixture(%{exchange: nil})) == []
      assert English.exchanges(english_word_fixture(%{exchange: ""})) == []
    end
  end

  describe "tags/1" do
    test "maps tag codes to Chinese labels" do
      word = english_word_fixture(%{tag: "cet4 cet6 ky"})

      assert English.tags(word) == ["四级", "六级", "考研"]
    end

    test "keeps unknown codes as-is" do
      assert English.tags(english_word_fixture(%{tag: "zzz"})) == ["zzz"]
    end

    test "returns empty list when no tags" do
      assert English.tags(english_word_fixture(%{tag: nil})) == []
    end
  end
end
