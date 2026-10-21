defmodule EduBaseWeb.DictionaryLive.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.DictionaryFixtures

  test "renders the search page for anonymous users", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn")

    assert has_element?(lv, "#dict-search-form")
  end

  test "shows a random page of entries when no query is given", %{conn: conn} do
    word_fixture(%{word: "学习", pinyin: "xué xí"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn")

    assert has_element?(lv, "#word-results button", "学习")
  end

  test "random words prefer ones containing the shown characters", %{conn: conn} do
    # 用词需避开其他测试的 fixture（并发插入相同唯一键会死锁）
    character_fixture(%{char: "鸽", pinyin: "gē"})
    word_fixture(%{word: "鸽子", pinyin: "gē zi"})
    word_fixture(%{word: "瀑布", pinyin: "pù bù"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn")

    assert has_element?(lv, "#char-results button", "鸽")
    assert has_element?(lv, "#word-results button", "鸽子")
  end

  test "searches a single character and shows a result button", %{conn: conn} do
    character_fixture(%{char: "永", pinyin: "yǒng"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=永")

    assert has_element?(lv, "#char-results")
    assert has_element?(lv, ~s{#char-results button[phx-value-query="永"]})
  end

  test "searches words by prefix", %{conn: conn} do
    word_fixture(%{word: "学习", pinyin: "xué xí"})
    word_fixture(%{word: "学校", pinyin: "xué xiào"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=学")

    assert has_element?(lv, "#word-results")
    assert has_element?(lv, "#word-results button", "学习")
    assert has_element?(lv, "#word-results button", "学校")
  end

  test "word rows and word detail have speak buttons", %{conn: conn} do
    word_fixture(%{word: "学习", pinyin: "xué xí"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=学习")

    assert has_element?(lv, ~s{#word-results button[data-lang="zh-CN"][data-text="学习"]})

    lv |> element(~s{#word-results button[phx-value-query="学习"]}) |> render_click()

    assert has_element?(lv, ~s{#word-detail button[data-lang="zh-CN"][data-text="学习"]})
  end

  test "character detail has a speak button", %{conn: conn} do
    character_fixture(%{char: "永", pinyin: "yǒng"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=永")

    lv |> element(~s{#char-results button[phx-value-query="永"]}) |> render_click()

    assert has_element?(lv, ~s{#character-detail button[data-lang="zh-CN"][data-text="永"]})
  end

  test "searches by pinyin without tones", %{conn: conn} do
    character_fixture(%{char: "永", pinyin: "yǒng", pinyin_plain: "yong"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=yong")

    assert has_element?(lv, ~s{#char-results button[phx-value-query="永"]})
  end

  test "submitting the form patches the URL and shows results", %{conn: conn} do
    character_fixture(%{char: "永"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn")

    lv
    |> form("#dict-search-form", %{q: "永"})
    |> render_submit()

    assert_patched(lv, "/dictionary/cn?q=" <> URI.encode_www_form("永"))
    assert has_element?(lv, "#char-results")
  end

  test "shows suggestions when nothing matches", %{conn: conn} do
    word_fixture(%{word: "学习"})

    # 「学天」与「学习」的 trigram 相似度不足以直接命中，但会出现在建议里
    {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=学天")

    assert has_element?(lv, "#no-results")
    assert has_element?(lv, "#no-results a", "学习")
  end

  describe "stroke animation" do
    test "character tiles show the plain glyph even when stroke data exists", %{conn: conn} do
      # 「𪚥」不在 hanzi-wirter.json 覆盖范围内，写同名假文件不会污染真实数据
      character_fixture(%{char: "𪚥"})

      dir = Path.join([:code.priv_dir(:edu_base), "static", "assets", "strokes"])
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "2A6A5.json"), ~s|{"strokes":[],"medians":[]}|)
      on_exit(fn -> File.rm(Path.join(dir, "2A6A5.json")) end)

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=𪚥")

      refute has_element?(lv, "#stroke-tile-𪚥")
      assert has_element?(lv, "#char-results button", "𪚥")
    end

    test "detail panel renders the auto-playing stroke animation when data exists", %{conn: conn} do
      character_fixture(%{char: "𪚥"})

      dir = Path.join([:code.priv_dir(:edu_base), "static", "assets", "strokes"])
      File.mkdir_p!(dir)
      File.write!(Path.join(dir, "2A6A5.json"), ~s|{"strokes":[],"medians":[]}|)
      on_exit(fn -> File.rm(Path.join(dir, "2A6A5.json")) end)

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=𪚥")
      lv |> element(~s{#char-results button[phx-value-query="𪚥"]}) |> render_click()

      assert has_element?(lv, "#stroke-detail-𪚥[data-url='/assets/strokes/2A6A5.json']")
    end

    test "detail panel falls back to the glyph when stroke data is missing", %{conn: conn} do
      character_fixture(%{char: "〇"})

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=〇")
      lv |> element(~s{#char-results button[phx-value-query="〇"]}) |> render_click()

      refute has_element?(lv, "#stroke-detail-〇")
      assert has_element?(lv, "#character-detail", "〇")
    end
  end

  describe "inline entry detail" do
    test "clicking a character result shows its detail inline without navigation", %{conn: conn} do
      character_fixture(%{
        char: "永",
        pinyin: "yǒng",
        radical: "水",
        stroke_count: 5,
        definition: "水长流不断的样子"
      })

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=永")

      refute has_element?(lv, "[id^='entry-detail-']")

      lv |> element(~s{#char-results button[phx-value-query="永"]}) |> render_click()

      assert has_element?(lv, "[id^='entry-detail-'] #character-detail", "永")
      assert has_element?(lv, "[id^='entry-detail-'] #character-definition", "水长流不断的样子")
    end

    test "clicking a word result shows its detail inline", %{conn: conn} do
      word_fixture(%{
        word: "学习",
        pinyin: "xué xí",
        definition: "通过阅读获得知识",
        example: Jason.encode!(["学习使人进步。"])
      })

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=学习")

      lv |> element(~s{#word-results button[phx-value-query="学习"]}) |> render_click()

      assert has_element?(lv, "[id^='entry-detail-'] #word-detail", "学习")
      assert has_element?(lv, "[id^='entry-detail-'] #word-definition", "通过阅读获得知识")
      assert has_element?(lv, "[id^='entry-detail-'] #word-examples", "学习使人进步。")
    end

    test "clicking a composing character inside word detail shows that character", %{conn: conn} do
      word = word_fixture(%{word: "学习"})
      xue = character_fixture(%{char: "学", definition: "获取知识"})
      word_character_fixture(word, xue, 0)

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=学习")

      lv |> element(~s{#word-results button[phx-value-query="学习"]}) |> render_click()
      assert has_element?(lv, "[id^='entry-detail-'] #word-detail")

      lv |> element(~s{#word-detail button[phx-value-query="学"]}) |> render_click()

      assert has_element?(lv, "[id^='entry-detail-'] #character-detail", "学")
      assert has_element?(lv, "[id^='entry-detail-'] #character-definition", "获取知识")
    end

    test "starting a new search clears the inline detail", %{conn: conn} do
      character_fixture(%{char: "永"})
      character_fixture(%{char: "龙"})

      {:ok, lv, _html} = live(conn, ~p"/dictionary/cn?q=永")

      lv |> element(~s{#char-results button[phx-value-query="永"]}) |> render_click()
      assert has_element?(lv, "[id^='entry-detail-']")

      lv
      |> form("#dict-search-form", %{q: "龙"})
      |> render_submit()

      refute has_element?(lv, "[id^='entry-detail-']")
    end
  end
end
