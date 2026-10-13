defmodule EduBase.PoetryTest do
  use EduBase.DataCase, async: true

  import EduBase.PoetryFixtures

  alias EduBase.Poetry

  describe "search/1" do
    test "finds poems by title" do
      poem_fixture(%{title: "静夜思", author: "李白", content: "床前明月光"})
      poem_fixture(%{title: "登鹳雀楼", author: "王之涣", content: "白日依山尽"})

      results = Poetry.search("静夜思")

      assert Enum.map(results, & &1.title) == ["静夜思"]
    end

    test "finds poems by author" do
      poem_fixture(%{title: "静夜思", author: "李白"})
      poem_fixture(%{title: "登鹳雀楼", author: "王之涣"})

      results = Poetry.search("李白")

      assert Enum.map(results, & &1.title) == ["静夜思"]
    end

    test "finds poems by content" do
      poem_fixture(%{title: "静夜思", content: "举头望明月，低头思故乡。"})
      poem_fixture(%{title: "登鹳雀楼", content: "欲穷千里目，更上一层楼。"})

      results = Poetry.search("明月")

      assert Enum.map(results, & &1.title) == ["静夜思"]
    end

    test "exact title matches rank before partial matches" do
      poem_fixture(%{title: "月夜忆舍弟", content: "戍鼓断人行"})
      poem_fixture(%{title: "月夜", content: "今夜鄜州月"})

      results = Poetry.search("月夜")

      assert hd(results).title == "月夜"
    end

    test "escapes LIKE wildcards in the query" do
      poem_fixture(%{title: "静夜思", content: "床前明月光"})

      assert Poetry.search("100%") == []
    end

    test "simplified query matches traditional corpus via searchable column" do
      poem_fixture(%{title: "靜夜思", author: "李白", content: "床前明月光，疑是地上霜。"})

      results = Poetry.search("静夜思")

      assert Enum.map(results, & &1.title) == ["靜夜思"]
    end

    test "returns empty for blank query" do
      assert Poetry.search("  ") == []
    end

    test "supports limit and offset for pagination" do
      for i <- 1..5, do: poem_fixture(%{title: "分页测试诗#{i}"})

      first = Poetry.search("分页测试诗", :all, limit: 2)
      second = Poetry.search("分页测试诗", :all, limit: 2, offset: 2)

      assert length(first) == 2
      assert length(second) == 2
      assert Enum.uniq(Enum.map(first ++ second, & &1.id)) |> length() == 4
      assert Poetry.count("分页测试诗") == 5
      assert Poetry.count("不存在的词") == 0
      assert Poetry.count("") == 0
    end

    test "space-separated keywords must all match, each against any field" do
      poem_fixture(%{title: "静夜思", author: "李白", content: "床前明月光"})
      poem_fixture(%{title: "赠李白", author: "杜甫", content: "秋来相顾尚飘蓬"})
      poem_fixture(%{title: "静夜思", author: "白居易", content: "月明人尽望"})

      results = Poetry.search("李白 静夜思")

      assert Enum.map(results, &{&1.title, &1.author}) == [{"静夜思", "李白"}]
    end

    test "multi-keyword author scope requires every keyword in the author field" do
      poem_fixture(%{title: "静夜思", author: "李白"})

      assert Poetry.search("李白 静夜思", :author) == []
      assert Enum.map(Poetry.search("李 白", :author), & &1.author) == ["李白"]
    end

    test "author scope only matches the author field" do
      poem_fixture(%{title: "静夜思", author: "李白"})
      poem_fixture(%{title: "赠李白", author: "杜甫", content: "李白乘舟将欲行"})

      results = Poetry.search("李白", :author)

      assert Enum.map(results, & &1.title) == ["静夜思"]
    end

    test "default scope still matches the author field" do
      poem_fixture(%{title: "静夜思", author: "李白"})
      poem_fixture(%{title: "赠李白", author: "杜甫", content: "秋来相顾尚飘蓬"})

      results = Poetry.search("李白")

      # 作者精确命中的「静夜思」优先于标题包含的「赠李白」
      assert Enum.map(results, & &1.title) == ["静夜思", "赠李白"]
    end
  end

  describe "aligned_lines/2" do
    test "aligns each character with its tone-marked pinyin" do
      assert Poetry.aligned_lines(
               "床前明月光，疑是地上霜。",
               "chuang2 qian2 ming2 yue4 guang1 ， yi2 shi4 di4 shang4 shuang1 。"
             ) == [
               [
                 {"床", "chuáng"},
                 {"前", "qián"},
                 {"明", "míng"},
                 {"月", "yuè"},
                 {"光", "guāng"},
                 {"，", nil},
                 {"疑", "yí"},
                 {"是", "shì"},
                 {"地", "dì"},
                 {"上", "shàng"},
                 {"霜", "shuāng"},
                 {"。", nil}
               ]
             ]
    end

    test "aligns multiple lines and tolerates missing pinyin" do
      assert Poetry.aligned_lines("春眠\n处处闻啼鸟", "chun1 mian2") == [
               [{"春", "chūn"}, {"眠", "mián"}],
               [{"处", nil}, {"处", nil}, {"闻", nil}, {"啼", nil}, {"鸟", nil}]
             ]
    end
  end
end
