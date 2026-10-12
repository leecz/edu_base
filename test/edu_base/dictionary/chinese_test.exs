defmodule EduBase.Dictionary.ChineseTest do
  use EduBase.DataCase, async: true

  alias EduBase.Dictionary.Chinese
  alias EduBase.Dictionary.Chinese.Pinyin

  import EduBase.DictionaryFixtures

  doctest EduBase.Dictionary.Chinese.Pinyin

  describe "Pinyin.to_plain/1" do
    test "strips tone marks" do
      assert Pinyin.to_plain("nǐ hǎo") == "nihao"
    end

    test "strips tone numbers" do
      assert Pinyin.to_plain("ni3 hao3") == "nihao"
    end

    test "normalizes ü to v" do
      assert Pinyin.to_plain("nǚ") == "nv"
    end

    test "keeps multi-syllable lists intact" do
      assert Pinyin.to_plain("de") == "de"
    end

    test "normalizes script g (U+0261) used by chinese-dictionary data" do
      assert Pinyin.to_plain("yǒnɡ") == "yong"
    end
  end

  describe "search/1 with CJK input" do
    test "finds a single character exactly" do
      character_fixture(%{char: "永"})
      character_fixture(%{char: "泳"})

      results = Chinese.search("永")

      assert [%{char: "永"}] = results.characters
      assert results.words == []
    end

    test "finds characters contained in a multi-character query, in input order" do
      # 故意以与输入相反的顺序插入，排除按 id 排序的巧合
      character_fixture(%{char: "校"})
      character_fixture(%{char: "习"})
      character_fixture(%{char: "学"})

      results = Chinese.search("学习")

      assert Enum.map(results.characters, & &1.char) == ["学", "习"]
    end

    test "finds words by exact match, prefix and similarity" do
      word_fixture(%{word: "学习"})
      word_fixture(%{word: "学习机"})
      word_fixture(%{word: "学习方法"})

      results = Chinese.search("学习")

      words = Enum.map(results.words, & &1.word)
      assert "学习" in words
      assert "学习机" in words
      assert "学习方法" in words
      assert hd(words) == "学习"
    end

    test "returns empty collections for blank input" do
      assert Chinese.search("  ") == %{characters: [], words: []}
    end
  end

  describe "search/1 with pinyin input" do
    test "finds characters by plain pinyin" do
      character_fixture(%{char: "永", pinyin: "yǒng", pinyin_plain: "yong"})

      results = Chinese.search("yong")

      assert Enum.any?(results.characters, &(&1.char == "永"))
    end

    test "finds characters by toned pinyin" do
      character_fixture(%{char: "永", pinyin: "yǒng", pinyin_plain: "yong"})

      results = Chinese.search("yǒng")

      assert Enum.any?(results.characters, &(&1.char == "永"))
    end

    test "finds words by pinyin without tones" do
      word_fixture(%{word: "学习", pinyin: "xué xí", pinyin_plain: "xuexi"})

      results = Chinese.search("xuexi")

      assert Enum.any?(results.words, &(&1.word == "学习"))
    end
  end

  describe "suggest/1" do
    test "returns similar words" do
      word_fixture(%{word: "学习"})

      assert "学习" in Chinese.suggest("学")
    end

    test "returns empty list for blank input" do
      assert Chinese.suggest("") == []
    end
  end

  describe "lookup" do
    test "lookup_character/1" do
      character_fixture(%{char: "永"})

      assert %{char: "永", radical: "水"} = Chinese.lookup_character("永")
      assert is_nil(Chinese.lookup_character("不存在字"))
    end

    test "lookup_word/1" do
      word_fixture(%{word: "学习"})

      assert %{word: "学习"} = Chinese.lookup_word("学习")
      assert is_nil(Chinese.lookup_word("不存在词"))
    end

    test "word_characters/1 returns composing characters in order" do
      word = word_fixture(%{word: "学习"})
      xue = character_fixture(%{char: "学"})
      xi = character_fixture(%{char: "习"})
      word_character_fixture(word, xi, 1)
      word_character_fixture(word, xue, 0)

      assert [%{char: "学"}, %{char: "习"}] = Chinese.word_characters(word)
    end
  end

  describe "stroke_data_path/1" do
    test "returns nil when no stroke file exists" do
      assert Chinese.stroke_data_path("A") == nil
    end

    test "returns the asset path when the stroke file exists" do
      # 用私用区字符避免覆盖真实导入的笔顺文件（priv 在 _build 中是软链）
      dir = Path.join([:code.priv_dir(:edu_base), "static", "assets", "strokes"])
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "E000.json"), ~s|{"strokes":[],"medians":[]}|)

      on_exit(fn -> File.rm(Path.join(dir, "E000.json")) end)

      assert Chinese.stroke_data_path("") == "/assets/strokes/E000.json"
    end
  end
end
