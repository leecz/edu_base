defmodule EduBaseWeb.PoetryLive.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.PoetryFixtures

  test "renders the search page for anonymous users", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/poetry")

    assert has_element?(lv, "#poetry-search-form")
    assert has_element?(lv, "#poetry-search-bar.sticky")
    assert has_element?(lv, "#back-to-top")
  end

  test "shows a random page of poems when no query is given", %{conn: conn} do
    poem_fixture(%{title: "静夜思"})

    {:ok, lv, _html} = live(conn, ~p"/poetry")

    assert has_element?(lv, "#poem-results button", "静夜思")
    refute has_element?(lv, "#load-more")
  end

  test "result list shows title, author, collection and only the first two lines", %{conn: conn} do
    poem_fixture(%{
      title: "静夜思",
      author: "李白",
      collection: "唐",
      content: "床前明月光，疑是地上霜。\n举头望明月，低头思故乡。\n第三行不应显示"
    })

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    assert has_element?(lv, "#poem-results button", "静夜思")
    assert has_element?(lv, "#poem-results button", "李白")
    assert has_element?(lv, "#poem-results button", "李白 · 唐")
    assert has_element?(lv, "#poem-results button", "床前明月光，疑是地上霜。")
    assert has_element?(lv, "#poem-results button", "举头望明月，低头思故乡。")
    refute has_element?(lv, "#poem-results", "第三行不应显示")
  end

  test "submitting the form patches the URL and shows results", %{conn: conn} do
    poem_fixture(%{title: "静夜思"})

    {:ok, lv, _html} = live(conn, ~p"/poetry")

    lv
    |> form("#poetry-search-form", %{q: "静夜思"})
    |> render_submit()

    assert_patched(lv, "/poetry?q=" <> URI.encode_www_form("静夜思") <> "&scope=all")
    assert has_element?(lv, "#poem-results")
  end

  test "author scope only lists poems by that author", %{conn: conn} do
    poem_fixture(%{title: "静夜思", author: "李白"})
    poem_fixture(%{title: "赠李白", author: "杜甫", content: "李白乘舟将欲行"})

    {:ok, lv, _html} = live(conn, ~p"/poetry")

    lv
    |> form("#poetry-search-form", %{q: "李白", scope: "author"})
    |> render_submit()

    assert_patched(lv, "/poetry?q=" <> URI.encode_www_form("李白") <> "&scope=author")
    assert has_element?(lv, "#poem-results button", "静夜思")
    refute has_element?(lv, "#poem-results button", "赠李白")
    assert has_element?(lv, "#poetry-scope-author[checked]")
    refute has_element?(lv, "#poetry-scope-all[checked]")
  end

  test "clicking a result shows the full poem in the detail panel", %{conn: conn} do
    poem =
      poem_fixture(%{
        title: "静夜思",
        author: "李白",
        pinyin: "chuang2 qian2 ming2 yue4 guang1",
        content: "床前明月光，疑是地上霜。\n举头望明月，低头思故乡。\n第三行",
        translation: "明亮的月光洒在床前。",
        notes: "疑：好像。",
        appreciation: "写得清新朴素。"
      })

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    refute has_element?(lv, "[id^='poem-detail-']")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()

    assert has_element?(lv, "[id^='poem-detail-']", "静夜思")
    assert has_element?(lv, "[id^='poem-detail-']", "第三行")
    assert has_element?(lv, "#toggle-pinyin")
    assert has_element?(lv, "[id^='poem-detail-'] section", "译文")
    assert has_element?(lv, "[id^='poem-detail-']", "明亮的月光洒在床前。")
    assert has_element?(lv, "[id^='poem-detail-'] section", "注释")
    assert has_element?(lv, "[id^='poem-detail-'] section", "赏析")
  end

  test "detail panel hides sections that have no content", %{conn: conn} do
    poem = poem_fixture(%{title: "静夜思", translation: nil})

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()

    assert has_element?(lv, "[id^='poem-detail-']")
    refute has_element?(lv, "[id^='poem-detail-'] section")
  end

  test "starting a new search clears the detail panel", %{conn: conn} do
    poem = poem_fixture(%{title: "静夜思"})
    poem_fixture(%{title: "望月怀远"})

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()
    assert has_element?(lv, "[id^='poem-detail-']")

    lv
    |> form("#poetry-search-form", %{q: "望月怀远"})
    |> render_submit()

    refute has_element?(lv, "[id^='poem-detail-']")
  end

  test "close button hides the detail panel", %{conn: conn} do
    poem = poem_fixture(%{title: "静夜思"})

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()
    assert has_element?(lv, "[id^='poem-detail-']")

    lv |> element("#close-poem-detail") |> render_click()

    refute has_element?(lv, "[id^='poem-detail-']")
  end

  test "clicking the backdrop closes the detail panel", %{conn: conn} do
    poem = poem_fixture(%{title: "静夜思"})

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()
    assert has_element?(lv, "#poem-detail-backdrop")

    lv |> element("#poem-detail-backdrop") |> render_click()

    refute has_element?(lv, "[id^='poem-detail-']")
  end

  test "load more appends the next page and hides when all loaded", %{conn: conn} do
    page_size = EduBase.Poetry.page_size()
    for i <- 1..(page_size + 1), do: poem_fixture(%{title: "分页验证诗#{i}"})

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=分页验证诗")

    assert result_count(lv) == page_size
    assert has_element?(lv, "#load-more")

    lv |> element("#load-more") |> render_click()

    assert result_count(lv) == page_size + 1
    refute has_element?(lv, "#load-more")
  end

  defp result_count(lv) do
    lv
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("#poem-results li")
    |> Enum.count()
  end

  test "shows a notice when nothing matches", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/poetry?q=不存在xyz")

    assert has_element?(lv, "#no-results")
  end

  test "pinyin is hidden by default and toggled per character above the text", %{conn: conn} do
    poem =
      poem_fixture(%{
        title: "静夜思",
        content: "床前明月光，疑是地上霜。",
        pinyin: "chuang2 qian2 ming2 yue4 guang1 ， yi2 shi4 di4 shang4 shuang1 。"
      })

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()

    refute has_element?(lv, "[id^='poem-detail-'] rt")
    refute has_element?(lv, "[id^='poem-detail-']", "chuáng")

    lv |> element("#toggle-pinyin") |> render_click()

    assert has_element?(lv, "[id^='poem-detail-'] ruby", "床")
    assert has_element?(lv, "[id^='poem-detail-'] rt", "chuáng")
    assert has_element?(lv, "[id^='poem-detail-'] rt", "guāng")

    lv |> element("#toggle-pinyin") |> render_click()

    refute has_element?(lv, "[id^='poem-detail-'] rt")
  end

  test "pinyin toggle resets on a new search", %{conn: conn} do
    poem =
      poem_fixture(%{
        title: "静夜思",
        content: "床前明月光",
        pinyin: "chuang2 qian2 ming2 yue4 guang1"
      })

    poem_fixture(%{
      title: "望月怀远",
      content: "海上生明月",
      pinyin: "hai3 shang4 sheng1 ming2 yue4"
    })

    {:ok, lv, _html} = live(conn, ~p"/poetry?q=静夜思")

    lv |> element(~s{#poem-results button[phx-value-id="#{poem.id}"]}) |> render_click()
    lv |> element("#toggle-pinyin") |> render_click()
    assert has_element?(lv, "[id^='poem-detail-'] rt")

    lv
    |> form("#poetry-search-form", %{q: "望月怀远"})
    |> render_submit()

    poem2 = hd(EduBase.Poetry.search("望月怀远"))
    lv |> element(~s{#poem-results button[phx-value-id="#{poem2.id}"]}) |> render_click()

    assert has_element?(lv, "#toggle-pinyin")
    refute has_element?(lv, "[id^='poem-detail-'] rt")
  end
end
