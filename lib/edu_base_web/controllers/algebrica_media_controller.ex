defmodule EduBaseWeb.AlgebricaMediaController do
  @moduledoc "伺服 Algebrica 条目引用的本地 SVG / PNG 插图。"
  use EduBaseWeb, :controller

  @content_types %{".svg" => "image/svg+xml", ".png" => "image/png"}

  def show(conn, %{"path" => segments}) do
    with true <- valid_segments?(segments),
         extension <- segments |> List.last() |> Path.extname() |> String.downcase(),
         content_type when is_binary(content_type) <- Map.get(@content_types, extension),
         path <- Path.join([EduBase.Algebrica.data_dir() | segments]),
         true <- File.regular?(path) do
      conn
      |> put_resp_content_type(content_type)
      |> put_resp_header("cache-control", "public, max-age=86400")
      |> send_file(200, path)
    else
      _ -> send_resp(conn, 404, "not found")
    end
  end

  defp valid_segments?(segments) do
    segments != [] and
      Enum.all?(segments, &(&1 not in ["", ".", ".."] and not String.contains?(&1, ["\\", "/"])))
  end
end
