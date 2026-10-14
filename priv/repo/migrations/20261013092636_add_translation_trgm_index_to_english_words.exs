defmodule EduBase.Repo.Migrations.AddTranslationTrgmIndexToEnglishWords do
  use Ecto.Migration

  def change do
    # 中查英：按中文释义（translation）做子串搜索时由三元组索引加速
    create index(:english_words, ["translation gin_trgm_ops"],
             using: :gin,
             name: :english_words_translation_trgm_index
           )
  end
end
