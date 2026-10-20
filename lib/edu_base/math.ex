defmodule EduBase.Math do
  @moduledoc """
  数学技巧学习（融会贯通）：技巧库查询、学习路径与解锁规则。

  解锁规则沿用原项目（js/app.js 的 effPrereq）：
  一年级至八年级——年级内按编写顺序逐技巧解锁（首个为入口）；
  九年级起（含「大学先修」等扩展年级）——全部独立入口，无前置。
  匿名用户无法记录掌握度，视为全部解锁。
  """

  import Ecto.Query

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Knowledge.{ConceptMastery, Node}
  alias EduBase.Math.Technique

  @doc "按 position 排序的全部技巧（含学段/年级分组用）。"
  def list_techniques do
    Repo.all(from t in Technique, order_by: t.position)
  end

  def get_technique_by_code!(code), do: Repo.get_by!(Technique, code: code)

  @doc "按学段分组、组内按 position 排序的技巧列表。"
  def techniques_by_stage do
    techniques = list_techniques()

    techniques
    |> Enum.group_by(& &1.stage)
    |> Enum.sort_by(fn {stage, _list} ->
      techniques |> Enum.find(&(&1.stage == stage)) |> Map.get(:position)
    end)
    |> Enum.map(fn {stage, list} -> {stage, list} end)
  end

  @grade_numbers %{
    "一" => 1,
    "二" => 2,
    "三" => 3,
    "四" => 4,
    "五" => 5,
    "六" => 6,
    "七" => 7,
    "八" => 8,
    "九" => 9,
    "十" => 10,
    "十一" => 11,
    "十二" => 12
  }

  @doc "「六年级+」→ 6；「大学先修」等无法解析的年级 → 99（视为高年级，全部开放）。"
  def grade_number(grade) do
    case Regex.run(~r/^(十[一二]?|[一二三四五六七八九])年级/u, grade || "") do
      [_, num] -> Map.fetch!(@grade_numbers, num)
      _ -> 99
    end
  end

  @doc """
  每个技巧的生效前置（%{code => prereq_code | nil}）。
  低年级按「同学段同一年级、按 position 排序的上一个技巧」；九年级起无前置。
  """
  def unlock_plan(techniques \\ list_techniques()) do
    by_grade = Enum.group_by(techniques, & &1.grade)

    Map.new(techniques, fn t ->
      prereq =
        if grade_number(t.grade) >= 9 do
          nil
        else
          same_grade = by_grade[t.grade]
          index = Enum.find_index(same_grade, &(&1.id == t.id))

          if index && index > 0 do
            Enum.at(same_grade, index - 1).code
          end
        end

      {t.code, prereq}
    end)
  end

  @doc "当前用户全部数学技巧的掌握状态：%{code => state}（unlearned/struggling/learning/mastered）。"
  def mastery_states(nil), do: %{}

  def mastery_states(%User{} = user) do
    Repo.all(
      from m in ConceptMastery,
        join: n in Node,
        on: m.knowledge_node_id == n.id,
        where: m.user_id == ^user.id and n.subject == "math",
        select: {n.code, m.state}
    )
    |> Map.new()
  end

  @doc """
  学习路径：按学段 → 年级分组的技巧卡片数据，带解锁/掌握状态。

  返回
      %{stages: [%{stage, grades: [%{grade, entries: [%{technique, prereq, prereq_name, status}]}]}],
        stats: %{total, mastered, learning, locked}}
  """
  def path(user) do
    techniques = list_techniques()
    prereqs = unlock_plan(techniques)
    states = mastery_states(user)
    anonymous? = is_nil(user)
    name_by_code = Map.new(techniques, &{&1.code, &1.name})

    entries =
      Enum.map(techniques, fn t ->
        prereq = prereqs[t.code]
        unlocked? = anonymous? or is_nil(prereq) or states[prereq] == "mastered"

        status =
          cond do
            states[t.code] == "mastered" -> :mastered
            unlocked? -> :learning
            true -> :locked
          end

        %{
          technique: t,
          prereq: prereq,
          prereq_name: prereq && name_by_code[prereq],
          status: status
        }
      end)

    stage_order = techniques |> Enum.map(& &1.stage) |> Enum.uniq()

    stages =
      for stage <- stage_order do
        stage_entries = Enum.filter(entries, &(&1.technique.stage == stage))
        grade_order = stage_entries |> Enum.map(& &1.technique.grade) |> Enum.uniq()

        grades =
          for grade <- grade_order do
            %{grade: grade, entries: Enum.filter(stage_entries, &(&1.technique.grade == grade))}
          end

        %{stage: stage, grades: grades}
      end

    stats = %{
      total: length(entries),
      mastered: Enum.count(entries, &(&1.status == :mastered)),
      learning: Enum.count(entries, &(&1.status == :learning)),
      locked: Enum.count(entries, &(&1.status == :locked))
    }

    %{stages: stages, stats: stats}
  end

  ## 薄弱点与通关

  alias EduBase.Knowledge
  alias EduBase.Math.WeakPoint

  @doc """
  记录一次作答对薄弱点的影响（对齐原项目 weak 机制）：

  - 答错：fails +1，passes 清零，置为未消除
  - 答对（自由练习）：passes +1，连对 2 次才消除
  - 答对（通关测试）：一次即消除
  """
  def record_weak_result(%User{} = user, %Technique{} = technique, correct?, mode) do
    now = DateTime.utc_now() |> DateTime.truncate(:second)

    weak =
      Repo.get_by(WeakPoint, user_id: user.id, technique_id: technique.id) ||
        %WeakPoint{user_id: user.id, technique_id: technique.id}

    attrs =
      if correct? do
        passes = weak.passes + 1
        cleared = if mode == "gate", do: true, else: passes >= 2
        %{fails: 0, passes: passes, cleared: cleared, last_attempt_at: now}
      else
        %{fails: weak.fails + 1, passes: 0, cleared: false, last_attempt_at: now}
      end

    weak
    |> WeakPoint.changeset(attrs)
    |> Repo.insert_or_update(
      on_conflict: {:replace, [:fails, :passes, :cleared, :last_attempt_at, :updated_at]},
      conflict_target: [:user_id, :technique_id]
    )
  end

  @doc "某技巧当前未清零的薄弱点（0 或 1 条）。"
  def weak_count(nil, _technique), do: 0

  def weak_count(%User{} = user, %Technique{} = technique) do
    Repo.one(
      from w in WeakPoint,
        where: w.user_id == ^user.id and w.technique_id == ^technique.id and not w.cleared,
        select: count(w.id)
    )
  end

  @doc "当前用户全部未清零的薄弱点（复习页用），按最近答错时间倒序。"
  def list_weak_points(%User{} = user) do
    Repo.all(
      from w in WeakPoint,
        join: t in Technique,
        on: w.technique_id == t.id,
        where: w.user_id == ^user.id and not w.cleared,
        order_by: [desc: w.last_attempt_at],
        select: %{weak_point: w, technique: t}
    )
  end

  @doc """
  通关判定：正确率 ≥ 80% 且本技巧薄弱点已清零。
  通过则把对应知识点掌握状态置为 mastered（解锁顺序链上的下一技巧）。
  返回 {:pass, next_technique | nil} / {:fail, weak_remaining}。
  """
  def gate_result(user, technique, correct, total) do
    weak_remaining = if user, do: weak_count(user, technique), else: 0
    pass? = total > 0 and correct >= ceil(total * 0.8) and weak_remaining == 0

    if pass? and user do
      mark_mastered(user, technique)

      next =
        list_techniques()
        |> unlock_plan()
        |> Enum.find_value(fn {code, prereq} -> prereq == technique.code && code end)
        |> then(fn
          nil -> nil
          code -> Repo.get_by(Technique, code: code)
        end)

      {:pass, next}
    else
      if pass?, do: {:pass, nil}, else: {:fail, weak_remaining}
    end
  end

  defp mark_mastered(%User{} = user, %Technique{} = technique) do
    case Knowledge.get_node("math", technique.code) do
      nil ->
        :ok

      %Node{} = node ->
        now = DateTime.utc_now() |> DateTime.truncate(:second)

        %ConceptMastery{}
        |> ConceptMastery.changeset(%{
          user_id: user.id,
          knowledge_node_id: node.id,
          mastery_score: 100.0,
          confidence_level: 1.0,
          state: "mastered",
          last_evaluated_at: now
        })
        |> Repo.insert(
          on_conflict:
            {:replace,
             [:mastery_score, :confidence_level, :state, :last_evaluated_at, :updated_at]},
          conflict_target: [:user_id, :knowledge_node_id]
        )

        :ok
    end
  end

  ## 管理端 CRUD

  def change_technique(%Technique{} = technique, attrs \\ %{}) do
    Technique.changeset(technique, attrs)
  end

  @doc "新建技巧并同步知识图谱节点（node + item_link），与导入器行为一致。"
  def create_technique(attrs) do
    %Technique{}
    |> Technique.changeset(attrs)
    |> Repo.insert()
    |> case do
      {:ok, technique} ->
        sync_knowledge_node(technique)
        {:ok, technique}

      error ->
        error
    end
  end

  @doc "更新技巧并同步知识图谱节点。code 不变更（code 是学习项/出题器的关联键）。"
  def update_technique(%Technique{} = technique, attrs) do
    technique
    |> Technique.changeset(attrs)
    |> Repo.update()
    |> case do
      {:ok, technique} ->
        sync_knowledge_node(technique)
        {:ok, technique}

      error ->
        error
    end
  end

  @doc "删除技巧及其知识图谱节点（先修边、挂载、掌握度经外键级联删除）。"
  def delete_technique(%Technique{} = technique) do
    with {:ok, _} <- Repo.delete(technique) do
      case Knowledge.get_node("math", technique.code) do
        nil -> :ok
        %Node{} = node -> Knowledge.delete_node(node)
      end

      {:ok, technique}
    end
  end

  defp sync_knowledge_node(%Technique{} = technique) do
    {:ok, node} =
      Knowledge.upsert_node(%{
        subject: "math",
        stage: "#{technique.stage}·#{technique.grade}",
        code: technique.code,
        name: technique.name,
        summary: technique.summary,
        bloom_level: "apply"
      })

    {:ok, _link} = Knowledge.upsert_link(node, "math_technique", technique.code)
    :ok
  end
end
