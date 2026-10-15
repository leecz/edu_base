defmodule EduBaseWeb.DictionaryLive.English.IndexTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.DictionaryFixtures

  test "renders the english search form for anonymous users", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/dictionary/en")

    assert has_element?(lv, "#en-search-form")
    refute has_element?(lv, "#en-results")
  end

  test "shows a random page of words when no query is given", %{conn: conn} do
    english_word_fixture(%{word: "apple", phonetic: "ˈæpl", translation: "n. 苹果"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en")

    assert has_element?(lv, "#en-results button", "apple")
  end

  test "searches words and shows the result list", %{conn: conn} do
    english_word_fixture(%{word: "apple", phonetic: "ˈæpl", translation: "n. 苹果"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en?q=apple")

    assert has_element?(lv, "#en-results button", "apple")
    assert has_element?(lv, "#en-results button", "ˈæpl")
    assert has_element?(lv, "#en-results button", "n. 苹果")
  end

  test "result rows and detail panel have speak buttons", %{conn: conn} do
    english_word_fixture(%{word: "apple"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en?q=apple")

    assert has_element?(
             lv,
             ~s{#en-results button[data-lang="en-US"][data-voice="youdao"][data-text="apple"]}
           )

    lv |> element(~s{#en-results button[phx-value-word="apple"]}) |> render_click()

    assert has_element?(
             lv,
             ~s{[id^="en-detail-"] button[data-lang="en-US"][data-voice="youdao"][data-text="apple"]}
           )
  end

  test "submitting the form patches the URL", %{conn: conn} do
    english_word_fixture(%{word: "apple"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en")

    lv
    |> form("#en-search-form", %{q: "apple"})
    |> render_submit()

    assert_patched(lv, "/dictionary/en?q=apple")
    assert has_element?(lv, "#en-results")
  end

  test "clicking a result shows the detail panel with inflections", %{conn: conn} do
    english_word_fixture(%{
      word: "perceive",
      phonetic: "pəˈsiːv",
      translation: "v. 感知；察觉",
      definition: "to become aware of",
      tag: "cet4 cet6",
      oxford: true,
      collins: 3,
      frq: 2000,
      bnc: 3000,
      exchange: "d:perceived/p:perceived/i:perceiving"
    })

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en?q=perceive")

    refute has_element?(lv, "[id^='en-detail-']")

    lv |> element(~s{#en-results button[phx-value-word="perceive"]}) |> render_click()

    assert has_element?(lv, "[id^='en-detail-']", "perceive")
    assert has_element?(lv, "[id^='en-detail-']", "pəˈsiːv")
    assert has_element?(lv, "[id^='en-detail-']", "四级")
    assert has_element?(lv, "[id^='en-detail-']", "牛津3000")
    assert has_element?(lv, "[id^='en-detail-']", "柯林斯★★★")
    assert has_element?(lv, "[id^='en-detail-']", "当代词频 #2000")
    assert has_element?(lv, "[id^='en-detail-']", "BNC 词频 #3000")
    assert has_element?(lv, "[id^='en-detail-'] section", "中文释义")
    assert has_element?(lv, "[id^='en-detail-']", "v. 感知；察觉")
    assert has_element?(lv, "[id^='en-detail-'] section", "英文释义")
    assert has_element?(lv, "[id^='en-detail-'] section", "词形变化")
    assert has_element?(lv, "[id^='en-detail-']", "perceiving")

    lv |> element("#close-en-detail") |> render_click()

    refute has_element?(lv, "[id^='en-detail-']")
  end

  test "shows a notice when nothing matches", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/dictionary/en?q=zzzzqqqq")

    assert has_element?(lv, "#en-no-results")
  end

  test "chinese query finds words by translation", %{conn: conn} do
    english_word_fixture(%{word: "apple", translation: "n. 苹果"})

    {:ok, lv, _html} = live(conn, ~p"/dictionary/en?q=苹果")

    assert has_element?(lv, "#en-results button", "apple")
  end
end
