defmodule EduBase.Repo.Migrations.AddFsrsToUserItemMemories do
  use Ecto.Migration

  def change do
    alter table(:user_item_memories) do
      add :stability, :float, null: false, default: 0.0
      add :difficulty, :float, null: false, default: 0.0
    end

    # 已复习过的卡片从 SM-2 参数近似回填 FSRS 状态：
    # 稳定度取原间隔天数；难度由 ease_factor 线性映射（EF1.3→D9，EF3.5→D1）。
    # 未复习过的新卡保持 0/0，走 FSRS 初始化路径。
    execute("""
    UPDATE user_item_memories
    SET stability = GREATEST(interval_days, 0.1),
        difficulty = LEAST(10, GREATEST(1, 9 - (ease_factor - 1.3) * 8.0 / 2.2))
    WHERE last_reviewed_at IS NOT NULL
    """)
  end
end
