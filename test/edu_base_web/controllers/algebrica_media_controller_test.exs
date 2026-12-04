defmodule EduBaseWeb.AlgebricaMediaControllerTest do
  use EduBaseWeb.ConnCase, async: true

  test "serves an existing SVG with a cache header", %{conn: conn} do
    conn = get(conn, ~p"/algebrica-media/derivatives/svg/derivatives-1.svg")

    assert response(conn, 200) =~ "<svg"
    assert get_resp_header(conn, "content-type") |> hd() =~ "image/svg+xml"
    assert get_resp_header(conn, "cache-control") == ["public, max-age=86400"]
  end

  test "rejects markdown, missing files and traversal", %{conn: conn} do
    assert get(conn, ~p"/algebrica-media/derivatives/derivatives.md") |> response(404)
    assert get(conn, ~p"/algebrica-media/derivatives/svg/missing.svg") |> response(404)
    assert get(conn, "/algebrica-media/derivatives/../../../mix.exs") |> response(404)
  end
end
