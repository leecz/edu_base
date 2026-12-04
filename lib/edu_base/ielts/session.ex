defmodule EduBase.Ielts.Session do
  @moduledoc """
  学习会话编排（纯函数，移植自词光 word-atlas `src/store/session.ts`）：

  - 步骤编排：复习词在前，新词每 5 个一组（先 intro 初见，再乱序测验）
  - 题型选择：新词/弱记忆偏「看图/看义」，熟词偏「拼写」
  - 干扰项：学习路径 ±400 窗口内按题型打分取 3 个
  - 判分：错→1，提示→2，慢→2，快拼写→4，其余→3
  - 答错重练：换题型插到 index+4 处，每词最多 2 次，重练不重复计分
  """

  import Bitwise, only: [&&&: 2, bxor: 2]

  alias EduBase.Ielts.Word

  @irregular_raw "arise arose arisen|awake awoke awoken|bear bore borne born|beat beat beaten|become became|begin began begun beginn|bend bent|bet bet|bind bound|bite bit bitten|bleed bled|blow blew blown|break broke broken|breed bred|bring brought|broadcast broadcast|build built|burn burnt burned|burst burst|buy bought|catch caught|choose chose chosen|cling clung|come came|cost cost|creep crept|cut cut cutt|deal dealt|dig dug|do did done does|draw drew drawn|dream dreamt dreamed|drink drank drunk|drive drove driven|eat ate eaten|fall fell fallen|feed fed|feel felt|fight fought|find found|flee fled|fling flung|fly flew flown flies|forbid forbade forbidden|forget forgot forgotten|forgive forgave forgiven|freeze froze frozen|get got gotten gett|give gave given|go went gone goes|grind ground|grow grew grown|hang hung|have had has|hear heard|hide hid hidden|hit hit hitt|hold held|hurt hurt|keep kept|kneel knelt|know knew known|lay laid|lead led|lean leant leaned|leap leapt leaped|learn learnt learned|leave left|lend lent|let let|lie lay lain|light lit|lose lost|make made|mean meant|meet met|pay paid|prove proved proven|put put putt|quit quit|read read|ride rode ridden|ring rang rung|rise rose risen|run ran runn|say said|see saw seen|seek sought|sell sold|send sent|set set|sew sewed sewn|shake shook shaken|shed shed|shine shone|shoot shot|show showed shown|shrink shrank shrunk|shut shut|sing sang sung|sink sank sunk|sit sat sitt|sleep slept|slide slid|sling slung|speak spoke spoken|speed sped|spend spent|spill spilt spilled|spin spun spinn|spy spied spies|mislead misled|spit spat|split split|spread spread|spring sprang sprung|stand stood|steal stole stolen|stick stuck|sting stung|stink stank stunk|stride strode|strike struck|string strung|strive strove striven|swear swore sworn|sweep swept|swell swelled swollen|swim swam swum swimm|swing swung|take took taken|teach taught|tear tore torn|tell told|think thought|throw threw thrown|tread trod trodden|understand understood|undertake undertook undertaken|upset upset|wake woke woken|wear wore worn|weave wove woven|weep wept|win won winn|wind wound|withdraw withdrew withdrawn|write wrote written|be was were been is are am|child children|man men|woman women|foot feet|tooth teeth|mouse mice|person people|good better best|bad worse worst|far further farther furthest"

  @irregular Map.new(String.split(@irregular_raw, "|"), fn row ->
               [base | forms] = String.split(row, " ")
               {base, forms}
             end)

  @quiz_kinds [:meaning, :picture, :listen, :spell]

  def quiz_kinds, do: @quiz_kinds

  ## 步骤编排

  @doc """
  构建会话步骤。`due` 为 `%{word, memory}` 列表（复习词），
  `fresh` 为 `%Word{}` 列表（新词）。返回 step 列表：

      %{word: %Word{}, kind: :intro | :meaning | :picture | :listen | :spell,
        options: [%Word{}] | nil, retry: boolean}
  """
  def build(due, fresh, seed \\ System.system_time(:millisecond)) do
    review_steps =
      due
      |> Enum.with_index()
      |> Enum.map(fn {%{word: word, memory: memory}, i} ->
        quiz_step(word, stability_of(memory), seed + i)
      end)

    new_steps =
      fresh
      |> Enum.chunk_every(5)
      |> Enum.with_index()
      |> Enum.flat_map(fn {group, g} ->
        intros = Enum.map(group, &%{word: &1, kind: :intro, options: nil, retry: false})

        quizzes =
          group
          |> shuffle(seed + g)
          |> Enum.with_index()
          |> Enum.map(fn {word, i} -> quiz_step(word, 0, seed + 1000 + g + i) end)

        intros ++ quizzes
      end)

    review_steps ++ new_steps
  end

  defp quiz_step(word, stability, salt) do
    kind = quiz_kind(word, stability, salt)

    options =
      if kind == :spell do
        nil
      else
        word
        |> EduBase.Ielts.distractor_pool()
        |> distractors(word, kind, salt)
      end

    %{word: word, kind: kind, options: options, retry: false}
  end

  # 直接取 FSRS 的稳定度（天数），新词/无记忆为 0
  defp stability_of(nil), do: 0
  defp stability_of(%{stability: stability}) when is_number(stability), do: stability
  defp stability_of(_), do: 0

  ## 题型选择（确定性哈希）

  @doc "照词光 quizKind：弱记忆（稳定度<2）偏 picture/meaning，熟词偏 spell。"
  def quiz_kind(%Word{} = word, stability, salt, spell_enabled \\ true) do
    has_img = Word.has_media?(word, :img)
    roll = rem(hash_seed(word.slug <> to_string(salt)), 100)

    cond do
      stability < 2 ->
        cond do
          has_img and roll < 45 -> :picture
          roll < 80 -> :meaning
          true -> :listen
        end

      spell_enabled and (stability >= 4 or roll < 35) ->
        cond do
          roll < 75 -> :spell
          has_img -> :picture
          true -> :listen
        end

      true ->
        cond do
          roll < 50 -> :listen
          has_img -> :picture
          true -> :meaning
        end
    end
  end

  @doc "答错重练时换一个题型：看义答错→看图（无图→听音），其他→看义。"
  def retry_kind(:meaning, has_img), do: if(has_img, do: :picture, else: :listen)
  def retry_kind(_kind, _has_img), do: :meaning

  @doc "在 `index + 4` 处插入重练步骤（每词最多 2 次）。"
  def insert_retry(steps, index, step) do
    retries = Enum.count(steps, &(&1.word.slug == step.word.slug and &1.retry))

    if retries < 2 do
      # 重练题型只会是 picture/listen/meaning（不需要拼写），都需要选项
      kind = retry_kind(step.kind, Word.has_media?(step.word, :img))

      options =
        step.word
        |> EduBase.Ielts.distractor_pool()
        |> distractors(step.word, kind, System.system_time(:millisecond))

      retry_step = %{word: step.word, kind: kind, options: options, retry: true}
      at = min(length(steps), index + 4)
      List.insert_at(steps, at, retry_step)
    else
      steps
    end
  end

  ## 干扰项

  @doc """
  从候选池选 3 个干扰项，与答案混洗成 4 选项（返回 `%Word{}` 列表）。
  排除同词、首义项中文相同者；meaning 偏同 CEFR/词性，
  picture/listen 偏同首字母、长度相近。
  """
  def distractors(pool, %Word{} = word, kind, seed) do
    target = normalize(word.word)
    zh_core = zh_core(word)

    pool
    |> Enum.reject(fn w ->
      w.slug == word.slug or normalize(w.word) == target or
        (zh_core != "" and zh_contains?(w, zh_core))
    end)
    |> Enum.map(fn w -> {distractor_score(w, word, kind, target, seed), w} end)
    |> Enum.sort_by(fn {score, _} -> -score end)
    |> Enum.reduce_while({MapSet.new(), []}, fn {_score, w}, {seen, picks} ->
      key = if kind == :meaning, do: sense_zh(w), else: normalize(w.word)

      if MapSet.member?(seen, key) do
        {:cont, {seen, picks}}
      else
        picks = [w | picks]

        if length(picks) == 3 do
          {:halt, {seen, picks}}
        else
          {:cont, {MapSet.put(seen, key), picks}}
        end
      end
    end)
    |> elem(1)
    |> then(fn picks -> shuffle([word | picks], seed) end)
  end

  defp distractor_score(w, word, kind, target, seed) do
    score = rem(hash_seed(w.slug <> to_string(seed)), 100)

    if kind in [:listen, :picture] do
      score = if first_letter(w.word) == first_letter(target), do: score + 120, else: score
      score + max(0, 60 - abs(String.length(w.word) - String.length(target)) * 20)
    else
      score = if w.cefr == word.cefr, do: score + 40, else: score
      if sense_pos(w) == sense_pos(word), do: score + 60, else: score
    end
  end

  defp first_letter(nil), do: nil
  defp first_letter(<<c::utf8, _::binary>>), do: c

  # 首义项中文去掉词性前缀后按顿号/逗号切第一段，作为"同义项"排除依据
  defp zh_core(%Word{} = word) do
    word
    |> sense_zh()
    |> String.split(["；", ";", "，", ","])
    |> List.first()
    |> to_string()
    |> String.trim()
  end

  defp zh_contains?(%Word{} = w, zh_core) do
    Enum.any?(w.senses, fn s -> String.contains?(s["zh"] || "", zh_core) end)
  end

  @doc "首义项中文（不含词性）。"
  def sense_zh(%Word{senses: [s | _]}), do: s["zh"] || ""
  def sense_zh(_), do: ""

  @doc "首义项词性。"
  def sense_pos(%Word{senses: [s | _]}), do: s["pos"] || ""
  def sense_pos(_), do: ""

  ## 例句挖空与判分

  @doc "在例句中定位 headword（含词形变化），返回 `%{before, hidden, after}` 或 nil。"
  def gap(sentence, word) do
    case split_highlight(sentence, word) do
      nil -> nil
      {before, hidden, rest} -> %{before: before, hidden: hidden, after: rest}
    end
  end

  @doc "例句中 headword 高亮切分：`{前文, 命中, 后文}` 或 nil。"
  def split_highlight(sentence, word) do
    pattern = headword_pattern(word)

    case Regex.run(pattern, sentence, return: :index) do
      [{start, len} | _] ->
        {String.slice(sentence, 0, start), String.slice(sentence, start, len),
         String.slice(sentence, (start + len)..-1//1)}

      _ ->
        nil
    end
  end

  @doc "headword 匹配正则（含不规则变形表与常见词尾变化），移植自词光 text.ts。"
  def headword_pattern(word) do
    w = word |> String.trim() |> String.downcase()

    cond do
      Regex.match?(~r/\s/, w) ->
        inner = w |> String.split(~r/\s+/) |> Enum.map(&Regex.escape/1) |> Enum.join("\\s+")
        Regex.compile!("(?<![A-Za-z])(#{inner})(?![A-Za-z])", "i")

      Map.has_key?(@irregular, w) ->
        alts = [w | Map.fetch!(@irregular, w)] |> Enum.map(&Regex.escape/1) |> Enum.join("|")
        Regex.compile!("(?<![A-Za-z])((?:#{alts})[a-z]{0,3})(?![A-Za-z])", "i")

      true ->
        stem =
          if String.length(w) > 3 and Regex.match?(~r/[^aeiou]y$|e$/, w) do
            String.slice(w, 0..-2//1)
          else
            w
          end

        double =
          if Regex.match?(~r/[^aeiou][aeiou][bdgmnprt]$/, w) do
            "#{Regex.escape(String.last(w))}?"
          else
            ""
          end

        Regex.compile!("(?<![A-Za-z])(#{Regex.escape(stem)}#{double}[a-z]{0,4})(?![A-Za-z])", "i")
    end
  end

  @doc """
  判分（照词光 gradeFor）：错→1 遗忘；用提示→2 困难；
  慢（拼写>20s，其他>9s）→2 困难；拼写且<6s→4 轻松；其余→3 良好。
  """
  def grade_for(_kind, false, _ms, _hinted), do: 1
  def grade_for(_kind, true, _ms, true), do: 2

  def grade_for(kind, true, ms, false) do
    slow = if kind == :spell, do: 20_000, else: 9_000
    fast = if kind == :spell, do: 6_000, else: 2_500

    cond do
      ms > slow -> 2
      ms < fast and kind == :spell -> 4
      true -> 3
    end
  end

  @doc "会话成绩：`%{total, correct, accuracy}`。graded 为 `%{slug => grade}`。"
  def session_stats(graded) when is_map(graded) do
    grades = Map.values(graded)
    correct = Enum.count(grades, &(&1 != 1))
    total = length(grades)

    %{
      total: total,
      correct: correct,
      accuracy: if(total > 0, do: round(correct / total * 100), else: 0)
    }
  end

  ## 文本工具

  @doc "拼写比较规范化：NFKC、统一撇号/破折号、折叠空白、小写。"
  def normalize(s) do
    s
    |> String.normalize(:nfkc)
    |> String.replace(~r/[’‘]/u, "'")
    |> String.replace(~r/[‐‑–—]/u, "-")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
    |> String.downcase()
  end

  @doc "搭配串拆分：`\"english｜中文\"` → `%{en, zh}`。"
  def split_pair(s) do
    case String.split(s, ~r/[｜|]/u, parts: 2) do
      [en, zh] -> %{en: String.trim(en), zh: String.trim(zh)}
      [en] -> %{en: String.trim(en), zh: ""}
    end
  end

  ## 确定性哈希与洗牌（移植自词光 text.ts 的 FNV-1a / LCG）

  @doc "FNV-1a 32 位哈希（与词光 hashSeed 同参数）。"
  def hash_seed(s) do
    s
    |> String.to_charlist()
    |> Enum.reduce(2_166_136_261, fn c, h -> imul(bxor(h, c), 16_777_619) end)
  end

  @doc "线性同余洗牌（与词光 shuffle 同参数），相同 seed 结果一致。"
  def shuffle(list, seed) do
    arr = List.to_tuple(list)
    n = tuple_size(arr)
    x0 = if seed == 0, do: 1, else: seed

    {arr, _x} =
      Enum.reduce((n - 1)..1//-1, {arr, x0}, fn i, {arr, x} ->
        x = lcg(x)
        j = rem(x, i + 1)
        {tuple_swap(arr, i, j), x}
      end)

    Tuple.to_list(arr)
  end

  defp lcg(x), do: imul(1_664_525, x) + 1_013_904_223 &&& 0xFFFFFFFF

  defp imul(a, b), do: a * b &&& 0xFFFFFFFF

  defp tuple_swap(arr, i, j) do
    a = elem(arr, i)
    b = elem(arr, j)
    arr |> put_elem(i, b) |> put_elem(j, a)
  end
end
