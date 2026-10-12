defmodule EduBaseWeb.DictionaryLive.Chinese.ShowTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.DictionaryFixtures

  describe "character detail" do
    test "shows pinyin, radical, stroke count, structure and definition", %{conn: conn} do
      character_fixture(%{
        char: "永",
        pinyin: "yǒng",
        radical: "水",
        stroke_count: 5,
        structure: "独体",
        definition: "水长流不断的样子"
      })

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/永")

      assert has_element?(lv, "#character-detail", "永")
      assert has_element?(lv, "#character-detail", "yǒng")
      assert has_element?(lv, "#character-detail", "水")
      assert has_element?(lv, "#character-detail", "5 画")
      assert has_element?(lv, "#character-detail", "独体")
      assert has_element?(lv, "#character-definition", "水长流不断的样子")
    end
  end

  describe "word detail" do
    test "shows pinyin, definition and examples", %{conn: conn} do
      word_fixture(%{
        word: "学习",
        pinyin: "xué xí",
        definition: "通过阅读获得知识",
        example: Jason.encode!(["学习使人进步。"])
      })

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/学习")

      assert has_element?(lv, "#word-detail", "学习")
      assert has_element?(lv, "#word-detail", "xué xí")
      assert has_element?(lv, "#word-definition", "通过阅读获得知识")
      assert has_element?(lv, "#word-examples", "学习使人进步。")
    end

    test "hides the examples section when empty", %{conn: conn} do
      word_fixture(%{word: "学校", example: nil})

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/学校")

      refute has_element?(lv, "#word-examples")
    end

    test "idiom entries show the badge and source", %{conn: conn} do
      word_fixture(%{
        word: "一心一意",
        type: "idiom",
        source: "《三国志》"
      })

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/一心一意")

      assert has_element?(lv, "#word-detail .badge", "成语")
      assert has_element?(lv, "#word-source", "《三国志》")
    end

    test "composing characters navigate to their detail pages", %{conn: conn} do
      word = word_fixture(%{word: "学习"})
      xue = character_fixture(%{char: "学"})
      xi = character_fixture(%{char: "习"})
      word_character_fixture(word, xue, 0)
      word_character_fixture(word, xi, 1)

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/学习")

      assert has_element?(lv, "#word-detail button", "学")
      assert has_element?(lv, "#word-detail button", "习")

      lv |> element(~s{#word-detail button[phx-value-query="学"]}) |> render_click()

      assert_redirected(lv, "/dictionary/zh/" <> URI.encode("学"))
    end
  end

  describe "not found" do
    test "shows suggestions for unknown entries", %{conn: conn} do
      word_fixture(%{word: "学习"})

      {:ok, lv, _html} = live(conn, ~p"/dictionary/zh/学天")

      assert has_element?(lv, "#entry-not-found")
      assert has_element?(lv, "#entry-not-found a", "学习")
    end
  end
end
