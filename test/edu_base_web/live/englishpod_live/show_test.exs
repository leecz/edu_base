defmodule EduBaseWeb.EnglishpodLive.ShowTest do
  use EduBaseWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import EduBase.CoursesFixtures
  import EduBase.AccountsFixtures

  alias EduBase.Courses

  defp englishpod_fixture do
    book = book_fixture(%{key: Courses.englishpod_key(), title: "EnglishPod 365"})

    ep1 =
      lesson_fixture(book, %{
        title: "Difficult Customer",
        position: 1,
        category: "Elementary",
        audio_url: nil,
        sentences: [
          %{"time" => 0.0, "english" => "Hello English learners.", "chinese" => ""},
          %{"time" => 6.84, "english" => "My name is Marco.", "chinese" => ""}
        ],
        dialogue: [
          %{"speaker" => "A", "line" => "Good evening."},
          %{"speaker" => "B", "line" => "No, I'm still working on it."}
        ],
        vocab: [
          %{"term" => "grab", "pos" => "Verb", "definition" => "get quickly", "level" => "key"},
          %{
            "term" => "fast food",
            "pos" => "Phrase",
            "definition" => "food prepared quickly",
            "level" => "supplementary"
          }
        ]
      })

    ep2 =
      lesson_fixture(book, %{
        title: "Calling In Sick",
        position: 2,
        category: "The Office",
        audio_url: nil
      })

    {book, ep1, ep2}
  end

  test "entering /englishpod opens the first episode directly", %{conn: conn} do
    {_book, ep1, _ep2} = englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    assert has_element?(lv, "h1", "Difficult Customer")
    assert has_element?(lv, "#sentence-list li[data-idx='0']", "Hello English learners.")
    assert has_element?(lv, "#play-all")
    assert has_element?(lv, "#episode-#{ep1.id}")
  end

  test "sidebar defaults to sequential order and can switch to category groups", %{conn: conn} do
    {_book, ep1, ep2} = englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    # 默认按顺序平铺，无分类分组
    assert has_element?(lv, "#episode-list")
    refute has_element?(lv, "#episode-sidebar details")
    assert has_element?(lv, "#episode-#{ep1.id}")
    assert has_element?(lv, "#episode-#{ep2.id}")

    # 手动切换到按分类
    lv |> element("#group-mode-switch button", "按分类") |> render_click()

    assert has_element?(lv, "#episode-sidebar summary", "Elementary")
    assert has_element?(lv, "#episode-sidebar summary", "The Office")

    # 切回按顺序
    lv |> element("#group-mode-switch button", "按顺序") |> render_click()
    assert has_element?(lv, "#episode-list")
    refute has_element?(lv, "#episode-sidebar details")
  end

  test "sidebar episode links patch the content", %{conn: conn} do
    {_book, ep1, ep2} = englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    lv |> element("#episode-#{ep2.id}") |> render_click()

    assert has_element?(lv, "h1", "Calling In Sick")
    assert_patch(lv, ~p"/englishpod/episodes/#{ep2.id}")

    # 回到第一期
    lv |> element("#episode-#{ep1.id}") |> render_click()
    assert has_element?(lv, "h1", "Difficult Customer")
  end

  test "dialogue and vocab panels render parsed content", %{conn: conn} do
    englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    assert has_element?(lv, "#dialogue-panel [data-speak]", "Good evening.")
    assert has_element?(lv, "#vocab-panel", "grab")
    assert has_element?(lv, "#vocab-panel", "get quickly")
    assert has_element?(lv, "#vocab-panel", "核心词汇")
    assert has_element?(lv, "#vocab-panel", "补充词汇")
  end

  test "filter narrows down the episode list", %{conn: conn} do
    {_book, ep1, ep2} = englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    lv
    |> form("#episode-filter", filter: %{query: "sick"})
    |> render_change()

    assert has_element?(lv, "#episode-#{ep2.id}")
    refute has_element?(lv, "#episode-#{ep1.id}")
  end

  test "logged-in user can add an episode to learning items", %{conn: conn} do
    {_book, ep1, _ep2} = englishpod_fixture()
    conn = log_in_user(conn, user_fixture())

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    lv |> element("#learn-btn-englishpod_episode") |> render_click()
    assert has_element?(lv, "#learn-btn-englishpod_episode", "移出学习")

    item = EduBase.Study.get_item("englishpod_episode", to_string(ep1.id))
    assert item.content_payload["title"] == "Difficult Customer"
    assert item.content_payload["book"] == "EnglishPod 365"
  end

  test "anonymous users do not see the learn button", %{conn: conn} do
    englishpod_fixture()

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    refute has_element?(lv, "#learn-btn-englishpod_episode")
  end

  test "episode with audio_url renders the audio player instead of TTS button", %{conn: conn} do
    book = book_fixture(%{key: Courses.englishpod_key(), title: "EnglishPod 365"})

    lesson_fixture(book, %{
      title: "With Audio",
      position: 1,
      audio_url: "/englishpod-audio/1.%20With%20Audio.mp3"
    })

    {:ok, lv, _html} = live(conn, ~p"/englishpod")

    assert has_element?(lv, "#sentence-audio[src='/englishpod-audio/1.%20With%20Audio.mp3']")
    refute has_element?(lv, "#play-all")
    assert has_element?(lv, "#toggle-loop")
    assert has_element?(lv, "#toggle-speed")
  end

  test "shows import hint when the book is missing", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/englishpod")

    assert html =~ "mix edu_base.import englishpod"
  end
end
