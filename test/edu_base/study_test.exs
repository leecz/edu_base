defmodule EduBase.StudyTest do
  use EduBase.DataCase, async: true

  import EduBase.AccountsFixtures

  alias EduBase.Study

  defp lesson_item do
    {:ok, item} =
      Study.upsert_item("nce_lesson", "1", %{"title" => "001&002.Excuse Me", "book" => "NCE1"})

    item
  end

  test "upsert_item creates then refreshes the same row" do
    item = lesson_item()
    {:ok, again} = Study.upsert_item("nce_lesson", "1", %{"title" => "新标题"})

    assert again.id == item.id
    assert Study.get_item("nce_lesson", "1").content_payload == %{"title" => "新标题"}
  end

  test "rate/1 converts dictation metrics into ratings" do
    assert {1, false} = Study.rate(%{skipped: true})
    assert {4, true} = Study.rate(%{mistakes: 0, hints: 0, duration_ms: 3000, word_count: 3})
    assert {3, true} = Study.rate(%{mistakes: 0, hints: 0, duration_ms: 60_000, word_count: 3})
    assert {2, false} = Study.rate(%{mistakes: 1, hints: 0, duration_ms: 5000, word_count: 3})
    assert {2, false} = Study.rate(%{mistakes: 0, hints: 1, duration_ms: 5000, word_count: 3})
    assert {1, false} = Study.rate(%{mistakes: 5, hints: 0, duration_ms: 5000, word_count: 3})
  end

  test "record_attempt stores the attempt and bumps completed_count" do
    user = user_fixture()
    item = lesson_item()
    {:ok, session} = Study.start_session(user, "dictation", "english")

    {:ok, attempt} =
      Study.record_attempt(
        session,
        user,
        item,
        %{
          user_input: "Excuse me!",
          evaluation_detail: %{"index" => 0, "english" => "Excuse me!"}
        },
        %{mistakes: 0, hints: 0, duration_ms: 3000, word_count: 2}
      )

    assert attempt.rating == 4
    assert attempt.is_correct
    assert Repo.get!(Study.Session, session.id).completed_count == 1
  end

  test "latest_session_for_item returns the most recent session with attempts" do
    user = user_fixture()
    item = lesson_item()
    {:ok, old} = Study.start_session(user, "dictation", "english")
    {:ok, recent} = Study.start_session(user, "dictation", "english")

    metrics = %{mistakes: 0, hints: 0, duration_ms: 1000, word_count: 1}
    Study.record_attempt(old, user, item, %{user_input: "a"}, metrics)

    # 没有作答的会话不算
    assert Study.latest_session_for_item(user, item).id == old.id

    Study.record_attempt(recent, user, item, %{user_input: "b"}, metrics)
    assert Study.latest_session_for_item(user, item).id == recent.id
  end

  test "session_stats aggregates attempts" do
    user = user_fixture()
    item = lesson_item()
    {:ok, session} = Study.start_session(user, "dictation", "english")

    Study.record_attempt(session, user, item, %{}, %{
      mistakes: 0,
      hints: 0,
      duration_ms: 100,
      word_count: 1
    })

    Study.record_attempt(session, user, item, %{}, %{
      mistakes: 3,
      hints: 1,
      duration_ms: 100,
      word_count: 1
    })

    stats = Study.session_stats(session.id)
    assert stats.attempts == 2
    assert stats.correct == 1
    assert_in_delta stats.avg_rating, 2.5, 0.01
  end
end
