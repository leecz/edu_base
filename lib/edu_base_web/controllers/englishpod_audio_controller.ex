defmodule EduBaseWeb.EnglishpodAudioController do
  @moduledoc """
  EnglishPod 音频流式服务：直接从 `DATA_DIR/EnglishPodPlayer/mp3/` 读文件，
  支持 HTTP Range（音频拖动进度条必需）。文件不入 git、不进 Docker 镜像，
  部署时随 data volume 挂载即可。
  """
  use EduBaseWeb, :controller

  # mp3 文件名格式："1. Elementary - Difficult Customer.mp3"（编号. 标题.mp3）
  @filename_pattern ~r/^\d+\. .+\.mp3$/

  def show(conn, %{"filename" => filename}) do
    path = Path.join([data_dir(), "EnglishPodPlayer", "mp3", filename])

    if safe?(filename) and File.regular?(path) do
      serve(conn, path)
    else
      send_resp(conn, 404, "not found")
    end
  end

  defp safe?(filename) do
    filename == Path.basename(filename) and Regex.match?(@filename_pattern, filename)
  end

  defp serve(conn, path) do
    size = File.stat!(path).size

    conn =
      conn
      |> put_resp_content_type("audio/mpeg")
      |> put_resp_header("accept-ranges", "bytes")

    case range_bounds(conn, size) do
      {offset, length} ->
        conn
        |> put_resp_header("content-range", "bytes #{offset}-#{offset + length - 1}/#{size}")
        |> send_file(206, path, offset, length)

      :full ->
        send_file(conn, 200, path)
    end
  end

  # Range: bytes=start-end / bytes=start- / bytes=-suffix；无法解析时返回全文
  defp range_bounds(conn, size) do
    with [header] <- get_req_header(conn, "range"),
         [_, first, last] <- Regex.run(~r/^bytes=(\d*)-(\d*)$/, header),
         {offset, length} <- bounds(first, last, size) do
      {offset, length}
    else
      _ -> :full
    end
  end

  defp bounds("", "", _size), do: :error

  defp bounds("", last, size) do
    # 后缀形式：最后 N 字节
    n = min(String.to_integer(last), size)
    {size - n, n}
  end

  defp bounds(first, last, size) do
    offset = String.to_integer(first)
    last_byte = if last == "", do: size - 1, else: min(String.to_integer(last), size - 1)

    if offset < size and offset <= last_byte do
      {offset, last_byte - offset + 1}
    else
      :error
    end
  end

  defp data_dir, do: Application.get_env(:edu_base, :data_dir, "data")
end
