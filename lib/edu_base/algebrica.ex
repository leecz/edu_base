defmodule EduBase.Algebrica do
  @moduledoc """
  Algebrica 数学知识库：从 Markdown 源文件构建可查询的概念图谱。
  """

  @root_names ["README.md", "LICENSE.md"]
  @media_extensions [".svg", ".png"]
  @cache_version 8

  @category_labels %{
    "algebraic-structures" => "代数结构",
    "category" => "章节导览",
    "complex-numbers" => "复数",
    "derivatives" => "导数",
    "differential-calculus-theorems" => "微分中值定理",
    "differential-equations" => "微分方程",
    "equations" => "方程",
    "functions" => "函数",
    "inequalities" => "不等式",
    "integrals" => "积分",
    "introduction" => "数学学习方法",
    "kinematics" => "运动学",
    "limits" => "极限",
    "linear-systems" => "线性方程组",
    "lines-planes-conic-sections" => "直线、平面与圆锥曲线",
    "logic" => "数理逻辑",
    "numbers" => "数系",
    "pages" => "项目与参考",
    "polynomials" => "多项式",
    "powers-radicals-logarithms" => "幂、根式与对数",
    "probability-and-statistics" => "概率与统计",
    "sequences" => "数列",
    "series" => "级数",
    "sets" => "集合",
    "trigonometry" => "三角学",
    "various" => "其他主题",
    "vectors-and-matrices" => "向量与矩阵"
  }

  @doc "返回按 DATA_DIR 加载并缓存的完整图谱。"
  def graph do
    root = data_dir()
    key = {__MODULE__, root, @cache_version}

    case :persistent_term.get(key, nil) do
      nil ->
        graph = load(root)
        :persistent_term.put(key, graph)
        graph

      graph ->
        graph
    end
  end

  @doc "读取离线生成的三维坐标与推断难度，按节点 ID 索引。"
  def layout_3d do
    path = Application.app_dir(:edu_base, "priv/static/graph/algebrica-3d.json")
    version = if File.regular?(path), do: File.stat!(path).mtime, else: :missing
    key = {__MODULE__, :layout_3d, path, version}

    case :persistent_term.get(key, nil) do
      nil ->
        layout =
          if File.regular?(path) do
            path
            |> File.read!()
            |> Jason.decode!()
            |> Map.fetch!("nodes")
            |> Map.new(fn node ->
              {node["id"],
               %{x: node["x"], y: node["y"], z: node["z"], difficulty: node["difficulty"]}}
            end)
          else
            %{}
          end

        :persistent_term.put(key, layout)
        layout

      layout ->
        layout
    end
  end

  @doc "从指定目录解析全部内容文档及内部链接。"
  def load(root) do
    root = Path.expand(root)

    entries =
      root
      |> Path.join("**/*.md")
      |> Path.wildcard()
      |> Enum.reject(&(Path.basename(&1) in @root_names and root_file?(root, &1)))
      |> Enum.sort()
      |> Enum.map(&parse_entry(root, &1))
      |> Enum.reject(&(&1.language == "it" or &1.category in ["pages", "translations"]))

    by_id = Map.new(entries, &{&1.id, &1})

    edges =
      entries
      |> Enum.flat_map(fn entry ->
        entry.link_slugs
        |> Enum.map(&resolve_slug(&1, entry.language, by_id))
        |> Enum.reject(&is_nil/1)
        |> Enum.reject(&(&1 == entry.id))
        |> Enum.uniq()
        |> Enum.map(&%{source: entry.id, target: &1})
      end)
      |> Enum.uniq()
      |> Enum.sort_by(&{&1.source, &1.target})

    degree_by_id =
      Enum.reduce(edges, %{}, fn edge, degrees ->
        degrees
        |> Map.update(edge.source, 1, &(&1 + 1))
        |> Map.update(edge.target, 1, &(&1 + 1))
      end)

    entries = Enum.map(entries, &%{&1 | degree: Map.get(degree_by_id, &1.id, 0)})
    by_id = Map.new(entries, &{&1.id, &1})

    categories =
      entries
      |> Enum.group_by(& &1.category)
      |> Enum.map(fn {category, category_entries} ->
        %{
          id: category,
          label: category_label(category),
          count: length(category_entries)
        }
      end)
      |> Enum.sort_by(&{-&1.count, &1.label})

    media_paths =
      @media_extensions
      |> Enum.flat_map(&Path.wildcard(Path.join(root, "**/*#{&1}")))
      |> Enum.uniq()

    media_by_name =
      Map.new(media_paths, fn path ->
        {Path.basename(path), Path.relative_to(path, root)}
      end)

    %{
      root: root,
      entries: entries,
      by_id: by_id,
      edges: edges,
      categories: categories,
      media_by_name: media_by_name,
      stats: %{
        documents: length(entries),
        english: Enum.count(entries, &(&1.language == "en")),
        italian: Enum.count(entries, &(&1.language == "it")),
        connections: length(edges),
        media: length(media_paths)
      }
    }
  end

  def get_entry(id, graph \\ graph()), do: Map.get(graph.by_id, id)

  def get_entry!(id, graph \\ graph()) do
    get_entry(id, graph) || raise Ecto.NoResultsError, queryable: "algebrica_entries"
  end

  @doc "节点可用于阅读的内容语言。"
  def available_languages(nil), do: ["en"]

  def available_languages(entry) do
    if File.regular?(translation_path(entry, "zh-CN")), do: ["en", "zh-CN"], else: ["en"]
  end

  @doc "返回节点指定语言的内容；没有译文时回退到英文原文。"
  def content_for(nil, _language), do: nil

  def content_for(entry, "zh-CN") do
    path = translation_path(entry, "zh-CN")

    if File.regular?(path) do
      path
      |> then(&parse_entry(data_dir(), &1))
      |> Map.merge(%{
        id: entry.id,
        category: entry.category,
        category_label: entry.category_label,
        type: entry.type,
        degree: entry.degree,
        language: "zh-CN"
      })
    else
      entry
    end
  end

  def content_for(entry, _language), do: entry

  defp translation_path(entry, language) do
    Path.join([data_dir(), "translations", language, "#{entry.id}.md"])
  end

  @doc "按标题、摘要、标签、分类与语言筛选；关联边只保留当前结果内部的边。"
  def filter(graph \\ graph(), filters \\ %{}) do
    q = filters |> Map.get(:q, "") |> to_string() |> String.trim() |> String.downcase()
    category = Map.get(filters, :category)
    language = Map.get(filters, :language, "all")

    entries =
      graph.entries
      |> Enum.filter(&(category in [nil, "", "all"] or &1.category == category))
      |> Enum.filter(&(language in [nil, "", "all"] or &1.language == language))
      |> Enum.filter(&(q == "" or matches_query?(&1, q)))
      |> Enum.sort_by(&String.downcase(&1.title))

    ids = MapSet.new(entries, & &1.id)

    edges =
      Enum.filter(
        graph.edges,
        &(MapSet.member?(ids, &1.source) and MapSet.member?(ids, &1.target))
      )

    %{entries: entries, edges: edges}
  end

  def related_entries(id, graph \\ graph()) do
    related_ids =
      graph.edges
      |> Enum.flat_map(fn
        %{source: ^id, target: target} -> [target]
        %{source: source, target: ^id} -> [source]
        _ -> []
      end)
      |> Enum.uniq()

    graph.entries
    |> Enum.filter(&(&1.id in related_ids))
    |> Enum.sort_by(&{-&1.degree, String.downcase(&1.title)})
  end

  @doc "将 Markdown 转为安全 HTML，改写内部链接与图片，并标记 KaTeX 公式。"
  def render_entry(%{body: body} = entry, graph \\ graph()) do
    markdown =
      body
      |> rewrite_images(entry, graph)
      |> rewrite_links(entry, graph)
      |> String.replace(~r/^\[(?:class="[^"]+"|\/class)\]$\n?/m, "")

    document =
      MDEx.new(
        markdown: markdown,
        extension: [table: true, strikethrough: true, autolink: true, math_dollars: true]
      )
      |> MDExKatex.attach(
        katex_init: "",
        katex_block_attrs: fn seq ->
          ~s(id="algebrica-math-#{seq}" class="katex-block" phx-hook="KaTeX" phx-update="ignore")
        end,
        katex_inline_attrs: fn seq ->
          ~s(id="algebrica-math-inline-#{seq}" class="katex-inline" phx-hook="KaTeX" phx-update="ignore")
        end
      )

    html =
      MDEx.to_html!(document,
        sanitize: [
          add_generic_attributes: ["id"],
          add_tag_attributes: %{
            "div" => ["data-latex", "data-math-style", "phx-hook", "phx-update"],
            "span" => ["data-latex", "data-math-style", "phx-hook", "phx-update"]
          }
        ]
      )

    Regex.replace(~r/<a href="(https?:\/\/[^\"]+)"/, html, fn _, url ->
      "<a target=\"_blank\" rel=\"noopener noreferrer\" href=\"#{url}\""
    end)
  end

  def category_label(category), do: Map.get(@category_labels, category, humanize(category))

  def data_dir do
    Path.join(Application.get_env(:edu_base, :data_dir, "data"), "algebrica")
  end

  defp root_file?(root, path), do: Path.dirname(path) == Path.expand(root)

  defp parse_entry(root, path) do
    source = File.read!(path)
    {frontmatter, body} = split_frontmatter(source)
    relative = Path.relative_to(path, root)
    parts = Path.split(relative)
    category = hd(parts)
    slug = Path.basename(path, ".md")
    language = if "IT" in parts, do: "it", else: "en"

    type =
      if category == "category",
        do: "chapter",
        else: if(category == "pages", do: "page", else: "entry")

    id =
      case {language, type} do
        {"it", _} -> "it--#{slug}"
        {_, "chapter"} -> "chapter--#{slug}"
        {_, "page"} -> "page--#{slug}"
        _ -> slug
      end

    title =
      frontmatter["title"] ||
        body
        |> first_heading()
        |> Kernel.||(humanize(slug))

    %{
      id: id,
      slug: slug,
      path: relative,
      category: category,
      category_label: category_label(category),
      language: language,
      type: type,
      title: normalize_scalar(title),
      source: frontmatter["source"],
      license: frontmatter["license"],
      tags: Map.get(frontmatter, "tags", []),
      summary: summarize(body),
      body: body,
      link_slugs: internal_link_slugs(body),
      degree: 0
    }
  end

  defp split_frontmatter("---\n" <> source) do
    case String.split(source, "\n---\n", parts: 2) do
      [frontmatter, body] -> {parse_frontmatter(frontmatter), body}
      _ -> {%{}, "---\n" <> source}
    end
  end

  defp split_frontmatter(source), do: {%{}, source}

  defp parse_frontmatter(source) do
    {metadata, current_key} =
      source
      |> String.split("\n")
      |> Enum.reduce({%{}, nil}, fn line, {metadata, current_key} ->
        cond do
          String.starts_with?(line, "  - ") and current_key == "tags" ->
            {Map.update(
               metadata,
               "tags",
               [normalize_scalar(String.trim_leading(line, "  - "))],
               &(&1 ++ [normalize_scalar(String.trim_leading(line, "  - "))])
             ), current_key}

          String.contains?(line, ":") ->
            [key, value] = String.split(line, ":", parts: 2)
            key = String.trim(key)
            value = String.trim(value)

            if key == "tags" and value == "" do
              {Map.put(metadata, key, []), key}
            else
              {Map.put(metadata, key, normalize_scalar(value)), key}
            end

          true ->
            {metadata, current_key}
        end
      end)

    _ = current_key
    metadata
  end

  defp normalize_scalar(nil), do: nil

  defp normalize_scalar(value) do
    value
    |> String.trim()
    |> then(fn value ->
      if String.length(value) >= 2 and
           ((String.starts_with?(value, "\"") and String.ends_with?(value, "\"")) or
              (String.starts_with?(value, "'") and String.ends_with?(value, "'"))) do
        String.slice(value, 1..-2//1)
      else
        value
      end
    end)
  end

  defp first_heading(body) do
    case Regex.run(~r/^##\s+(.+)$/m, body) do
      [_, heading] -> heading
      _ -> nil
    end
  end

  defp humanize(slug) do
    slug |> String.replace("-", " ") |> String.capitalize()
  end

  defp summarize(body) do
    body
    |> String.split(~r/\n\s*\n/)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(
      &(&1 == "" or String.starts_with?(&1, ["#", "![", "$$", "[class=", "+ ", "- ", ">"]))
    )
    |> List.first("")
    |> strip_markdown()
    |> String.slice(0, 260)
  end

  defp strip_markdown(text) do
    text
    |> String.replace(~r/!\[([^\]\n]*)\]\([^)\n]*\)/, "\\1")
    |> String.replace(~r/\[([^\]\n]+)\]\([^)\n]*\)/, "\\1")
    |> String.replace(~r/[*_`$]/, "")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp internal_link_slugs(body) do
    ~r/(?<!!)\[[^\]\n]+\]\(([^)\n]+)\)/
    |> Regex.scan(body, capture: :all_but_first)
    |> Enum.map(&(&1 |> hd() |> link_slug()))
    |> Enum.reject(&is_nil/1)
  end

  defp link_slug(destination) do
    destination =
      destination |> String.trim() |> String.trim("<>") |> String.split(~r/\s+/, parts: 2) |> hd()

    if destination == "" or
         String.starts_with?(destination, ["http://", "https://", "mailto:", "#"]) do
      nil
    else
      slug =
        destination
        |> String.split(["#", "?"], parts: 2)
        |> hd()
        |> Path.basename()
        |> Path.basename(".md")

      if slug in ["", ".", ".."], do: nil, else: slug
    end
  end

  defp resolve_slug(slug, language, by_id) do
    slug
    |> candidates_for(language)
    |> Enum.find(&Map.has_key?(by_id, &1))
  end

  defp candidates_for(slug, "it"),
    do: ["it--#{slug}", slug, "chapter--#{slug}", "page--#{slug}"]

  defp candidates_for(slug, _), do: [slug, "chapter--#{slug}", "page--#{slug}"]

  defp matches_query?(entry, q) do
    [entry.title, entry.slug, entry.summary, entry.category_label | entry.tags]
    |> Enum.any?(&String.contains?(String.downcase(&1), q))
  end

  defp rewrite_images(body, entry, graph) do
    Regex.replace(~r/!\[([^\]\n]*)\]\(([^)\n]+)\)/, body, fn _, alt, destination ->
      media_name = destination |> String.trim_trailing("/") |> Path.basename()

      case Map.fetch(graph.media_by_name, media_name) do
        {:ok, path} ->
          "![#{alt}](/algebrica-media/#{encode_path(path)})"

        :error ->
          if String.starts_with?(destination, ["http://", "https://"]) do
            "![#{alt}](#{destination})"
          else
            path =
              Path.join(Path.dirname(entry.path), destination)
              |> Path.expand("/")
              |> String.trim_leading("/")

            "![#{alt}](/algebrica-media/#{encode_path(path)})"
          end
      end
    end)
  end

  defp rewrite_links(body, entry, graph) do
    Regex.replace(~r/(?<!!)\[([^\]\n]+)\]\(([^)\n]+)\)/, body, fn _, label, destination ->
      case link_slug(destination) do
        nil ->
          "[#{label}](#{destination})"

        slug ->
          case Enum.find(candidates_for(slug, entry.language), &Map.has_key?(graph.by_id, &1)) do
            nil -> "[#{label}](https://algebrica.org/#{slug}/)"
            id -> "[#{label}](/advanced-math/#{id}/read)"
          end
      end
    end)
  end

  defp encode_path(path) do
    path |> Path.split() |> Enum.map(&URI.encode/1) |> Enum.join("/")
  end
end
