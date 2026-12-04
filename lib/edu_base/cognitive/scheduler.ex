defmodule EduBase.Cognitive.Scheduler do
  @moduledoc """
  间隔重复调度（FSRS-6，纯函数，公式与默认参数对照 ts-fsrs@5.4.2）。

  评级约定：1 遗忘（Again）/ 2 困难（Hard）/ 3 良好（Good）/ 4 轻松（Easy）。

  `next/3` 输入当前记忆状态、本次评级与当前时间，输出新的记忆参数。
  记忆状态以 FSRS 的稳定度 `stability`（R=90% 时的间隔天数）与
  难度 `difficulty`（1~10）为核心；`interval_days` 是派生的整数天数。

  简化（本应用是天级复习流）：不启用当日学习步（1m/10m）与 fuzz，
  间隔取 `max(1, round(S × modifier))` 天；`request_retention = 0.9`
  （此时 modifier = 1.0），最大间隔 36500 天。
  """

  # FSRS-6 默认参数 w0..w20（ts-fsrs generatorParameters 默认值）
  @w [
    0.212,
    1.2931,
    2.3065,
    8.2956,
    6.4133,
    0.8334,
    3.0194,
    0.001,
    1.8722,
    0.1666,
    0.796,
    1.4835,
    0.0614,
    0.2629,
    1.6483,
    0.6014,
    1.8729,
    0.5425,
    0.0912,
    0.0658,
    0.1542
  ]

  @request_retention 0.9
  @s_min 0.001
  @s_max 36500
  @maximum_interval 36500

  @doc """
  计算下一次复习参数。`memory` 为包含 `reps`、`lapses`、`stability`、
  `difficulty`、`last_reviewed_at` 等的 map 或 struct（新卡 stability/
  difficulty 均为 0 或 nil）。
  """
  def next(memory, rating, %DateTime{} = now) when rating in 1..4 do
    d = Map.get(memory, :difficulty) || 0.0
    s = Map.get(memory, :stability) || 0.0
    new? = d == 0 and s == 0

    elapsed_days = elapsed_days(memory, now)

    {new_d, new_s, retrievability} =
      if new? do
        {clamp(init_difficulty(rating), 1, 10), init_stability(rating), 1.0}
      else
        r = forgetting_curve(elapsed_days, s)

        new_s =
          case rating do
            1 -> min(next_forget_stability(d, s, r), s)
            _ -> next_recall_stability(d, s, r, rating)
          end

        {next_difficulty(d, rating), new_s, r}
      end

    interval = next_interval(new_s)

    {new_reps, new_lapses} =
      if rating == 1 do
        {0, memory.lapses + 1}
      else
        {memory.reps + 1, memory.lapses}
      end

    consecutive_failures =
      if rating == 1, do: Map.get(memory, :consecutive_failures, 0) + 1, else: 0

    %{
      reps: new_reps,
      interval_days: interval,
      lapses: new_lapses,
      consecutive_failures: consecutive_failures,
      stability: new_s,
      difficulty: new_d,
      last_reviewed_at: now,
      next_review_at: DateTime.add(now, interval * 86400, :second),
      retrievability: retrievability,
      micro_score: min(100, new_reps * 15 + rating * 5)
    }
  end

  @doc "当前记忆的可回忆概率 R(t)。新卡或未复习过返回 1.0。"
  def retrievability(memory, now \\ DateTime.utc_now())

  def retrievability(%{last_reviewed_at: nil}, _now), do: 1.0

  def retrievability(memory, now) do
    stability = Map.get(memory, :stability) || 0.0

    if stability <= 0 do
      1.0
    else
      elapsed_days = max(DateTime.diff(now, memory.last_reviewed_at, :second) / 86400, 0)
      forgetting_curve(elapsed_days, stability)
    end
  end

  @doc "FSRS 幂次遗忘曲线：R(t,S) = (1 + FACTOR × t/S)^DECAY。"
  def forgetting_curve(elapsed_days, stability) do
    {decay, factor} = decay_factor()
    :math.pow(1 + factor * elapsed_days / stability, decay)
  end

  ## FSRS-6 核心公式（与 ts-fsrs 对应函数同名）

  @doc false
  def init_stability(g), do: max(Enum.at(@w, g - 1), 0.1)

  @doc false
  def init_difficulty(g) do
    w4 = Enum.at(@w, 4)
    w5 = Enum.at(@w, 5)
    w4 - :math.exp((g - 1) * w5) + 1
  end

  @doc false
  def next_difficulty(d, g) do
    w6 = Enum.at(@w, 6)
    w7 = Enum.at(@w, 7)
    delta_d = -w6 * (g - 3)
    next_d = d + delta_d * (10 - d) / 9
    clamp(w7 * init_difficulty(4) + (1 - w7) * next_d, 1, 10)
  end

  @doc false
  def next_recall_stability(d, s, r, g) do
    w8 = Enum.at(@w, 8)
    w9 = Enum.at(@w, 9)
    w10 = Enum.at(@w, 10)
    hard_penalty = if g == 2, do: Enum.at(@w, 15), else: 1
    easy_bonus = if g == 4, do: Enum.at(@w, 16), else: 1

    clamp(
      s *
        (1 +
           :math.exp(w8) * (11 - d) * :math.pow(s, -w9) *
             (:math.exp((1 - r) * w10) - 1) * hard_penalty * easy_bonus),
      @s_min,
      @s_max
    )
  end

  @doc false
  def next_forget_stability(d, s, r) do
    w11 = Enum.at(@w, 11)
    w12 = Enum.at(@w, 12)
    w13 = Enum.at(@w, 13)
    w14 = Enum.at(@w, 14)

    clamp(
      w11 * :math.pow(d, -w12) * (:math.pow(s + 1, w13) - 1) * :math.exp((1 - r) * w14),
      @s_min,
      @s_max
    )
  end

  @doc false
  def next_interval(s) do
    min(max(1, round(s * interval_modifier())), @maximum_interval)
  end

  # I(r,s) = (r^(1/DECAY) - 1) / FACTOR；retention=0.9 时 modifier = 1.0
  defp interval_modifier do
    {decay, factor} = decay_factor()
    (:math.pow(@request_retention, 1 / decay) - 1) / factor
  end

  # decay = -w20；factor = e^(ln(0.9)/decay) - 1
  defp decay_factor do
    decay = -Enum.at(@w, 20)
    factor = :math.exp(1 / decay * :math.log(0.9)) - 1
    {decay, factor}
  end

  # ts-fsrs 的 dateDiffInDays：UTC 日历日差
  defp elapsed_days(%{last_reviewed_at: nil}, _now), do: 0

  defp elapsed_days(memory, now) do
    last = memory.last_reviewed_at
    max(Date.diff(DateTime.to_date(now), DateTime.to_date(last)), 0)
  end

  defp clamp(value, min, max), do: min(max(value, min), max)
end
