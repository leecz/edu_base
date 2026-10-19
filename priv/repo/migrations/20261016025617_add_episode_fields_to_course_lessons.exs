defmodule EduBase.Repo.Migrations.AddEpisodeFieldsToCourseLessons do
  use Ecto.Migration

  def change do
    alter table(:course_lessons) do
      # EnglishPod 等播客课程：分类（如 Elementary / The Office）、
      # 核心对话（[{"speaker", "line"}]）、词汇表（[{"term", "pos", "definition", "level"}]）
      add :category, :string
      add :dialogue, {:array, :map}, null: false, default: []
      add :vocab, {:array, :map}, null: false, default: []
    end
  end
end
