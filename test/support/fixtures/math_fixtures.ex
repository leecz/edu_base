defmodule EduBase.MathFixtures do
  @moduledoc false

  import Ecto.Query

  alias EduBase.Repo
  alias EduBase.Knowledge
  alias EduBase.Math.Technique

  @doc "三条一年级技巧：count → addsub → multi（顺序解锁链），另加一条高中技巧（独立入口）。"
  def techniques_fixture do
    rows = [
      %{
        code: "count",
        stage: "小学",
        grade: "一年级",
        name: "数数与数位",
        summary: "搞清数位顺序。",
        kou: "个十位，从右起。",
        steps: ["数位从右往左。", "满十进一。"],
        questions: [
          %{
            "q" => "345 中的“4”在（ ）位。",
            "opts" => ["百位", "十位", "个位"],
            "ans" => 1,
            "level" => "基础",
            "explain" => "从右数。",
            "point" => "数位顺序"
          }
        ],
        has_qgen: true,
        position: 0
      },
      %{
        code: "addsub",
        stage: "小学",
        grade: "一年级",
        name: "100 以内加减法",
        summary: "凑十破十。",
        kou: "凑十先算整。",
        steps: ["加法凑十。"],
        questions: [],
        has_qgen: true,
        position: 1
      },
      %{
        code: "multi",
        stage: "小学",
        grade: "二年级",
        name: "乘法口诀",
        summary: "九九表。",
        kou: "背熟口诀。",
        steps: ["横背竖背。"],
        questions: [
          %{
            "q" => "7×8=？",
            "opts" => ["54", "56"],
            "ans" => 1,
            "level" => "基础",
            "explain" => "七八五十六。",
            "point" => "口诀"
          }
        ],
        has_qgen: false,
        position: 2
      },
      %{
        code: "derivative",
        stage: "高中",
        grade: "十一年级",
        name: "导数",
        summary: "瞬时变化率。",
        kou: "导数是斜率。",
        steps: ["求导。"],
        questions: [],
        has_qgen: true,
        position: 3
      }
    ]

    techniques =
      Enum.map(rows, fn row ->
        {:ok, t} =
          %Technique{}
          |> Technique.changeset(row)
          |> Repo.insert()

        {:ok, _node} =
          Knowledge.upsert_node(%{
            subject: "math",
            stage: "#{row.stage}·#{row.grade}",
            code: row.code,
            name: row.name,
            summary: row.summary
          })

        t
      end)

    techniques
  end

  def mastery_fixture(user, code, state) do
    node = Knowledge.get_node("math", code)

    %Knowledge.ConceptMastery{}
    |> Knowledge.ConceptMastery.changeset(%{
      user_id: user.id,
      knowledge_node_id: node.id,
      mastery_score: if(state == "mastered", do: 100.0, else: 50.0),
      confidence_level: 1.0,
      state: state,
      last_evaluated_at: DateTime.utc_now() |> DateTime.truncate(:second)
    })
    |> Repo.insert!()
  end

  def weak_count(user, technique_id) do
    Repo.one(
      from w in EduBase.Math.WeakPoint,
        where: w.user_id == ^user.id and w.technique_id == ^technique_id and not w.cleared,
        select: count(w.id)
    )
  end
end
