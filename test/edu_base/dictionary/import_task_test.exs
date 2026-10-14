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

  test "imports poems from chinese-poetry-md markdown files" do
    Mix.Tasks.EduBase.Import.run(["poems"])

    alias EduBase.Poetry.Poem
    assert Repo.aggregate(Poem, :count) == 2

    tang = Repo.get_by!(Poem, title: "静夜思")
    assert tang.author == "李白"
    assert tang.collection == "唐"
    assert tang.content == "床前明月光，疑是地上霜。\n举头望明月，低头思故乡。"
    assert tang.searchable =~ "静夜思"
    assert tang.pinyin == "chuang2 qian2 ming2 yue4 guang1"
    # 译文/赏析/注释入库，AI 免责声明行被过滤
    assert tang.translation == "明亮的月光洒在床前，好像地上泛起了一层霜。"
    assert tang.appreciation == "短短四句诗，写得清新朴素。"
    assert tang.notes == "疑：好像。"

    song = Repo.get_by!(Poem, collection: "宋")
    assert song.title == "水调歌头·明月几时有"
    assert song.author == "苏轼"

    run = Repo.one!(ImportRun)
    assert run.dataset == "poems"
    assert run.status == "success"
    assert run.records_count == 2
  end

  test "poems import is idempotent (upsert by digest)" do
    Mix.Tasks.EduBase.Import.run(["poems"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["poems"])

    assert Repo.aggregate(EduBase.Poetry.Poem, :count) == 2
  end

  test "imports english words from ecdict csv" do
    Mix.Tasks.EduBase.Import.run(["english_words"])

    alias EduBase.Dictionary.English.Word, as: EnglishWord
    assert Repo.aggregate(EnglishWord, :count) == 7

    hood = Repo.get_by!(EnglishWord, word: "'hood")
    assert hood.phonetic == "hʊd"
    # 字面 "\n" 还原为真实换行
    assert hood.translation =~ "n. 罩；风帽"
    assert hood.translation =~ "\nv. 覆盖"
    assert hood.bnc == nil
    assert hood.frq == nil
    assert hood.oxford == false

    gate = Repo.get_by!(EnglishWord, word: "-gate")
    assert gate.translation =~ "n. 大门"
    assert gate.definition == nil

    run = Repo.one!(ImportRun)
    assert run.dataset == "english_words"
    assert run.status == "success"
    assert run.records_count == 7
  end

  test "verify reports counts and samples" do
    Mix.Tasks.EduBase.Import.run(["chinese_chars"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["chinese_words"])
    Mix.Task.reenable("edu_base.import")
    Mix.Tasks.EduBase.Import.run(["english_words"])
    Mix.Task.reenable("edu_base.import")

    Mix.Tasks.EduBase.Import.run(["verify"])
  end
end
