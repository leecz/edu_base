defmodule Mix.Tasks.EduBase.ImportTest do
  use EduBase.DataCase, async: false

  alias EduBase.Repo
  alias EduBase.Dictionary.ImportRun
  alias EduBase.Dictionary.Chinese
  alias EduBase.Dictionary.Chinese.{Character, Word}

  @fixtures_dir Path.expand("../../fixtures/data", __DIR__)

  setup do
    System.put_env("DATA_DIR", @fixtures_dir)
    Mix.Task.reenable("edu_base.import")

    on_exit(fn -> System.delete_env("DATA_DIR") end)
  end

  test "imports chinese characters merging base and detail files" do
    Mix.Tasks.EduBase.Import.run(["chinese_chars"])

    assert Repo.aggregate(Character, :count) == 7

    char = Chinese.lookup_character("的")
    assert char.pinyin == "de;dí;dì"
    assert char.pinyin_plain == "de;di;di"
    assert char.radical == "白"
    assert char.stroke_count == 8
    assert char.structure == "左右"
    assert char.definition =~ "【de】"
    assert char.definition =~ "助词，用在定语后。"
    assert char.definition =~ "【dí】"

    single = Chinese.lookup_character("永")
    assert single.structure == "独体"
    assert single.definition == "长久；久远。"

    run = Repo.one!(ImportRun)
    assert run.dataset == "chinese_chars"
    assert run.status == "success"
    assert run.records_count == 7
    assert byte_size(run.source_hash) == 129
  end

  test "imports chinese words and links composing characters" do
    Mix.Tasks.EduBase.Import.run(["chinese_chars"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["chinese_words"])

    word = Chinese.lookup_word("学习")
    assert word.pinyin == "xué xí"
    # 无声调拼音 + 首字母缩写
    assert word.pinyin_plain == "xuexi;xx"
    assert word.definition =~ "获得知识"

    chars = Chinese.word_characters(word)
    assert Enum.map(chars, & &1.char) == ["学", "习"]
  end

  test "imports idioms with quote as example and source" do
    Mix.Tasks.EduBase.Import.run(["chinese_idioms"])

    idiom = Chinese.lookup_word("一心一意")
    assert idiom.type == "idiom"
    assert idiom.pinyin_plain == "yixinyiyi;yxxyy"
    assert Word.examples(idiom) == ["他一心一意地钻研学问。 —— 示例"]
    assert idiom.source =~ "《宦海》"
  end

  test "importing is idempotent (upsert by unique key)" do
    Mix.Tasks.EduBase.Import.run(["chinese_words"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["chinese_words"])

    assert Repo.aggregate(Word, :count) == 3
  end

  test "imports stroke data files to static assets" do
    Mix.Tasks.EduBase.Import.run(["strokes"])

    # fixture 使用私用区字符（U+E000），不会覆盖真实导入的笔顺文件
    target = Path.join([:code.priv_dir(:edu_base), "static", "assets", "strokes", "E000.json"])
    on_exit(fn -> File.rm(target) end)

    assert File.exists?(target)
    assert {:ok, %{"strokes" => [_ | _]}} = target |> File.read!() |> Jason.decode()
  end

  test "fails with a clear error when the raw file is missing" do
    System.put_env("DATA_DIR", "/nonexistent")

    assert_raise Mix.Error, ~r/原始数据文件不存在/, fn ->
      Mix.Tasks.EduBase.Import.run(["chinese_chars"])
    end

    run = Repo.one!(ImportRun)
    assert run.status == "failed"
  end

  test "verify reports counts and samples" do
    Mix.Tasks.EduBase.Import.run(["chinese_chars"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["chinese_words"])
    Mix.Task.reenable("edu_base.import")

    Mix.Tasks.EduBase.Import.run(["verify"])
  end
end
