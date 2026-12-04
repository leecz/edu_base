defmodule EduBaseWeb.MathGraphRedirectController do
  @moduledoc "将旧版数学知识图谱路径重定向到高等数学工具。"
  use EduBaseWeb, :controller

  def show(conn, params) do
    suffix = params |> Map.get("path", []) |> Enum.join("/")
    path = if suffix == "", do: "/advanced-math", else: "/advanced-math/#{suffix}"
    query = if conn.query_string == "", do: "", else: "?#{conn.query_string}"
    redirect(conn, to: path <> query)
  end
end
