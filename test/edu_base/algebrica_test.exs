defmodule EduBase.AlgebricaTest do
  use ExUnit.Case, async: true

  alias EduBase.Algebrica

  setup_all do
    %{graph: Algebrica.load(Path.expand("data/algebrica"))}
  end

  test "loads every content document and local illustration", %{graph: graph} do
    assert graph.stats == %{
             documents: 302,
             english: 302,
             italian: 0,
             connections: 4099,
             media: 376
           }

    assert length(graph.entries) == 302
    assert graph.entries |> Enum.map(& &1.id) |> Enum.uniq() |> length() == 302
    assert Enum.all?(graph.entries, &(&1.language == "en"))
    refute Enum.any?(graph.entries, &(&1.category == "pages"))
    assert Enum.all?(graph.entries, &File.regular?(Path.join(graph.root, &1.path)))
    assert Algebrica.get_entry("chapter--integrals", graph).title == "Integrals"

    for id <- ~w(page--bibliography page--about) do
      refute Algebrica.get_entry(id, graph)
      refute Enum.any?(graph.edges, &(&1.source == id or &1.target == id))
    end
  end

  test "loads finite precomputed 3D coordinates for every node", %{graph: graph} do
    layout = Algebrica.layout_3d()

    assert map_size(layout) == length(graph.entries)

    assert Enum.all?(layout, fn {_id, point} ->
             Enum.all?(point, fn {_axis, value} -> is_number(value) end)
           end)

    by_difficulty = layout |> Map.values() |> Enum.sort_by(& &1.difficulty)
    bottom = Enum.take(by_difficulty, 20)
    top = Enum.take(by_difficulty, -20)
    average_y = fn points -> Enum.sum(Enum.map(points, & &1.y)) / length(points) end
    assert average_y.(bottom) < -100
    assert average_y.(top) > 100
  end

  test "parses metadata and resolves internal links in both directions", %{graph: graph} do
    chain_rule = Algebrica.get_entry!("chain-rule", graph)

    assert chain_rule.title == "The Chain Rule"
    assert chain_rule.category == "derivatives"
    assert "composite-functions" in chain_rule.tags
    assert chain_rule.degree > 0

    related_ids = "chain-rule" |> Algebrica.related_entries(graph) |> Enum.map(& &1.id)
    assert "derivatives" in related_ids
    assert "continuous-functions" in related_ids
  end

  test "filters by query and category within the English graph", %{graph: graph} do
    result = Algebrica.filter(graph, %{q: "chain rule", category: nil, language: "all"})
    assert Enum.any?(result.entries, &(&1.id == "chain-rule"))

    result = Algebrica.filter(graph, %{q: "", category: "integrals", language: "all"})
    assert result.entries != []
    assert Enum.all?(result.entries, &(&1.category == "integrals" and &1.language == "en"))
    assert Enum.all?(result.edges, &(!String.starts_with?(&1.source, "it--")))
  end

  test "renders markdown with internal links, local media and KaTeX formulas", %{graph: graph} do
    html = "derivatives" |> Algebrica.get_entry!(graph) |> Algebrica.render_entry(graph)

    assert html =~ "<h2>Introduction</h2>"
    assert html =~ "href=\"/advanced-math/difference-quotient/read\""
    assert html =~ "src=\"/algebrica-media/derivatives/svg/derivatives-1.svg\""
    assert html =~ ~r/class="katex-inline"[^>]+data-latex="y = f\(x\)"/
    assert html =~ ~r/class="katex-block"[^>]+data-math-style="display"/
    assert html =~ "f'(c) = \\lim_"
    refute html =~ "title: Derivatives"
    refute html =~ "$$"
  end

  test "loads the Chinese translation as content, not as another graph node", %{graph: graph} do
    entry = Algebrica.get_entry!("derivatives", graph)
    translated = Algebrica.content_for(entry, "zh-CN")

    assert Algebrica.available_languages(entry) == ["en", "zh-CN"]
    assert translated.id == entry.id
    assert translated.title == "导数"
    assert translated.language == "zh-CN"
    assert translated.summary =~ "考虑定义在区间"

    html = Algebrica.render_entry(translated, graph)
    assert html =~ "<h2>引言</h2>"
    assert html =~ "href=\"/advanced-math/difference-quotient/read\""
    assert html =~ "class=\"katex-block\""
    refute Map.has_key?(graph.by_id, "translations")
  end

  test "resolves every local image reference in the English graph", %{graph: graph} do
    sources =
      Enum.flat_map(graph.entries, fn entry ->
        entry
        |> Algebrica.render_entry(graph)
        |> then(
          &Regex.scan(~r/<img[^>]+src="\/algebrica-media\/([^\"]+)"/, &1, capture: :all_but_first)
        )
        |> Enum.map(&hd/1)
      end)

    assert length(sources) == 395
    missing = Enum.reject(sources, &File.regular?(Path.join(graph.root, URI.decode(&1))))
    assert missing == []
  end

  test "translated articles preserve formulas, links and illustrations", %{graph: graph} do
    translated_ids =
      Algebrica.data_dir()
      |> Path.join("translations/zh-CN/*.md")
      |> Path.wildcard()
      |> Enum.map(&Path.basename(&1, ".md"))

    assert translated_ids != []

    for id <- translated_ids do
      original = Algebrica.get_entry!(id, graph)
      translated = Algebrica.content_for(original, "zh-CN")

      assert translated.language == "zh-CN"
      assert Algebrica.available_languages(original) == ["en", "zh-CN"]
      assert markup_counts(translated.body) == markup_counts(original.body)
      assert translated.body =~ ~r/(?<!\$)\$[^$\n]+\$(?!\$)/
      assert Algebrica.render_entry(translated, graph) =~ "katex-"
    end
  end

  defp markup_counts(body) do
    %{
      display_math: String.count(body, "$$"),
      links: length(Regex.scan(~r/(?<!!)\[[^\]\n]+\]\([^)\n]+\)/, body)),
      images: length(Regex.scan(~r/!\[[^\]\n]*\]\([^)\n]+\)/, body))
    }
  end
end
