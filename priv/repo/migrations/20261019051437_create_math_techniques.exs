defmodule EduBase.Repo.Migrations.CreateMathTechniques do
  use Ecto.Migration

  def change do
    create table(:math_techniques) do
      add :code, :string, null: false
      add :stage, :string, null: false
      add :grade, :string, null: false
      add :name, :string, null: false
      add :summary, :string
      add :kou, :string
      add :steps, {:array, :string}, null: false, default: []
      add :questions, {:array, :map}, null: false, default: []
      add :anim, :string
      add :has_qgen, :boolean, null: false, default: false
      add :position, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:math_techniques, [:code])
    create index(:math_techniques, [:stage, :position])
  end
end
