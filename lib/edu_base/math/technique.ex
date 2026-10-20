defmodule EduBase.Math.Technique do
  @moduledoc """
  数学解题技巧（融会贯通项目数据）：名师口诀 / 解题步骤 / 前置依赖 / 动画类型 / 分层题库。

  `code` 是原始数据中的技巧 id（如 "count"、"chicken"），同时用作知识图谱节点编码。
  `has_qgen` 标记是否有参数化出题器（前端 JS 动态出题）；没有时练习页用静态题库 `questions`。
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "math_techniques" do
    field :code, :string
    field :stage, :string
    field :grade, :string
    field :name, :string
    field :summary, :string
    field :kou, :string
    field :steps, {:array, :string}, default: []
    field :questions, {:array, :map}, default: []
    field :anim, :string
    field :has_qgen, :boolean, default: false
    field :position, :integer, default: 0

    timestamps(type: :utc_datetime)
  end

  def changeset(technique, attrs) do
    technique
    |> cast(attrs, [
      :code,
      :stage,
      :grade,
      :name,
      :summary,
      :kou,
      :steps,
      :questions,
      :anim,
      :has_qgen,
      :position
    ])
    |> validate_required([:code, :stage, :grade, :name])
    |> unique_constraint(:code)
  end
end
