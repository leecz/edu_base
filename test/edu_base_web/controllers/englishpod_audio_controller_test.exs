defmodule EduBaseWeb.EnglishpodAudioControllerTest do
  use EduBaseWeb.ConnCase, async: false

  @filename "1. Elementary - Difficult Customer.mp3"
  @content "FAKEMP3DATA0123456789"

  setup do
    dir =
      Path.join(System.tmp_dir!(), "englishpod-audio-test-#{System.unique_integer([:positive])}")

    mp3_dir = Path.join([dir, "EnglishPodPlayer", "mp3"])
    File.mkdir_p!(mp3_dir)
    File.write!(Path.join(mp3_dir, @filename), @content)

    previous = Application.get_env(:edu_base, :data_dir)
    Application.put_env(:edu_base, :data_dir, dir)

    on_exit(fn ->
      Application.put_env(:edu_base, :data_dir, previous)
      File.rm_rf!(dir)
    end)

    %{url: "/englishpod-audio/#{URI.encode(@filename)}"}
  end

  test "serves the mp3 with audio content type and accept-ranges", %{conn: conn, url: url} do
    conn = get(conn, url)

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["audio/mpeg; charset=utf-8"]
    assert get_resp_header(conn, "accept-ranges") == ["bytes"]
    assert conn.resp_body == @content
  end

  test "honours Range requests with 206 and content-range", %{conn: conn, url: url} do
    conn = conn |> put_req_header("range", "bytes=4-9") |> get(url)

    assert conn.status == 206
    assert get_resp_header(conn, "content-range") == ["bytes 4-9/#{byte_size(@content)}"]
    assert conn.resp_body == "MP3DAT"
  end

  test "supports open-ended and suffix ranges", %{conn: conn, url: url} do
    conn = conn |> put_req_header("range", "bytes=10-") |> get(url)
    assert conn.status == 206
    assert conn.resp_body == String.slice(@content, 10..-1//1)

    conn2 = conn |> recycle() |> put_req_header("range", "bytes=-4") |> get(url)
    assert conn2.status == 206
    assert conn2.resp_body == "6789"
  end

  test "rejects unknown files and path traversal", %{conn: conn} do
    assert get(conn, "/englishpod-audio/999.%20Nope.mp3").status == 404
    assert get(conn, "/englishpod-audio/..%2Fsecret.mp3").status == 404
    assert get(conn, "/englishpod-audio/not-an-episode.txt").status == 404
  end
end
