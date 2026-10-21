defmodule EduBaseWeb.PhonicsController do
  @moduledoc """
  自然拼读工具：直接伺服 `DATA_DIR/phonics-app/phonics-standalone.html`
  （由 data/phonics-app/build-standalone.mjs 生成的单文件应用，CSS/JS 全内联）。
  """
  use EduBaseWeb, :controller

  def show(conn, _params) do
    path = Path.join([data_dir(), "phonics-app", "phonics-standalone.html"])

    if File.regular?(path) do
      conn
      |> put_resp_content_type("text/html")
      |> send_file(200, path)
    else
      send_resp(conn, 404, "not found")
    end
  end

  defp data_dir, do: Application.get_env(:edu_base, :data_dir, "data")
end
