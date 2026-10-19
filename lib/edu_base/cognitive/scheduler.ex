defmodule EduBase.Cognitive.Scheduler do
  @moduledoc """
  间隔重复调度（SM-2 变体，纯函数）。

  `next/3` 输入当前记忆状态、本次评级（1 遗忘 ~ 4 轻松）与当前时间，
  输出新的记忆参数。连续答错（rating=1）打回第 1 天并记一次 lapse。
  """

  @doc """
  计算下一次复习参数。`memory` 为包含 `reps`、`interval_days`、
  `ease_factor`、`lapses`、`last_reviewed_at` 的 map 或 struct。
  """
  def next(memory, rating, %DateTime{} = now) when rating in 1..4 do
    # 映射到 SM-2 的 q（2~5）：轻松提升难度因子，良好不变，困难降低
    q = rating + 1

    new_ef =
      max(1.3, memory.ease_factor + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))

    {new_reps, new_interval, new_lapses} =
      if rating == 1 do
        {0, 1, memory.lapses + 1}
      else
        reps = memory.reps + 1

        interval =
          case reps do
            1 -> 1
            2 -> 3
            3 -> 6
            _ -> round(memory.interval_days * new_ef)
          end

        {reps, interval, memory.lapses}
      end

    consecutive_failures =
      if rating == 1, do: Map.get(memory, :consecutive_failures, 0) + 1, else: 0

    %{
      reps: new_reps,
      interval_days: new_interval,
      ease_factor: Float.round(new_ef, 2),
      lapses: new_lapses,
      consecutive_failures: consecutive_failures,
      last_reviewed_at: now,
      next_review_at: DateTime.add(now, new_interval * 86400, :second),
      retrievability: retrievability(memory, now),
      micro_score: min(100, new_reps * 15 + rating * 5)
    }
  end

  # 即时记忆留存率 R = exp(-Δt/S)，S 取当前间隔（首次复习前视为 1 天）
  defp retrievability(%{last_reviewed_at: nil}, _now), do: 1.0

  defp retrievability(memory, now) do
    elapsed_days = max(DateTime.diff(now, memory.last_reviewed_at, :second) / 86400, 0)
    stability = max(memory.interval_days, 1)

    :math.exp(-elapsed_days / stability) |> Float.round(3)
  end
end
