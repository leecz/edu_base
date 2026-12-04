defmodule EduBaseWeb.MathGraphLiveTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  test "renders the complete graph for anonymous users", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math")

    assert has_element?(lv, "h1", "高等数学")
    assert has_element?(lv, "#math-knowledge-graph[data-graph]")
    assert has_element?(lv, "#selected-node-title", "Derivatives")
    refute has_element?(lv, "#math-graph-filters select[name='language']")

    payload = graph_payload(lv)
    assert length(payload["nodes"]) == 302
    assert length(payload["edges"]) == 4099
    assert Enum.all?(payload["nodes"], &(&1["language"] == "en"))
    assert Enum.any?(payload["nodes"], &(&1["id"] == "chapter--integrals"))
    refute Enum.any?(payload["nodes"], &(&1["category"] == "pages"))

    refute Enum.any?(
             payload["nodes"],
             &(&1["id"] in ["page--bibliography", "page--about"])
           )

    assert Enum.all?(payload["nodes"], fn node ->
             Enum.all?(["x", "y", "z"], &is_number(node[&1]))
           end)
  end

  test "searches and selects a concept through live events", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math")

    lv
    |> form("#math-graph-search", q: "chain rule")
    |> render_submit()

    assert_patch(lv, "/advanced-math?q=chain+rule")
    assert has_element?(lv, "#selected-node-title", "The Chain Rule")
    assert length(graph_payload(lv)["nodes"]) == 1

    render_hook(lv, "select_node", %{"id" => "chain-rule"})
    assert has_element?(lv, "#read-node")
    assert graph_payload(lv)["selected_id"] == "chain-rule"
  end

  test "related concept buttons update LiveView state", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math")
    render_hook(lv, "select_node", %{"id" => "chain-rule"})

    lv
    |> element("#related-derivatives")
    |> render_click()

    assert has_element?(lv, "#selected-node-title", "Derivatives")
    assert graph_payload(lv)["selected_id"] == "derivatives"
  end

  test "clears the selected node without reselecting it", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math/chain-rule")

    assert has_element?(lv, "#selected-node-title", "The Chain Rule")
    render_hook(lv, "clear_selection")

    refute has_element?(lv, "#graph-node-panel")
    assert has_element?(lv, "#graph-no-selection", "未选择节点")
    assert graph_payload(lv)["selected_id"] == nil
  end

  test "filters the graph by category", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math?category=integrals")

    payload = graph_payload(lv)
    assert length(payload["nodes"]) == 25

    assert Enum.all?(
             payload["nodes"],
             &(&1["category"] == "integrals" and &1["language"] == "en")
           )
  end

  test "shows an empty state when no concepts match", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math?q=no-such-mathematical-concept")

    assert graph_payload(lv)["nodes"] == []
    assert has_element?(lv, "#graph-no-selection")
    assert has_element?(lv, "#clear-filters")
  end

  test "renders a full entry and its related navigation", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math/derivatives/read")

    assert has_element?(lv, "h1", "Derivatives")
    assert has_element?(lv, "#algebrica-content h2", "Introduction")

    assert has_element?(
             lv,
             "#algebrica-content img[src='/algebrica-media/derivatives/svg/derivatives-1.svg']"
           )

    assert has_element?(
             lv,
             "#algebrica-content a[href='/advanced-math/difference-quotient/read']"
           )

    assert has_element?(
             lv,
             "#algebrica-content .katex-inline[phx-hook='KaTeX'][data-latex='y = f(x)']"
           )

    assert has_element?(
             lv,
             "#algebrica-content .katex-block[phx-hook='KaTeX'][data-math-style='display']"
           )

    assert has_element?(lv, "#back-to-graph")
  end

  test "switches the selected node between English and Chinese", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/advanced-math")

    assert has_element?(lv, "#selected-node-title", "Derivatives")

    lv
    |> element("#node-language-zh-CN")
    |> render_click()

    assert has_element?(lv, "#selected-node-title", "导数")
    assert has_element?(lv, "#node-language-zh-CN[aria-pressed='true']")
    assert has_element?(lv, "#graph-node-panel", "考虑定义在区间")

    lv
    |> element("#node-language-en")
    |> render_click()

    assert has_element?(lv, "#selected-node-title", "Derivatives")
  end

  test "offers Chinese for every knowledge node" do
    knowledge_entries = Enum.filter(EduBase.Algebrica.graph().entries, &(&1.type == "entry"))

    assert length(knowledge_entries) == 299

    assert Enum.all?(knowledge_entries, fn entry ->
             EduBase.Algebrica.available_languages(entry) == ["en", "zh-CN"]
           end)
  end

  test "renders Chinese in the reader and switches back to English", %{conn: conn} do
    {:ok, lv, html} = live(conn, ~p"/advanced-math/derivatives/read?lang=zh-CN")

    assert html =~ "导数 · 贰柒拾"
    assert has_element?(lv, "h1", "导数")
    assert has_element?(lv, "#algebrica-content h2", "引言")
    assert has_element?(lv, "#algebrica-content .katex-block")

    lv
    |> element("#reader-language-en")
    |> render_click()

    assert has_element?(lv, "h1", "Derivatives")
    assert has_element?(lv, "#algebrica-content h2", "Introduction")
  end

  test "old graph URLs redirect to the advanced math path", %{conn: conn} do
    conn = get(conn, "/math/graph/derivatives/read?q=chain+rule")
    assert redirected_to(conn) == "/advanced-math/derivatives/read?q=chain+rule"
  end

  test "unknown entries are 404", %{conn: conn} do
    assert_raise Ecto.NoResultsError, fn -> live(conn, ~p"/advanced-math/unknown/read") end
  end

  defp graph_payload(lv) do
    lv
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#math-knowledge-graph")
    |> LazyHTML.attribute("data-graph")
    |> hd()
    |> Jason.decode!()
  end
end
