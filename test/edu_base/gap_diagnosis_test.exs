defmodule EduBase.GapDiagnosisTest do
  @moduledoc """
  阶段 D 验收：构造先修链（一般过去时 ← 现在完成时），
  在完成时连续「遗忘」后，先修卡片自动进入复习队列并标记断层预警。
  """
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures
  import EduBase.KnowledgeFixtures

  alias EduBase.Cognitive
  alias EduBase.Knowledge
  alias EduBase.Knowledge.ConceptMastery
  alias EduBase.Study

  # 返回 %{past_node, perfect_node, perfect_item, prereq_link_key}
  defp prerequisite_chain do
    past = node_fixture(%{code: "PAST", name: "一般过去时"})
    perfect = node_fixture(%{code: "PERFECT", name: "现在完成时"})
    {:ok, _} = Knowledge.upsert_edge(past, perfect, "prerequisite_of")

    link_fixture(perfect, "nce_lesson", "900")
    link_fixture(past, "nce_lesson", "901")

    %{past: past, perfect: perfect}
  end

  defp learn(user, type, ref_key) do
    {:ok, :added} = Cognitive.toggle_item(user, type, ref_key, %{"title" => ref_key})
    Study.get_item(type, ref_key)
  end

  test "两次连续遗忘触发断层回溯并插入先修卡片" do
    user = user_fixture()
    %{past: past} = prerequisite_chain()

    item = learn(user, "nce_lesson", "900")

    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)
    {:ok, _m, gaps} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)

    assert [%{node: node, cards: cards}] = gaps
    assert node.id == past.id
    assert [%{item: card_item, memory: card_memory, gap: true}] = cards
    assert card_item.ref_key == "901"
    # 先修卡片立即到期
    assert DateTime.compare(card_memory.next_review_at, DateTime.utc_now()) != :gt

    # 先修知识点被标记断层
    mastery = Repo.get_by!(ConceptMastery, user_id: user.id, knowledge_node_id: past.id)
    assert mastery.identified_gap
    assert [%{node: %{id: id}}] = Knowledge.identified_gaps(user)
    assert id == past.id
  end

  test "非连续失败不触发回溯" do
    user = user_fixture()
    prerequisite_chain()

    item = learn(user, "nce_lesson", "900")

    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)
    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(3)
    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)

    assert Knowledge.identified_gaps(user) == []
  end

  test "先修节点掌握度达标时不报断层" do
    user = user_fixture()
    prerequisite_chain()
    prereq_item = learn(user, "nce_lesson", "901")

    for _ <- 1..5 do
      user |> Cognitive.get_memory(prereq_item) |> Cognitive.record_review(4)
    end

    item = learn(user, "nce_lesson", "900")

    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)
    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)

    assert Knowledge.identified_gaps(user) == []
  end

  test "默写路径：最近两次作答均遗忘也触发回溯" do
    user = user_fixture()
    %{past: past} = prerequisite_chain()

    {:ok, item} = Study.upsert_item("nce_lesson", "900", %{"title" => "完成时课文"})
    {:ok, session} = Study.start_session(user, "dictation", "english")

    skipped = %{mistakes: 0, hints: 0, skipped: true, duration_ms: 100, word_count: 3}

    Study.record_attempt(session, user, item, %{}, skipped)
    assert Cognitive.gap_rescue(user, item) == []

    Study.record_attempt(session, user, item, %{}, skipped)
    assert [%{node: %{id: id}}] = Cognitive.gap_rescue(user, item)
    assert id == past.id
  end

  test "先修知识点掌握度回升后自动解除预警" do
    user = user_fixture()
    %{past: past} = prerequisite_chain()

    item = learn(user, "nce_lesson", "900")
    {:ok, _m, []} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)
    {:ok, _m, _gaps} = user |> Cognitive.get_memory(item) |> Cognitive.record_review(1)

    assert [%{}] = Knowledge.identified_gaps(user)

    # 认真复习先修卡片，掌握度回到 60 以上
    prereq_item = Study.get_item("nce_lesson", "901")

    for _ <- 1..5 do
      user |> Cognitive.get_memory(prereq_item) |> Cognitive.record_review(4)
    end

    assert Knowledge.identified_gaps(user) == []

    refute Repo.get_by!(ConceptMastery, user_id: user.id, knowledge_node_id: past.id).identified_gap
  end
end
