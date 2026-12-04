defmodule EduBaseWeb.IeltsMediaControllerTest do
  use EduBaseWeb.ConnCase, async: false

  setup do
    base = Path.join(System.tmp_dir!(), "ielts-media-test-#{System.unique_integer([:positive])}")

    File.mkdir_p!(Path.join(base, "word-atlas/public/atlas/img"))
    File.mkdir_p!(Path.join(base, "word-atlas/public/atlas/audio/uk"))
    File.write!(Path.join(base, "word-atlas/public/atlas/img/abandon.webp"), "webp-bytes")
    File.write!(Path.join(base, "word-atlas/public/atlas/audio/uk/abandon.mp3"), "mp3-bytes")

    old = Application.get_env(:edu_base, :data_dir)
    Application.put_env(:edu_base, :data_dir, base)

    on_exit(fn ->
      if old,
        do: Application.put_env(:edu_base, :data_dir, old),
        else: Application.delete_env(:edu_base, :data_dir)

      File.rm_rf!(base)
    end)

    :ok
  end

  test "伺服插画与音频" do
    conn = get(build_conn(), ~p"/ielts-media/img/abandon.webp")
    assert conn.status == 200
    assert ["image/webp" <> _] = get_resp_header(conn, "content-type")
    assert conn.resp_body == "webp-bytes"

    conn = get(build_conn(), ~p"/ielts-media/audio/uk/abandon.mp3")
    assert conn.status == 200
    assert ["audio/mpeg" <> _] = get_resp_header(conn, "content-type")
  end

  test "支持 Range 请求" do
    conn =
      build_conn()
      |> put_req_header("range", "bytes=0-2")
      |> get(~p"/ielts-media/audio/uk/abandon.mp3")

    assert conn.status == 206
    assert conn.resp_body == "mp3"
  end

  test "不存在的文件与非法路径返回 404" do
    assert get(build_conn(), ~p"/ielts-media/img/nope.webp").status == 404
    assert get(build_conn(), ~p"/ielts-media/audio/bad/abandon.mp3").status == 404
    assert get(build_conn(), ~p"/ielts-media/etc/passwd").status == 404
    assert get(build_conn(), "/ielts-media/img/..%2Fsecret.webp").status in [400, 404]
  end
end
