defmodule EduBase.Knowledge.Seeder do
  @moduledoc """
  知识点图谱种子数据（docs/07 阶段 C）：

  - 英语：新概念英语语法点（时态 / 句型 / 语态），按课次挂载到课文学习项
    （nce_lesson），并建立先修边（如 一般过去时 → 现在完成时）
  - 语文：常见诗词意象，按诗题+作者挂载到诗词学习项（poem）

  幂等（全部按唯一键 upsert），供 `mix edu_base.knowledge.seed` 与
  管理端「重新播种」按钮共用。返回统计信息与缺失锚点警告。
  """

  import Ecto.Query

  alias EduBase.Repo
  alias EduBase.Knowledge
  alias EduBase.Courses.Book
  alias EduBase.Courses.Lesson
  alias EduBase.Poetry.Poem

  # {code, name, summary, 挂载课次（该课次编号出现在课文标题前缀即挂载）}
  @nce_grammar [
    {"NCE1-L001", "一般疑问句", "be 动词提前构成的一般疑问句（Is this your…?）及肯/否定回答。", [1, 2]},
    {"NCE1-L007", "特殊疑问句", "疑问词（What/How/Who）引导的特殊疑问句语序。", [7, 8, 9, 10]},
    {"NCE1-L011", "物主代词", "Whose 引导的所属疑问与形容词性/名词性物主代词。", [11, 12, 13, 14]},
    {"NCE1-L015", "名词复数", "可数名词的规则复数变化（-s/-es）与基本用法。", [15, 16, 17, 18]},
    {"NCE1-L025", "There be 句型", "存在句 There is/are 及其单复数与方位表达。", [25, 26, 27, 28]},
    {"NCE1-L029", "祈使句", "祈使句的肯定与否定形式（Come in. / Don't…）。", [29, 30]},
    {"NCE1-L031", "现在进行时", "be + V-ing 表示正在发生的动作，常与 now/look/listen 连用。",
     [31, 32, 33, 34, 35, 36]},
    {"NCE1-L037", "be going to 将来时", "be going to 表示计划、打算或有迹象将要发生的事。", [37, 38, 39, 40]},
    {"NCE1-L043", "情态动词 can", "can/can't 表示能力与许可，后接动词原形。", [43, 44, 45, 46]},
    {"NCE1-L047", "一般现在时", "表示习惯、事实与一般状态；第三人称单数 -s 变化。",
     [47, 48, 49, 50, 51, 52, 53, 54, 55, 56]},
    {"NCE1-L067", "一般过去时", "be 动词过去式与规则动词 -ed，表示过去发生的动作。",
     [67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78]},
    {"NCE1-L083", "现在完成时", "have/has + 过去分词，强调动作对现在的影响（I've already…）。",
     [83, 84, 85, 86, 87, 88, 89, 90]},
    {"NCE2-L007", "过去进行时", "was/were + V-ing，表示过去某时刻正在进行的动作。", [7, 8]},
    {"NCE2-L010", "被动语态", "be + 过去分词；主动与被动的转换及 by 短语。", [10, 21, 34]},
    {"NCE2-L037", "一般将来时", "will + 动词原形表示将来的预测与临时决定。", [37, 38]},
    {"NCE2-L040", "第一条件句", "if 引导的真实条件句：主将从现（If it rains, we will…）。", [40]},
    {"NCE2-L064", "虚拟语气", "if 引导的非真实条件句：与现在/将来事实相反（If I were…）。", [64]}
  ]

  # 先修边：{source_code, target_code}（source 是 target 的先修）
  @nce_edges [
    {"NCE1-L001", "NCE1-L007"},
    {"NCE1-L015", "NCE1-L025"},
    {"NCE1-L047", "NCE1-L031"},
    {"NCE1-L031", "NCE1-L037"},
    {"NCE1-L047", "NCE1-L067"},
    {"NCE1-L067", "NCE2-L007"},
    {"NCE1-L067", "NCE1-L083"},
    {"NCE1-L067", "NCE2-L010"},
    {"NCE1-L037", "NCE2-L037"},
    {"NCE2-L040", "NCE2-L064"},
    {"NCE1-L043", "NCE2-L064"}
  ]

  # {code, name, summary, [{诗题, 作者}]}
  @poem_imagery [
    {"POEM-MOON", "月亮意象", "望月思乡：月亮寄托思念与团圆之情。", [{"静夜思", "李白"}, {"水调歌头", "苏轼"}]},
    {"POEM-WILLOW", "柳树意象", "折柳送别：柳谐音「留」，常写离别与惜别。", [{"咏柳", "曾巩"}, {"折杨柳", "李白"}]},
    {"POEM-PLUM", "梅花意象", "凌寒独开：梅花象征孤傲坚贞的品格。", [{"梅花", "王安石"}, {"卜算子·咏梅", "陆游"}]},
    {"POEM-AUTUMN", "秋天意象", "悲秋传统：秋风落叶寄托漂泊与迟暮之感。", [{"登高", "杜甫"}, {"枫桥夜泊", "张继"}]},
    {"POEM-LANDSCAPE", "山水田园", "寄情山水：田园风物表达归隐与闲适之趣。", [{"山居秋暝", "王维"}, {"饮酒·其五", "陶渊明"}]}
  ]

  @doc """
  执行播种。返回

      %{nodes: n, links: n, edges: n, warnings: [String.t()]}
  """
  def seed do
    {nodes, nce_links, edges, warnings} = seed_nce_grammar()
    {poem_nodes, poem_links, poem_warnings} = seed_poem_imagery()

    %{
      nodes: nodes + poem_nodes,
      links: nce_links + poem_links,
      edges: edges,
      warnings: warnings ++ poem_warnings
    }
  end

  ## 英语：NCE 语法点

  defp seed_nce_grammar do
    nodes =
      Map.new(@nce_grammar, fn {code, name, summary, _lessons} ->
        {:ok, node} =
          Knowledge.upsert_node(%{
            subject: "english",
            stage: "nce",
            code: code,
            name: name,
            summary: summary,
            bloom_level: "apply"
          })

        {code, node}
      end)

    {link_count, warnings} =
      @nce_grammar
      |> Enum.map(fn {code, _name, _summary, lesson_numbers} ->
        link_nce_lessons(nodes[code], lesson_numbers)
      end)
      |> Enum.reduce({0, []}, fn {count, warnings}, {tc, tw} -> {tc + count, tw ++ warnings} end)

    edge_count =
      Enum.count(@nce_edges, fn {source, target} ->
        {:ok, _edge} = Knowledge.upsert_edge(nodes[source], nodes[target], "prerequisite_of")
        true
      end)

    {map_size(nodes), link_count, edge_count, warnings}
  end

  defp link_nce_lessons(node, lesson_numbers) do
    [book_key | _] = String.split(node.code, "-")

    case Repo.get_by(Book, key: book_key) do
      nil ->
        {0, ["未找到分册 #{book_key}，跳过 #{node.name}"]}

      book ->
        lessons =
          Repo.all(from l in Lesson, where: l.book_id == ^book.id, select: [:id, :title])

        lessons
        |> Enum.filter(fn lesson ->
          lesson_numbers(lesson) |> Enum.any?(&(&1 in lesson_numbers))
        end)
        |> then(fn matched ->
          Enum.each(matched, fn lesson ->
            {:ok, _} = Knowledge.upsert_link(node, "nce_lesson", to_string(lesson.id))
          end)

          {length(matched), []}
        end)
    end
  end

  # "031&032.What's she doing?" -> [31, 32]
  defp lesson_numbers(%Lesson{title: title}) do
    case String.split(title, ".", parts: 2) do
      [prefix, _] ->
        prefix
        |> String.split("&")
        |> Enum.flat_map(fn part ->
          case Integer.parse(part) do
            {n, ""} -> [n]
            _ -> []
          end
        end)

      _ ->
        []
    end
  end

  ## 语文：诗词意象

  defp seed_poem_imagery do
    {link_count, warnings} =
      @poem_imagery
      |> Enum.map(fn {code, name, summary, anchors} ->
        {:ok, node} =
          Knowledge.upsert_node(%{
            subject: "chinese",
            stage: "poetry",
            code: code,
            name: name,
            summary: summary,
            bloom_level: "understand"
          })

        anchors
        |> Enum.map(fn {title, author} -> link_poems(node, title, author) end)
        |> Enum.reduce({0, []}, fn {count, warnings}, {tc, tw} -> {tc + count, tw ++ warnings} end)
      end)
      |> Enum.reduce({0, []}, fn {count, warnings}, {tc, tw} -> {tc + count, tw ++ warnings} end)

    {length(@poem_imagery), link_count, warnings}
  end

  defp link_poems(node, title, author) do
    poems = Repo.all(from p in Poem, where: p.title == ^title and p.author == ^author)

    warning =
      if poems == [], do: ["未找到「#{title}」（#{author}），请确认诗词已导入"], else: []

    Enum.each(poems, fn poem ->
      {:ok, _} = Knowledge.upsert_link(node, "poem", poem.digest)
    end)

    {length(poems), warning}
  end
end
