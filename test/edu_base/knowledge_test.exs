defmodule EduBase.KnowledgeTest do
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures
  import EduBase.KnowledgeFixtures

  alias EduBase.Cognitive
  alias EduBase.Cognitive.ItemMemory
  alias EduBase.Knowledge
  alias EduBase.Knowledge.ConceptMastery
  alias EduBase.Study

  describe "graph upserts" do
    test "nodes, edges and links are idempotent" do
      n1 = node_fixture(%{code: "A", name: "节点A"})
      n2 = node_fixture(%{code: "B", name: "节点B"})

      assert {:ok, again} = Knowledge.upsert_node(%{subject: "english", code: "A", name: "节点A·改"})
      assert again.id == n1.id
      assert Knowledge.get_node("english", "A").name == "节点A·改"

      assert {:ok, _e} = Knowledge.upsert_edge(n1, n2, "prerequisite_of")
      assert {:ok, _e} = Knowledge.upsert_edge(n1, n2, "prerequisite_of")

      assert {:ok, _} = Knowledge.upsert_link(n1, "nce_lesson", "1")
      assert {:ok, _} = Knowledge.upsert_link(n1, "nce_lesson", "1")

      assert [node] = Knowledge.nodes_for_item("nce_lesson", "1")
      assert node.id == n1.id
    end
  end

  describe "node_masteries/2" do
    test "items without evidence stay unlearned" do
      user = user_fixture()
      node = node_fixture()
      link_fixture(node, "chinese_word", "学习")

      assert [%{state: "unlearned", score: score, total_attempts: 0}] =
               Knowledge.node_masteries(user)

      assert score == 0.0
    end

    test "reviews and attempts raise the score; R(t) decays it over time" do
      user = user_fixture()
      node = node_fixture()
      link_fixture(node, "chinese_word", "学习")

      # 加入学习并多次「轻松」复习，让 micro_score 顶到 100
      {:ok, :added} = Cognitive.toggle_item(user, "chinese_word", "学习")
      item = Study.get_item("chinese_word", "学习")

      for _ <- 1..5 do
        user |> Cognitive.get_memory(item) |> Cognitive.record_review(4)
      end

      [%{state: state, score: fresh}] = Knowledge.node_masteries(user)
      assert state in ["learning", "mastered"]
      assert fresh > 0

      # 把最后复习时间拨回 30 天前：R(t) 衰减，掌握度自然掉色
      memory = Cognitive.get_memory(user, item)

      memory
      |> ItemMemory.changeset(%{
        last_reviewed_at: DateTime.add(DateTime.utc_now(), -30 * 86400, :second),
        interval_days: 3
      })
      |> Repo.update!()

      [%{score: decayed}] = Knowledge.node_masteries(user)
      assert decayed < fresh
    end

    test "recording an attempt refreshes the stored mastery row" do
      user = user_fixture()
      node = node_fixture()
      link_fixture(node, "nce_lesson", "1")

      {:ok, item} = Study.upsert_item("nce_lesson", "1", %{"title" => "L1"})
      {:ok, session} = Study.start_session(user, "dictation", "english")

      {:ok, _attempt} =
        Study.record_attempt(session, user, item, %{}, %{
          mistakes: 0,
          hints: 0,
          duration_ms: 1000,
          word_count: 2
        })

      mastery = Repo.get_by!(ConceptMastery, user_id: user.id, knowledge_node_id: node.id)
      assert mastery.total_attempts == 1
      assert mastery.success_attempts == 1
      assert mastery.state in ["learning", "mastered"]
      assert mastery.last_evaluated_at
    end

    test "struggling state when attempts went badly" do
      user = user_fixture()
      node = node_fixture()
      link_fixture(node, "nce_lesson", "1")

      {:ok, item} = Study.upsert_item("nce_lesson", "1")
      {:ok, session} = Study.start_session(user, "dictation", "english")

      {:ok, _} =
        Study.record_attempt(session, user, item, %{}, %{
          mistakes: 5,
          hints: 1,
          duration_ms: 60_000,
          word_count: 3
        })

      [%{state: "struggling", total_attempts: 1}] = Knowledge.node_masteries(user)
    end
  end
end
