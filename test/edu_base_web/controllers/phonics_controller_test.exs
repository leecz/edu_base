defmodule EduBaseWeb.PhonicsControllerTest do
  use EduBaseWeb.ConnCase, async: false

  @content "<!doctype html><html><title>自然拼读</title></html>"

  setup do
    dir =
      Path.join(System.tmp_dir!(), "phonics-test-#{System.unique_integer([:positive])}")

    app_dir = Path.join([dir, "phonics-app"])
    File.mkdir_p!(app_dir)
    File.write!(Path.join(app_dir, "phonics-standalone.html"), @content)

    previous = Application.get_env(:edu_base, :data_dir)
    Application.put_env(:edu_base, :data_dir, dir)

    on_exit(fn ->
      Application.put_env(:edu_base, :data_dir, previous)
      File.rm_rf!(dir)
    end)

    :ok
  end

  test "serves the standalone phonics app as html", %{conn: conn} do
    conn = get(conn, "/phonics")

    assert conn.status == 200
    assert get_resp_header(conn, "content-type") == ["text/html; charset=utf-8"]
    assert conn.resp_body == @content
  end

  test "returns 404 when the standalone file is missing", %{conn: conn} do
    dir = Application.get_env(:edu_base, :data_dir)
    File.rm!(Path.join([dir, "phonics-app", "phonics-standalone.html"]))

    assert get(conn, "/phonics").status == 404
  end
end
