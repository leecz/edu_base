defmodule EduBase.Knowledge.ConceptMastery do
  @moduledoc """
  用户对某知识点的宏观掌握度（由其下挂载学习项的微观记忆聚合而来）。

  `mastery_score` 是最近一次刷新时的计算结果；页面临近展示时会用
  R(t) 即时衰减重算，因此长期不复习的节点会自然「掉色」。
  """
  use Ecto.Schema
  import Ecto.Changeset

  @states ~w(unlearned struggling learning mastered)

  schema "user_concept_masteries" do
    field :mastery_score, :float, default: 0.0
    field :confidence_level, :float, default: 0.1
    field :state, :string, default: "unlearned"
    field :total_attempts, :integer, default: 0
    field :success_attempts, :integer, default: 0
    field :last_evaluated_at, :utc_datetime
    field :identified_gap, :boolean, default: false

    belongs_to :user, EduBase.Accounts.User
    belongs_to :knowledge_node, EduBase.Knowledge.Node

    timestamps(type: :utc_datetime)
  end

  def changeset(mastery, attrs) do
    mastery
    |> cast(attrs, [
      :user_id,
      :knowledge_node_id,
      :mastery_score,
      :confidence_level,
      :state,
      :total_attempts,
      :success_attempts,
      :last_evaluated_at,
      :identified_gap
    ])
    |> validate_required([:user_id, :knowledge_node_id])
    |> validate_inclusion(:state, @states)
    |> unique_constraint([:user_id, :knowledge_node_id])
  end

  @doc "由得分与证据量（作答次数 + 复习次数）推导四态。"
  def state_of(0, _score), do: "unlearned"
  def state_of(_attempts, score) when score < 40, do: "struggling"
  def state_of(_attempts, score) when score < 80, do: "learning"
  def state_of(_attempts, _score), do: "mastered"
end
