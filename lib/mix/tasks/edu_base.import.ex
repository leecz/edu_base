defmodule Mix.Tasks.EduBase.Import do
  @shortdoc "Imports dictionary datasets from data/chinese"

  @moduledoc """
  导入词库数据（docs/05 词典数据方案）。原始数据放在 `DATA_DIR`（默认 `./data`）下，
  当前适配 chinese-dictionary 开源项目的数据格式（每条记录一行 JSON，行尾可有逗号）：

      data/
      └── chinese/
          ├── char_base.json     # 单字基础：{"char","pinyin":[...],"strokes","radicals","structure",...}
          ├── char_detail.json   # 单字详情：{"char","pronunciations":[{"pinyin","explanations":[{"content",...}]}]}
          ├── word.json          # 词语：{"word","pinyin","abbr","explanation"}
          ├── idiom.json         # 成语：{"word","pinyin","abbr","explanation","quote":{"text","book"},"source":{...}}
          └── hanzi-wirter.json  # 笔顺：单个 JSON 对象 {字: {"strokes":[...],"medians":[...]}}（hanzi-writer 格式）

  `pinyin_plain`（无声调、去空格）由导入器自动生成；词语额外把首字母缩写（abbr）
  并入 `pinyin_plain`，支持「一心一意 → yxxyy」式搜索。

  ## 用法

      mix edu_base.import chinese_chars
      mix edu_base.import chinese_words
      mix edu_base.import chinese_idioms
      mix edu_base.import strokes
      mix edu_base.import poems        # 诗词：data/chinese-poetry-md（chinese-poetry-md 项目，每首一个 md）
      mix edu_base.import english_words # 英汉词典：data/ecdict/ecdict.csv（ECDICT 项目 CSV）
      mix edu_base.import nce          # 新概念英语：data/nce/data.json 中的分册（课文音频/字幕在线拉取）
      mix edu_base.import englishpod   # EnglishPod 365：data/EnglishPodPlayer（manifest + srt + md）
      mix edu_base.import math_techniques # 数学技巧库：data/math-mastery-master/techniques.json（含知识图谱建边）
      mix edu_base.import math_renhua3  # 仁华学校奥林匹克数学课本·小学三年级：data/renhua/grade3.json（30 讲）
      mix edu_base.import ielts_words   # 雅思词汇：data/word-atlas（词光词库，CC BY 4.0）
      mix edu_base.import all        # 依次导入以上全部
      mix edu_base.import verify     # 抽样校验导入结果

  导入器可重复执行（按唯一键 upsert），每次导入写入 import_runs 表。
  """

  use Mix.Task

  import Ecto.Query

  alias EduBase.Repo
  alias EduBase.Dictionary.ImportRun
  alias EduBase.Dictionary.Chinese.{Character, Pinyin, Word, WordCharacter}
  alias EduBase.Dictionary.English.Word, as: EnglishWord
  alias EduBase.Poetry.Poem
  alias EduBase.Poetry.Simplified
  alias EduBase.Courses.{Book, Lesson}
  alias EduBase.Math.Technique

  @batch_size 500

  @datasets ~w(chinese_chars chinese_words chinese_idioms strokes poems english_words nce englishpod math_techniques math_renhua3 ielts_words)

  # 新概念英语分册（跳过 data.json 中带 "(85)" 的复刻版）
  @nce_book_titles %{
    "NCE1" => {"新概念英语 第一册", "First Things First · 英语初阶"},
    "NCE2" => {"新概念英语 第二册", "Practice and Progress · 实践与进步"},
    "NCE3" => {"新概念英语 第三册", "Developing Skills · 培养技能"},
    "NCE4" => {"新概念英语 第四册", "Fluency in English · 流利英语"}
  }

  # chinese-dictionary 的汉字结构代码 → 中文名称
  @structure_names %{
    "D0" => "独体",
    "D1" => "镶嵌",
    "H0" => "左右",
    "H1" => "左右",
    "H2" => "左右",
    "H3" => "左右",
    "M0" => "左中右",
    "B0" => "上下",
    "B1" => "上下",
    "B2" => "上下",
    "B3" => "上下",
    "B4" => "上下",
    "E0" => "上中下",
    "R0" => "半包围",
    "R1" => "半包围",
    "R2" => "半包围",
    "R3" => "半包围",
    "R4" => "半包围",
    "R5" => "半包围",
    "Q0" => "全包围",
    "A0" => "品字"
  }

  @impl true
  def run(args) do
    Mix.Task.run("app.start")

    case args do
      ["all"] ->
        Enum.each(@datasets, &import_dataset/1)

      ["verify"] ->
        verify()

      [dataset] when dataset in @datasets ->
        import_dataset(dataset)

      _ ->
        Mix.raise("用法：mix edu_base.import <#{Enum.join(@datasets ++ ["all", "verify"], " | ")}>")
    end
  end

  ## 数据集导入

  defp import_dataset(dataset) do
    started = System.monotonic_time(:millisecond)

    case do_import(dataset) do
      {:ok, count, source_hash} ->
        duration = System.monotonic_time(:millisecond) - started
        record_run(dataset, "success", count, duration, source_hash, nil)
        Mix.shell().info("[#{dataset}] 导入完成：#{count} 条，耗时 #{duration}ms")

      {:error, reason} ->
        duration = System.monotonic_time(:millisecond) - started
        record_run(dataset, "failed", nil, duration, nil, inspect(reason))
        Mix.raise("[#{dataset}] 导入失败：#{reason}")
    end
  end

  defp do_import("chinese_chars") do
    import_chars(chinese_path("char_base.json"), chinese_path("char_detail.json"))
  end

  defp do_import("chinese_words"), do: import_words(chinese_path("word.json"), "word")
  defp do_import("chinese_idioms"), do: import_idioms(chinese_path("idiom.json"))
  defp do_import("strokes"), do: import_strokes(chinese_path("hanzi-wirter.json"))
  defp do_import("poems"), do: import_poems()
  defp do_import("english_words"), do: import_english_words(ecdict_path("ecdict.csv"))
  defp do_import("nce"), do: import_nce()
  defp do_import("englishpod"), do: import_englishpod()

  defp do_import("math_techniques"),
    do:
      import_math_techniques_file(
        Path.join([data_dir(), "math-mastery-master", "techniques.json"])
      )

  defp do_import("math_renhua3"),
    do: import_math_techniques_file(Path.join([data_dir(), "renhua", "grade3.json"]))

  defp do_import("ielts_words"), do: import_ielts_words()

  ## 雅思词汇（词光 Word Atlas 词库，CC BY 4.0）

  # 词条全文在 data/word-atlas/data/word-atlas.json；
  # 学习路径顺序与媒体位标志在 public/atlas/index.json 的 words 数组
  # （[id, word, zh, ipa, cefr索引, topic索引, media]，数组下标即 path_order）。
  defp import_ielts_words do
    entries_path = Path.join([data_dir(), "word-atlas", "data", "word-atlas.json"])
    index_path = Path.join([data_dir(), "word-atlas", "public", "atlas", "index.json"])

    with {:ok, hash} <- check_file(entries_path),
         {:ok, _} <- check_file(index_path),
         {:ok, rows} when is_list(rows) <- Jason.decode(File.read!(entries_path)),
         {:ok, index} <- Jason.decode(File.read!(index_path)) do
      order_media =
        index
        |> Map.fetch!("words")
        |> Enum.with_index()
        |> Map.new(fn {[id, _word, _zh, _ipa, _cefr, _topic, media], order} ->
          {id, {order, media}}
        end)

      now = now()

      {n, _} =
        rows
        |> Enum.map(fn row ->
          {order, media} =
            Map.get(order_media, row["id"]) ||
              Mix.raise("index.json 中找不到词条：#{row["id"]}")

          %{
            slug: row["id"],
            word: row["w"],
            uk: row["uk"],
            us: row["us"],
            senses: row["senses"] || [],
            examples: row["ex"] || [],
            collocations: row["col"] || [],
            family: row["fam"] || [],
            synonyms: row["syn"] || [],
            antonyms: row["ant"] || [],
            tip: row["tip"],
            note: row["note"],
            cefr: row["cefr"],
            topic: row["topic"],
            media: media,
            path_order: order,
            inserted_at: now,
            updated_at: now
          }
        end)
        |> Enum.chunk_every(@batch_size)
        |> Enum.reduce({0, nil}, fn batch, {count, _} ->
          {n, _} =
            Repo.insert_all(EduBase.Ielts.Word, batch,
              on_conflict:
                {:replace,
                 [
                   :word,
                   :uk,
                   :us,
                   :senses,
                   :examples,
                   :collocations,
                   :family,
                   :synonyms,
                   :antonyms,
                   :tip,
                   :note,
                   :cefr,
                   :topic,
                   :media,
                   :path_order,
                   :updated_at
                 ]},
              conflict_target: :slug,
              timeout: 120_000
            )

          {count + n, nil}
        end)

      {:ok, n, hash}
    else
      {:error, _} = error -> error
      _ -> {:error, "词光数据文件格式不符：#{data_dir()}/word-atlas"}
    end
  end

  ## 数学技巧库（融会贯通项目 + 仁华三年级奥数课程）

  # 融会贯通 JSON 由 export_techniques.js 从原项目 js/data.js 导出（含 qgen 覆盖标记）；
  # 仁华三年级 JSON 由《仁华学校奥林匹克数学课本·小学三年级》30 讲改编（data/renhua/grade3.json）。
  # 两者格式一致。除写入 math_techniques 表外，同时为每个技巧建知识图谱节点
  # （subject: math）、prereq 先修边与学习项挂载，供掌握度计算与 /admin/knowledge 图谱共用。
  defp import_math_techniques_file(path) do
    with {:ok, hash} <- check_file(path),
         {:ok, rows} when is_list(rows) <- Jason.decode(File.read!(path)) do
      now = now()

      entries =
        rows
        |> Enum.with_index()
        |> Enum.map(fn {row, index} ->
          %{
            code: row["id"] || Mix.raise("数据格式不符：#{path} 中缺少 id 字段"),
            stage: row["stage"] || "其他",
            grade: row["grade"] || "",
            name: row["name"] || row["id"],
            summary: row["summary"],
            kou: row["kou"],
            steps: row["steps"] || [],
            questions: row["questions"] || [],
            anim: row["anim"],
            has_qgen: row["has_qgen"] == true,
            position: row["position"] || index,
            prereq: row["prereq"],
            inserted_at: now,
            updated_at: now
          }
        end)

      {n, _} =
        Repo.insert_all(
          Technique,
          Enum.map(entries, &Map.drop(&1, [:prereq])),
          on_conflict:
            {:replace,
             [
               :stage,
               :grade,
               :name,
               :summary,
               :kou,
               :steps,
               :questions,
               :anim,
               :has_qgen,
               :position,
               :updated_at
             ]},
          conflict_target: :code,
          timeout: 120_000
        )

      link_math_knowledge_graph(entries)

      {:ok, n, hash}
    else
      {:error, _} = error -> error
      _ -> {:error, "文件内容不是合法的 JSON 数组：#{path}"}
    end
  end

  # 知识图谱：节点 + prereq 先修边（source 是 target 的先修）+ item_link 挂载
  defp link_math_knowledge_graph(entries) do
    alias EduBase.Knowledge

    nodes =
      Map.new(entries, fn entry ->
        {:ok, node} =
          Knowledge.upsert_node(%{
            subject: "math",
            stage: "#{entry.stage}·#{entry.grade}",
            code: entry.code,
            name: entry.name,
            summary: entry.summary,
            bloom_level: "apply"
          })

        {:ok, _} = Knowledge.upsert_link(node, "math_technique", entry.code)
        {entry.code, node}
      end)

    Enum.each(entries, fn entry ->
      with prereq when is_binary(prereq) <- entry.prereq,
           %{} = source <- nodes[prereq] do
        {:ok, _edge} = Knowledge.upsert_edge(source, nodes[entry.code], "prerequisite_of")
      else
        nil -> :ok
        _ -> Mix.shell().info("[math_techniques] 跳过未知前置依赖：#{entry.code} ← #{entry.prereq}")
      end
    end)
  end

  ## 新概念英语（nce 在线点读项目）

  # data/nce/data.json 列出分册与远程路径；每册的 book.json 列出单元，
  # 每个单元有 <filename>.mp3（音频）与 <filename>.lrc（`[mm:ss.xx]英文 | 中文` 逐句字幕）。
  # 音频保留远程 URL，只把逐句中英对照导入数据库。
  defp import_nce do
    path = Path.join([data_dir(), "nce", "data.json"])

    with {:ok, hash} <- check_file(path),
         {:ok, %{"books" => books}} when is_list(books) <- Jason.decode(File.read!(path)) do
      count =
        books
        |> Enum.filter(&Map.has_key?(@nce_book_titles, &1["key"]))
        |> Enum.with_index(1)
        |> Enum.map(fn {book, position} -> import_nce_book(book, position) end)
        |> Enum.sum()

      {:ok, count, hash}
    else
      {:error, _} = error -> error
      _ -> {:error, "目录文件格式不符：#{path}"}
    end
  end

  defp import_nce_book(%{"key" => key, "path" => raw_path}, position) do
    base = String.trim_trailing(raw_path || "", "/")
    {title, subtitle} = Map.fetch!(@nce_book_titles, key)

    with {:ok, book_json} <- fetch_json("#{base}/book.json") do
      now = now()

      {1, [%{id: book_id}]} =
        Repo.insert_all(
          Book,
          [
            %{
              key: key,
              title: title,
              subtitle: subtitle,
              level: book_json["level"],
              cover_url: nce_asset_url(base, book_json["cover"]),
              position: position,
              inserted_at: now,
              updated_at: now
            }
          ],
          on_conflict:
            {:replace, [:title, :subtitle, :level, :cover_url, :position, :updated_at]},
          conflict_target: :key,
          returning: [:id]
        )

      rows =
        (book_json["units"] || [])
        |> Enum.with_index(1)
        |> Task.async_stream(
          fn {unit, unit_position} ->
            filename = unit["filename"]

            case fetch_text("#{base}/#{URI.encode(filename)}.lrc") do
              {:ok, lrc} ->
                %{
                  book_id: book_id,
                  title: unit["title"] || filename,
                  filename: filename,
                  audio_url: "#{base}/#{URI.encode(filename)}.mp3",
                  sentences: parse_nce_lrc(lrc),
                  position: unit_position,
                  inserted_at: now,
                  updated_at: now
                }

              {:error, reason} ->
                Mix.shell().error("[nce] 跳过 #{key} #{filename}：#{reason}")
                nil
            end
          end,
          max_concurrency: 8,
          timeout: 60_000
        )
        |> Enum.flat_map(fn
          {:ok, nil} -> []
          {:ok, row} -> [row]
          {:exit, reason} -> Mix.raise("[nce] 下载失败：#{inspect(reason)}")
        end)

      {n, _} =
        Repo.insert_all(Lesson, rows,
          on_conflict: {:replace, [:title, :audio_url, :sentences, :position, :updated_at]},
          conflict_target: [:book_id, :filename],
          timeout: 120_000
        )

      Mix.shell().info("[nce] #{key}：#{n} 篇课文")
      n
    end
  end

  defp nce_asset_url(_base, nil), do: nil
  defp nce_asset_url(base, asset), do: "#{base}/#{URI.encode(asset)}"

  defp fetch_json(url) do
    case fetch(url) do
      {:ok, body} when is_map(body) -> {:ok, body}
      {:ok, body} when is_binary(body) -> Jason.decode(body)
      {:error, _} = error -> error
    end
  end

  defp fetch_text(url) do
    case fetch(url) do
      {:ok, body} when is_binary(body) -> {:ok, body}
      {:ok, _} -> {:error, "响应不是文本：#{url}"}
      {:error, _} = error -> error
    end
  end

  defp fetch(url) do
    case Req.get(url, retry: :transient, receive_timeout: 30_000) do
      {:ok, %{status: 200, body: body}} -> {:ok, body}
      {:ok, %{status: status}} -> {:error, "HTTP #{status}：#{url}"}
      {:error, reason} -> {:error, "请求失败 #{url}：#{Exception.message(reason)}"}
    end
  end

  # `[mm:ss.xx]英文 | 中文`；无中文时 chinese 为空字符串；英文为空的行丢弃
  defp parse_nce_lrc(text) do
    text
    |> String.split("\n")
    |> Enum.flat_map(fn line ->
      case Regex.run(~r/^\[(\d{1,2}):(\d{2})\.(\d{2,3})\]\s*(.*)$/, String.trim(line)) do
        [_, minutes, seconds, fraction, content] ->
          {english, chinese} =
            case String.split(content, "|", parts: 2) do
              [en, cn] -> {String.trim(en), String.trim(cn)}
              [en] -> {String.trim(en), ""}
            end

          if english == "" do
            []
          else
            seconds =
              String.to_integer(minutes) * 60 + String.to_integer(seconds) +
                String.to_float("0." <> fraction)

            [%{"time" => Float.round(seconds, 3), "english" => english, "chinese" => chinese}]
          end

        _ ->
          []
      end
    end)
    |> Enum.sort_by(& &1["time"])
  end

  ## EnglishPod 365（EnglishPodPlayer 项目）

  # data/EnglishPodPlayer/manifest.json 列出 365 期节目；每期的 SRT 字幕（含时间轴）
  # 导入为 sentences，md（PDF 讲解转换）解析出核心对话与词汇表。
  # mp3 较大不入库：文件存在时 audio_url 指向内置流式路由，缺失则页面用浏览器 TTS。
  defp import_englishpod do
    dir = Path.join(data_dir(), "EnglishPodPlayer")
    path = Path.join(dir, "manifest.json")

    with {:ok, hash} <- check_file(path),
         {:ok, manifest} when is_list(manifest) <- Jason.decode(File.read!(path)) do
      now = now()

      {1, [%{id: book_id}]} =
        Repo.insert_all(
          Book,
          [
            %{
              key: EduBase.Courses.englishpod_key(),
              title: "EnglishPod 365",
              subtitle: "365 期情景英语播客 · 字幕点读 · 核心词汇",
              level: nil,
              cover_url: nil,
              position: 0,
              inserted_at: now,
              updated_at: now
            }
          ],
          on_conflict:
            {:replace, [:title, :subtitle, :level, :cover_url, :position, :updated_at]},
          conflict_target: :key,
          returning: [:id]
        )

      rows =
        manifest
        |> Enum.sort_by(& &1["id"])
        |> Enum.flat_map(fn entry ->
          case englishpod_row(dir, entry, book_id, now) do
            nil -> []
            row -> [row]
          end
        end)

      {n, _} =
        Repo.insert_all(Lesson, rows,
          on_conflict:
            {:replace,
             [
               :title,
               :audio_url,
               :sentences,
               :position,
               :category,
               :dialogue,
               :vocab,
               :updated_at
             ]},
          conflict_target: [:book_id, :filename],
          timeout: 120_000
        )

      Mix.shell().info("[englishpod] #{n} 期节目")
      {:ok, n, hash}
    else
      {:error, _} = error -> error
      _ -> {:error, "目录文件格式不符：#{path}"}
    end
  end

  defp englishpod_row(dir, entry, book_id, now) do
    number = entry["number"]
    filename = "englishpod_#{number}"
    srt_path = Path.join([dir, "srt", "#{filename}.srt"])
    md_path = Path.join([dir, "md", "#{filename}.md"])

    if File.exists?(srt_path) and File.exists?(md_path) do
      {category, title} = englishpod_title(entry["title"] || filename)
      {dialogue, vocab} = parse_englishpod_md(File.read!(md_path))

      %{
        book_id: book_id,
        title: title,
        filename: filename,
        audio_url: englishpod_audio_url(dir, entry["mp3"]),
        sentences: parse_englishpod_srt(File.read!(srt_path)),
        position: entry["id"] || 0,
        category: category,
        dialogue: dialogue,
        vocab: vocab,
        inserted_at: now,
        updated_at: now
      }
    else
      Mix.shell().error("[englishpod] 跳过 #{filename}：srt 或 md 文件缺失")
      nil
    end
  end

  # mp3 在 DATA_DIR 里就返回流式路由 URL（由 EnglishpodAudioController 服务）；
  # 没有音频的期数留 nil，页面回退到浏览器语音合成
  defp englishpod_audio_url(dir, mp3) when is_binary(mp3) do
    basename = Path.basename(mp3)

    if File.exists?(Path.join(dir, mp3)) do
      "/englishpod-audio/" <> URI.encode(basename)
    end
  end

  defp englishpod_audio_url(_dir, _mp3), do: nil

  # "Elementary - Difficult Customer" → {"Elementary", "Difficult Customer"}
  defp englishpod_title(full_title) do
    case String.split(full_title, " - ", parts: 2) do
      [category, title] when title != "" -> {category, title}
      _ -> {nil, full_title}
    end
  end

  # SRT 字幕块：序号 + `HH:MM:SS,mmm --> HH:MM:SS,mmm` + 一到多行文本
  defp parse_englishpod_srt(text) do
    text
    |> String.replace("\r\n", "\n")
    |> String.split(~r/\n{2,}/)
    |> Enum.flat_map(fn block ->
      case String.split(String.trim(block), "\n") do
        [_seq, timing | text_lines] ->
          case Regex.run(~r/(\d{2}):(\d{2}):(\d{2})[,.](\d{3})\s*-->/, timing) do
            [_, h, m, s, ms] ->
              english = text_lines |> Enum.map_join(" ", &String.trim/1) |> String.trim()

              if english == "" do
                []
              else
                seconds =
                  String.to_integer(h) * 3600 + String.to_integer(m) * 60 +
                    String.to_integer(s) + String.to_integer(ms) / 1000

                [%{"time" => Float.round(seconds, 3), "english" => english, "chinese" => ""}]
              end

            _ ->
              []
          end

        _ ->
          []
      end
    end)
    |> Enum.sort_by(& &1["time"])
  end

  # md 结构：`# 标题`、对话行（`**A:** ...`）、`## Key Vocabulary`、
  # `## Supplementary Vocabulary`（`- **term** *pos* — definition`）。
  # 返回 {对话, 词汇}；部分期数缺词汇段落，容忍缺失。
  defp parse_englishpod_md(text) do
    lines = String.split(text, "\n")

    dialogue =
      lines
      |> Enum.take_while(&(&1 != "## Key Vocabulary"))
      |> Enum.flat_map(fn line ->
        case Regex.run(~r/^\*\*(.+?):\*\*\s*(.+)$/, line) do
          [_, speaker, text] -> [%{"speaker" => speaker, "line" => String.trim(text)}]
          _ -> []
        end
      end)

    vocab =
      parse_vocab_section(lines, "Key Vocabulary", "key") ++
        parse_vocab_section(lines, "Supplementary Vocabulary", "supplementary")

    {dialogue, vocab}
  end

  defp parse_vocab_section(lines, heading, level) do
    case Enum.drop_while(lines, &(&1 != "## " <> heading)) do
      [] ->
        []

      [_heading | rest] ->
        rest
        |> Enum.take_while(&(not String.starts_with?(&1, "## ")))
        |> Enum.flat_map(fn line ->
          case Regex.run(~r/^-\s+\*\*(.+?)\*\*\s*(?:\*(.+?)\*)?\s*(?:[—–-]\s*(.*))?$/u, line) do
            [_, term] ->
              [%{"term" => term, "pos" => nil, "definition" => nil, "level" => level}]

            [_, term, pos] ->
              [%{"term" => term, "pos" => pos, "definition" => nil, "level" => level}]

            [_, term, pos, definition] ->
              [
                %{
                  "term" => term,
                  "pos" => nilify(pos),
                  "definition" => nilify(definition),
                  "level" => level
                }
              ]

            _ ->
              []
          end
        end)
    end
  end

  ## 英汉词典（ECDICT 项目 CSV）

  # 字段顺序：word,phonetic,definition,translation,pos,collins,oxford,tag,bnc,frq,exchange,detail,audio
  # CSV 中字段内的换行以字面 "\n" 存储，导入时还原为真实换行。
  defp import_english_words(path) do
    with {:ok, hash} <- check_file(path) do
      now = now()

      count =
        path
        |> File.stream!()
        |> NimbleCSV.RFC4180.parse_stream(skip_headers: true)
        |> Stream.map(fn fields ->
          [
            word,
            phonetic,
            definition,
            translation,
            pos,
            collins,
            oxford,
            tag,
            bnc,
            frq,
            exchange | _
          ] =
            fields ++ List.duplicate("", 13)

          %{
            word: validate_english_word!(word, path),
            phonetic: nilify(phonetic),
            definition: nilify(unescape(definition)),
            translation: nilify(unescape(translation)),
            pos: nilify(pos),
            collins: zero_nil_int(collins),
            oxford: String.trim(oxford) == "1",
            tag: nilify(tag),
            bnc: zero_nil_int(bnc),
            frq: zero_nil_int(frq),
            exchange: nilify(exchange),
            inserted_at: now,
            updated_at: now
          }
        end)
        |> Stream.chunk_every(@batch_size)
        |> Enum.reduce(0, fn batch, acc ->
          {n, _} =
            Repo.insert_all(EnglishWord, batch,
              on_conflict:
                {:replace,
                 [
                   :phonetic,
                   :definition,
                   :translation,
                   :pos,
                   :collins,
                   :oxford,
                   :tag,
                   :bnc,
                   :frq,
                   :exchange,
                   :updated_at
                 ]},
              conflict_target: :word,
              timeout: 120_000
            )

          acc + n
        end)

      {:ok, count, hash}
    end
  end

  defp unescape(text), do: String.replace(text, "\\n", "\n")

  defp nilify(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  # 0 表示「无词频排名/无星级」，存为 nil 便于排序时 nulls last
  defp zero_nil_int(text) do
    case String.trim(text) do
      "" -> nil
      "0" -> nil
      trimmed -> String.to_integer(trimmed)
    end
  end

  defp validate_english_word!(word, path) do
    case String.trim(word) do
      "" -> Mix.raise("数据格式不符：#{path} 中存在缺少 word 字段的行")
      trimmed -> trimmed
    end
  end

  ## 单字（char_base + char_detail 合并）

  defp import_chars(base_path, detail_path) do
    with {:ok, base_hash} <- check_file(base_path),
         {:ok, detail_hash} <- check_file(detail_path) do
      definitions =
        stream_records(detail_path)
        |> Map.new(fn row -> {row["char"], build_definition(row)} end)

      now = now()

      count =
        stream_records(base_path)
        |> Stream.map(fn row ->
          pinyin = row["pinyin"] || []

          %{
            char: validate_char!(row, base_path),
            pinyin: Enum.join(pinyin, ";"),
            pinyin_plain: Enum.map_join(pinyin, ";", &Pinyin.to_plain/1),
            radical: row["radicals"],
            stroke_count: row["strokes"],
            structure: Map.get(@structure_names, row["structure"], row["structure"]),
            definition: Map.get(definitions, row["char"]),
            inserted_at: now,
            updated_at: now
          }
        end)
        |> Stream.chunk_every(@batch_size)
        |> Enum.reduce(0, fn batch, acc ->
          {n, _} =
            Repo.insert_all(Character, batch,
              on_conflict:
                {:replace,
                 [
                   :pinyin,
                   :pinyin_plain,
                   :radical,
                   :stroke_count,
                   :structure,
                   :definition,
                   :updated_at
                 ]},
              conflict_target: :char
            )

          acc + n
        end)

      {:ok, count, base_hash <> ":" <> detail_hash}
    end
  end

  defp build_definition(%{"pronunciations" => pronunciations}) when is_list(pronunciations) do
    multi? = length(pronunciations) > 1

    pronunciations
    |> Enum.map(fn pronunciation ->
      contents =
        (pronunciation["explanations"] || [])
        |> Enum.map(& &1["content"])
        |> Enum.reject(&is_nil/1)

      text = Enum.join(contents, "\n")

      if multi? do
        "【#{pronunciation["pinyin"]}】\n#{text}"
      else
        text
      end
    end)
    |> Enum.join("\n")
    |> case do
      "" -> nil
      text -> text
    end
  end

  defp build_definition(_), do: nil

  ## 词语

  defp import_words(path, type) do
    with {:ok, hash} <- check_file(path) do
      now = now()

      count =
        stream_records(path)
        |> Stream.map(fn row ->
          %{
            word: validate_word!(row, path),
            pinyin: row["pinyin"],
            pinyin_plain: plain_word_pinyin(row),
            type: type,
            definition: row["explanation"],
            example: nil,
            source: nil,
            inserted_at: now,
            updated_at: now
          }
        end)
        |> Stream.chunk_every(@batch_size)
        |> Enum.reduce(0, fn batch, acc ->
          {n, words} =
            Repo.insert_all(Word, batch,
              on_conflict:
                {:replace,
                 [:pinyin, :pinyin_plain, :type, :definition, :example, :source, :updated_at]},
              conflict_target: :word,
              returning: [:id, :word]
            )

          link_word_characters(words)
          acc + n
        end)

      {:ok, count, hash}
    end
  end

  ## 成语（含出处与引例）

  defp import_idioms(path) do
    with {:ok, hash} <- check_file(path) do
      now = now()

      count =
        stream_records(path)
        |> Stream.map(fn row ->
          %{
            word: validate_word!(row, path),
            pinyin: row["pinyin"],
            pinyin_plain: plain_word_pinyin(row),
            type: "idiom",
            definition: row["explanation"],
            example: encode_quote(row["quote"]),
            source: encode_source(row["source"]),
            inserted_at: now,
            updated_at: now
          }
        end)
        |> Stream.chunk_every(@batch_size)
        |> Enum.reduce(0, fn batch, acc ->
          {n, words} =
            Repo.insert_all(Word, batch,
              on_conflict:
                {:replace,
                 [:pinyin, :pinyin_plain, :type, :definition, :example, :source, :updated_at]},
              conflict_target: :word,
              returning: [:id, :word]
            )

          link_word_characters(words)
          acc + n
        end)

      {:ok, count, hash}
    end
  end

  # 引例放入 example（JSON 数组），展示在例句模块
  defp encode_quote(%{"text" => text} = quote) when is_binary(text) do
    suffix = if book = quote["book"], do: " —— #{book}", else: ""
    Jason.encode!([text <> suffix])
  end

  defp encode_quote(_), do: nil

  defp encode_source(%{"text" => text} = source) when is_binary(text) do
    case source["book"] do
      nil -> text
      book -> "#{text}（#{book}）"
    end
  end

  defp encode_source(_), do: nil

  # 无声调拼音 + 首字母缩写（如 yxxyy）
  defp plain_word_pinyin(row) do
    plain = Pinyin.to_plain(row["pinyin"] || "")

    case row["abbr"] do
      abbr when is_binary(abbr) ->
        abbr = abbr |> String.downcase() |> String.replace(~r/[^a-z]/, "")

        if abbr != "" and abbr != plain do
          plain <> ";" <> abbr
        else
          plain
        end

      _ ->
        plain
    end
  end

  # 建立 词语 ↔ 单字 关联（仅链接已导入的字）
  defp link_word_characters(words) do
    chars =
      words
      |> Enum.flat_map(fn %{word: word} -> String.graphemes(word) end)
      |> Enum.uniq()

    id_by_char =
      Repo.all(from c in Character, where: c.char in ^chars, select: {c.char, c.id})
      |> Map.new()

    links =
      for %{id: word_id, word: word} <- words,
          {char, index} <- word |> String.graphemes() |> Enum.with_index(),
          character_id = id_by_char[char],
          not is_nil(character_id) do
        %{word_id: word_id, character_id: character_id, position: index}
      end

    unless links == [] do
      Repo.insert_all(WordCharacter, links, on_conflict: :nothing)
    end
  end

  ## 笔顺数据

  # hanzi-wirter.json 是单个 JSON 对象：{字 => {"strokes" => [...], "medians" => [...], ...}}，
  # 拆分为逐字静态资源 priv/static/assets/strokes/{码位十六进制}.json，供前端笔顺动画按需加载。
  defp import_strokes(path) do
    with {:ok, hash} <- check_file(path),
         {:ok, data} when is_map(data) <- Jason.decode(File.read!(path)) do
      target_dir = Path.join([:code.priv_dir(:edu_base), "static", "assets", "strokes"])
      File.mkdir_p!(target_dir)

      count =
        Enum.reduce(data, 0, fn
          {<<_::utf8>> = char, %{"strokes" => strokes} = entry}, acc when is_list(strokes) ->
            hex = char |> String.to_charlist() |> hd() |> Integer.to_string(16) |> String.upcase()
            out = %{strokes: strokes, medians: Map.get(entry, "medians", [])}
            File.write!(Path.join(target_dir, "#{hex}.json"), Jason.encode!(out))
            acc + 1

          {key, _}, acc ->
            Mix.shell().info("[strokes] 跳过无法识别的条目：#{inspect(key)}")
            acc
        end)

      {:ok, count, hash}
    else
      {:error, _} = error -> error
      _ -> {:error, "文件内容不是合法的 JSON 对象：#{path}"}
    end
  end

  ## 诗词（chinese-poetry-md 项目）

  # 数据源目录为 data/chinese-poetry-md，每首诗一个 Markdown 文件：
  # poems/<前缀>/<作者slug>/<诗题slug>.md，YAML frontmatter（title/author/dynasty）
  # + 「## 正文」段落（markdown 列表行）。bio.md 是作者简介，不导入。
  defp import_poems do
    dir = Path.join(data_dir(), "chinese-poetry-md")

    if File.dir?(dir) do
      files =
        dir
        |> Path.join("poems/**/*.md")
        |> Path.wildcard()
        |> Enum.reject(&(Path.basename(&1) == "bio.md"))
        |> Enum.sort()

      if files == [] do
        {:error, "在 #{dir} 下没有找到任何诗词 Markdown 文件"}
      else
        now = now()

        count =
          files
          |> Stream.flat_map(&poem_md_rows(&1, now))
          |> Stream.chunk_every(@batch_size)
          |> Enum.reduce(0, fn batch, acc ->
            # 同一批内可能有重复 id（ON CONFLICT 不允许一行被影响两次），批内先去重
            batch = Enum.uniq_by(batch, & &1.digest)

            {n, _} =
              Repo.insert_all(Poem, batch,
                on_conflict:
                  {:replace,
                   [
                     :title,
                     :author,
                     :collection,
                     :content,
                     :searchable,
                     :pinyin,
                     :translation,
                     :appreciation,
                     :notes,
                     :updated_at
                   ]},
                conflict_target: :digest,
                timeout: 120_000
              )

            acc + n
          end)

        {:ok, count, combined_hash(Enum.map(files, &file_hash/1))}
      end
    else
      {:error, "目录不存在：#{dir}"}
    end
  end

  defp poem_md_rows(path, now) do
    with [_, frontmatter, body] <- String.split(File.read!(path), "---\n", parts: 3),
         meta = parse_frontmatter(frontmatter),
         title when is_binary(title) and title != "" <- meta["title"],
         content when is_binary(content) <- extract_section(body, "正文") do
      author = meta["author"]
      collection = meta["dynasty"] || "其他"
      digest_source = meta["id"] || Enum.join([collection, title, author || "", content], "")

      [
        %{
          title: title,
          author: author,
          collection: collection,
          content: content,
          digest: :crypto.hash(:sha256, digest_source) |> Base.encode16(case: :lower),
          # 繁简归一化：简体查询也能命中繁体语料
          searchable: Simplified.convert(Enum.join([title, author || "", content], " ")),
          pinyin: extract_section(body, "拼音"),
          translation: extract_section(body, "译文"),
          appreciation: extract_section(body, "赏析"),
          notes: extract_section(body, "注释"),
          inserted_at: now,
          updated_at: now
        }
      ]
    else
      _ ->
        Mix.shell().info("[poems] 跳过无法解析的文件：#{path}")
        []
    end
  end

  # 简单 key: value 解析（忽略 tags 等多行列表字段）
  defp parse_frontmatter(frontmatter) do
    for line <- String.split(frontmatter, "\n"),
        [key, value] <- [String.split(line, ": ", parts: 2)],
        key != "",
        not String.starts_with?(key, " "),
        value = String.trim(value),
        value != "",
        into: %{} do
      {key, value}
    end
  end

  # 提取「## 正文」等段落：从该标题到下一个「## 」标题，去掉 markdown 列表前缀，
  # 丢弃「* 此部分翻译来自AI」之类的备注行；无该段落或段落为空时返回 nil
  defp extract_section(body, name) do
    lines = String.split(body, "\n")

    case Enum.drop_while(lines, &(&1 != "## " <> name)) do
      [] ->
        nil

      [_heading | rest] ->
        rest
        |> Enum.take_while(&(not String.starts_with?(&1, "## ")))
        |> Enum.map(&String.trim_leading(&1, "- "))
        |> Enum.map(&String.trim/1)
        |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "*")))
        |> Enum.join("\n")
        |> case do
          "" -> nil
          text -> text
        end
    end
  end

  defp file_hash(path),
    do: path |> File.read!() |> then(&:crypto.hash(:sha256, &1)) |> Base.encode16(case: :lower)

  defp combined_hash(hashes),
    do:
      hashes |> Enum.join(":") |> then(&:crypto.hash(:sha256, &1)) |> Base.encode16(case: :lower)

  ## verify

  defp verify do
    checks = [
      {"chinese_characters", fn -> Repo.aggregate(Character, :count) end, "的"},
      {"chinese_words", fn -> Repo.aggregate(Word, :count) end, "你好"},
      {"english_words", fn -> Repo.aggregate(EnglishWord, :count) end, "apple"}
    ]

    Enum.each(checks, fn {table, count_fun, sample} ->
      count = count_fun.()

      if count == 0 do
        Mix.raise("[verify] #{table} 为空，请先导入数据")
      else
        Mix.shell().info("[verify] #{table}: #{count} 条")
      end

      if sample_check(table, sample) do
        Mix.shell().info("[verify] 抽样「#{sample}」存在 ✓")
      else
        Mix.shell().info("[verify] 警告：抽样「#{sample}」不存在（词库可能不完整）")
      end
    end)
  end

  defp sample_check("chinese_characters", char),
    do: not is_nil(Repo.get_by(Character, char: char))

  defp sample_check("chinese_words", word), do: not is_nil(Repo.get_by(Word, word: word))

  defp sample_check("english_words", word),
    do: not is_nil(Repo.get_by(EnglishWord, word: word))

  ## 工具函数

  defp chinese_path(relative), do: Path.join([data_dir(), "chinese", relative])
  defp ecdict_path(relative), do: Path.join([data_dir(), "ecdict", relative])

  defp data_dir do
    System.get_env("DATA_DIR") || Application.get_env(:edu_base, :data_dir) || "data"
  end

  defp check_file(path) do
    if File.exists?(path) do
      {:ok,
       path |> File.read!() |> then(&:crypto.hash(:sha256, &1)) |> Base.encode16(case: :lower)}
    else
      {:error, "原始数据文件不存在：#{path}"}
    end
  end

  # chinese-dictionary 数据格式：每条记录一行 JSON，行尾带逗号，
  # 数组文件（word.json / idiom.json）首行 "["、末行 "]"。
  defp stream_records(path) do
    path
    |> File.stream!()
    |> Stream.map(&String.trim/1)
    |> Stream.reject(&(&1 in ["", "[", "]"]))
    |> Stream.map(&String.trim_trailing(&1, ","))
    |> Stream.map(fn line ->
      case Jason.decode(line) do
        {:ok, row} when is_map(row) -> row
        _ -> Mix.raise("JSON 解析失败：#{path} 中的一行不是合法的 JSON 对象")
      end
    end)
  end

  defp validate_char!(row, path) do
    case row["char"] do
      char when is_binary(char) and byte_size(char) > 0 -> char
      _ -> Mix.raise("数据格式不符：#{path} 中缺少 char 字段（行：#{inspect(row, limit: 5)}）")
    end
  end

  defp validate_word!(row, path) do
    case row["word"] do
      word when is_binary(word) and byte_size(word) > 0 -> word
      _ -> Mix.raise("数据格式不符：#{path} 中缺少 word 字段（行：#{inspect(row, limit: 5)}）")
    end
  end

  defp now, do: DateTime.utc_now() |> DateTime.truncate(:second)

  defp record_run(dataset, status, count, duration_ms, hash, error) do
    Repo.insert!(%ImportRun{
      dataset: dataset,
      status: status,
      records_count: count,
      duration_ms: duration_ms,
      source_hash: hash,
      error: error
    })
  end
end
