defmodule EduBase.Knowledge do
  @moduledoc """
  知识图谱层：知识点节点、拓扑边、学习项挂载（Q-Matrix）与掌握度画像。

  掌握度聚合公式（设计文档 §四.2）：

      Mastery(K) = Σ(MicroScore_i × Weight_i,K × R_i(t)) / Σ Weight_i,K

  其中 R_i(t) = exp(-Δt/S_i) 为即时记忆留存率——长期不复习的节点
  掌握度会自然衰减（「掉色」）。
  """
  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Accounts.User
  alias EduBase.Learning.Item
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Study.Attempt
  alias EduBase.Knowledge.{Node, Edge, ItemLink, ConceptMastery}

  ## 节点与边（seed / 内容运营）

  @doc "按 (subject, code) 找到或创建知识点，并刷新概要。"
  def upsert_node(attrs) do
    %Node{}
    |> Node.changeset(attrs)
    |> Repo.insert(
      on_conflict:
        {:replace, [:name, :summary, :stage, :bloom_level, :common_misconceptions, :updated_at]},
      conflict_target: [:subject, :code],
      returning: true
    )
  end

  def get_node(subject, code), do: Repo.get_by(Node, subject: subject, code: code)

  @doc "建立知识点拓扑边（重复调用幂等）。"
  def upsert_edge(%Node{} = source, %Node{} = target, relation_type, weight \\ 1.0) do
    %Edge{}
    |> Edge.changeset(%{
      source_node_id: source.id,
      target_node_id: target.id,
      relation_type: relation_type,
      weight: weight
    })
    |> Repo.insert(
      on_conflict: {:replace, [:weight, :updated_at]},
      conflict_target: [:source_node_id, :target_node_id, :relation_type],
      returning: true
    )
  end

  @doc "把学习项挂载到知识点（重复调用幂等）。"
  def upsert_link(%Node{} = node, item_type, item_ref_key, role \\ "primary", weight \\ 1.0) do
    %ItemLink{}
    |> ItemLink.changeset(%{
      knowledge_node_id: node.id,
      item_type: item_type,
      item_ref_key: item_ref_key,
      role: role,
      weight: weight
    })
    |> Repo.insert(
      on_conflict: {:replace, [:role, :weight, :updated_at]},
      conflict_target: [:knowledge_node_id, :item_type, :item_ref_key],
      returning: true
    )
  end

  @doc "某学习项挂载的全部知识点。"
  def nodes_for_item(item_type, item_ref_key) do
    Repo.all(
      from l in ItemLink,
        join: n in Node,
        on: n.id == l.knowledge_node_id,
        where: l.item_type == ^item_type and l.item_ref_key == ^item_ref_key,
        select: n
    )
  end

  ## 认知断层诊断

  @gap_threshold 60

  @doc """
  连续失败回溯（设计文档 §四.3）：该学习项连续两次评为「遗忘」时，
  沿 `prerequisite_of` 边回溯其挂载知识点的先修节点；先修节点掌握度
  低于 #{60} 分即认定为「基础断层」，标记 `identified_gap` 并返回
  （含先修节点的挂载，供自适应插卡）。无断层返回 `[]`。
  """
  def detect_gaps(%User{} = user, %Item{} = item) do
    if consecutive_failures?(user, item) do
      now = DateTime.utc_now()

      node_ids =
        Repo.all(
          from l in ItemLink,
            where: l.item_type == ^item.type and l.item_ref_key == ^item.ref_key,
            select: l.knowledge_node_id
        )

      prereq_nodes =
        if node_ids == [] do
          []
        else
          Repo.all(
            from e in Edge,
              join: n in Node,
              on: n.id == e.source_node_id,
              where: e.target_node_id in ^node_ids and e.relation_type == "prerequisite_of",
              select: n
          )
          |> Enum.uniq_by(& &1.id)
        end

      prereq_nodes
      |> Enum.map(fn node ->
        node_links =
          Repo.all(
            from l in ItemLink,
              where: l.knowledge_node_id == ^node.id,
              preload: [:knowledge_node]
          )

        mastery =
          compute_mastery(
            node_links,
            user_memories_map(user, node_links),
            user_attempts_map(user, node_links),
            now
          )

        %{node: node, links: node_links, mastery: mastery}
      end)
      |> Enum.filter(fn %{mastery: mastery} -> mastery.score < @gap_threshold end)
      |> Enum.map(fn gap ->
        mark_gap(user, gap)
        %{node: gap.node, score: gap.mastery.score, links: gap.links}
      end)
    else
      []
    end
  end

  @doc "当前用户的全部断层预警（已标记 identified_gap 的知识点）。"
  def identified_gaps(%User{} = user) do
    Repo.all(
      from m in ConceptMastery,
        join: n in Node,
        on: n.id == m.knowledge_node_id,
        where: m.user_id == ^user.id and m.identified_gap == true,
        order_by: [asc: m.mastery_score],
        select: %{node: n, score: m.mastery_score}
    )
  end

  defp consecutive_failures?(user, item) do
    memory_failures =
      case Repo.get_by(ItemMemory, user_id: user.id, learning_item_id: item.id) do
        nil -> false
        memory -> memory.consecutive_failures >= 2
      end

    memory_failures or recent_attempt_failures?(user, item)
  end

  # 默写路径：最近两次作答都评为「遗忘」
  defp recent_attempt_failures?(user, item) do
    ratings =
      Repo.all(
        from a in Attempt,
          where: a.user_id == ^user.id and a.learning_item_id == ^item.id,
          order_by: [desc: a.id],
          limit: 2,
          select: a.rating
      )

    ratings == [1, 1]
  end

  defp mark_gap(user, %{node: node, mastery: mastery}) do
    %ConceptMastery{}
    |> ConceptMastery.changeset(%{
      user_id: user.id,
      knowledge_node_id: node.id,
      mastery_score: mastery.score,
      confidence_level: mastery.confidence,
      state: mastery.state,
      total_attempts: mastery.total_attempts,
      success_attempts: mastery.success_attempts,
      last_evaluated_at: DateTime.utc_now(),
      identified_gap: true
    })
    |> Repo.insert(
      on_conflict:
        {:replace,
         [
           :mastery_score,
           :confidence_level,
           :state,
           :total_attempts,
           :success_attempts,
           :last_evaluated_at,
           :identified_gap,
           :updated_at
         ]},
      conflict_target: [:user_id, :knowledge_node_id]
    )
  end

  ## 管理端

  @doc "全部知识点（可按学科过滤），附挂载数与先修边数。"
  def list_nodes_with_stats(subject \\ nil) do
    base = from n in Node, order_by: [asc: n.subject, asc: n.id]
    query = if subject, do: where(base, [n], n.subject == ^subject), else: base
    nodes = Repo.all(query)

    link_counts =
      Repo.all(
        from l in ItemLink,
          group_by: l.knowledge_node_id,
          select: {l.knowledge_node_id, count(l.id)}
      )
      |> Map.new()

    edge_counts =
      Repo.all(
        from e in Edge,
          group_by: [e.source_node_id, e.target_node_id],
          select: {[e.source_node_id, e.target_node_id], count(e.id)}
      )
      |> Enum.reduce(%{}, fn {[source, target], count}, acc ->
        acc
        |> Map.update(source, count, &(&1 + count))
        |> Map.update(target, count, &(&1 + count))
      end)

    Enum.map(nodes, fn node ->
      %{
        node: node,
        links: Map.get(link_counts, node.id, 0),
        edges: Map.get(edge_counts, node.id, 0)
      }
    end)
  end

  @doc "节点详情：预加载双向先修边（含对端节点）与学习项挂载。"
  def get_node!(id) do
    Repo.one!(
      from n in Node,
        where: n.id == ^id,
        preload: [
          :item_links,
          incoming_edges: [:source_node],
          outgoing_edges: [:target_node]
        ]
    )
  end

  def create_node(attrs) do
    %Node{} |> Node.changeset(attrs) |> Repo.insert()
  end

  def update_node(%Node{} = node, attrs) do
    node |> Node.changeset(attrs) |> Repo.update()
  end

  def delete_node(%Node{} = node), do: Repo.delete(node)

  def delete_edge(%Edge{} = edge), do: Repo.delete(edge)

  def delete_link(%ItemLink{} = link), do: Repo.delete(link)

  @doc "某学科下全部节点（供下拉选择，按名称排序）。"
  def list_subject_nodes(subject) do
    Repo.all(from n in Node, where: n.subject == ^subject, order_by: [asc: n.name])
  end

  ## 掌握度画像

  @doc """
  全部知识点的当前掌握度（实时计算，含 R(t) 衰减）。

  返回 `[%{node, score, confidence, state, total_attempts, success_attempts}]`，
  按 subject、节点 id 排序。未产生过任何作答证据的节点 state 为 "unlearned"。
  """
  def node_masteries(%User{} = user, now \\ DateTime.utc_now()) do
    links = Repo.all(from l in ItemLink, preload: [:knowledge_node], order_by: [asc: l.id])

    memories = user_memories_map(user, links)
    attempts = user_attempts_map(user, links)

    links
    |> Enum.group_by(& &1.knowledge_node_id)
    |> Enum.map(fn {_node_id, node_links} ->
      compute_mastery(node_links, memories, attempts, now)
    end)
    |> Enum.sort_by(fn %{node: node} -> {node.subject, node.id} end)
  end

  @doc """
  重算并落库某学习项挂载的全部知识点的掌握度。
  在作答（Study.record_attempt）或复习（Cognitive.record_review）后调用。
  """
  def refresh_masteries_for_item(%User{} = user, item_type, item_ref_key) do
    links =
      Repo.all(
        from l in ItemLink,
          where: l.item_type == ^item_type and l.item_ref_key == ^item_ref_key,
          preload: [:knowledge_node]
      )

    for %ItemLink{knowledge_node_id: node_id} <- links, node_id != nil do
      node_links =
        Repo.all(
          from l in ItemLink,
            where: l.knowledge_node_id == ^node_id,
            preload: [:knowledge_node]
        )

      memories = user_memories_map(user, node_links)
      attempts = user_attempts_map(user, node_links)

      %{node: node} =
        mastery = compute_mastery(node_links, memories, attempts, DateTime.utc_now())

      upsert_mastery(user, node, mastery)
    end

    :ok
  end

  defp upsert_mastery(user, node, mastery) do
    identified_gap =
      if mastery.score >= @gap_threshold do
        false
      else
        case Repo.get_by(ConceptMastery, user_id: user.id, knowledge_node_id: node.id) do
          nil -> false
          row -> row.identified_gap
        end
      end

    %ConceptMastery{}
    |> ConceptMastery.changeset(%{
      user_id: user.id,
      knowledge_node_id: node.id,
      mastery_score: mastery.score,
      confidence_level: mastery.confidence,
      state: mastery.state,
      total_attempts: mastery.total_attempts,
      success_attempts: mastery.success_attempts,
      last_evaluated_at: DateTime.utc_now(),
      identified_gap: identified_gap
    })
    |> Repo.insert(
      on_conflict:
        {:replace,
         [
           :mastery_score,
           :confidence_level,
           :state,
           :total_attempts,
           :success_attempts,
           :last_evaluated_at,
           :identified_gap,
           :updated_at
         ]},
      conflict_target: [:user_id, :knowledge_node_id],
      returning: true
    )
  end

  ## 掌握度计算

  defp compute_mastery([], _memories, _attempts, _now), do: nil

  defp compute_mastery(node_links, memories, attempts, now) do
    node = hd(node_links).knowledge_node

    {sum, weight_sum, evidence} =
      Enum.reduce(node_links, {0.0, 0.0, 0}, fn link, {sum, weight_sum, evidence} ->
        key = {link.item_type, link.item_ref_key}
        memory = Map.get(memories, key)
        attempt = Map.get(attempts, key, %{total: 0, success: 0, avg_rating: 0.0})

        # 微观分：优先用记忆调度的 micro_score；尚未加入学习但有作答记录时，
        # 用平均评级换算（1~4 → 25~100），避免「全对却零分」的误导
        micro =
          cond do
            memory && memory.micro_score > 0 -> memory.micro_score * 1.0
            attempt.total > 0 -> attempt.avg_rating * 25.0
            true -> 0.0
          end

        reps = if memory, do: memory.reps, else: 0

        {sum + micro * link.weight * retrievability(memory, now), weight_sum + link.weight,
         evidence + attempt.total + reps}
      end)

    score = if weight_sum > 0, do: Float.round(sum / weight_sum, 1), else: 0.0

    {total, success} =
      node_links
      |> Enum.map(fn link ->
        case Map.get(attempts, {link.item_type, link.item_ref_key}) do
          nil -> {0, 0}
          %{total: t, success: s} -> {t, s}
        end
      end)
      |> Enum.reduce({0, 0}, fn {t, s}, {ta, sa} -> {ta + t, sa + s} end)

    confidence = (1 - :math.exp(-evidence / 5)) |> Float.round(2)

    %{
      node: node,
      score: score,
      confidence: confidence,
      state: ConceptMastery.state_of(evidence, score),
      total_attempts: total,
      success_attempts: success
    }
  end

  # R(t) = exp(-Δt/S)，未复习过视为 1（此时 micro_score 为 0，不影响分子）
  defp retrievability(nil, _now), do: 1.0
  defp retrievability(%ItemMemory{last_reviewed_at: nil}, _now), do: 1.0

  defp retrievability(%ItemMemory{} = memory, now) do
    elapsed_days = max(DateTime.diff(now, memory.last_reviewed_at, :second) / 86400, 0)
    :math.exp(-elapsed_days / max(memory.interval_days, 1))
  end

  ## 数据加载（按挂载引用批量取用户记忆与作答统计）

  defp user_memories_map(_user, []), do: %{}

  defp user_memories_map(%User{} = user, links) do
    condition = item_ref_condition(links)

    Repo.all(
      from i in Item,
        join: m in ItemMemory,
        on: m.learning_item_id == i.id,
        where: m.user_id == ^user.id,
        where: ^condition,
        select: {{i.type, i.ref_key}, m}
    )
    |> Map.new()
  end

  defp user_attempts_map(_user, []), do: %{}

  defp user_attempts_map(%User{} = user, links) do
    condition = item_ref_condition(links)

    Repo.all(
      from i in Item,
        join: a in Attempt,
        on: a.learning_item_id == i.id,
        where: a.user_id == ^user.id,
        where: ^condition,
        group_by: [i.type, i.ref_key],
        select:
          {i.type, i.ref_key, count(a.id), count(a.id) |> filter(a.is_correct),
           type(avg(a.rating), :float)}
    )
    |> Map.new(fn {type, ref_key, total, success, avg_rating} ->
      {{type, ref_key}, %{total: total, success: success, avg_rating: avg_rating || 0.0}}
    end)
  end

  defp item_ref_condition(links) do
    links
    |> Enum.map(fn l -> dynamic([i], i.type == ^l.item_type and i.ref_key == ^l.item_ref_key) end)
    |> Enum.reduce(fn cond, acc -> dynamic([i], ^acc or ^cond) end)
  end
end
