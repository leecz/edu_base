defmodule EduBaseWeb.IeltsMediaController do
  @moduledoc """
  雅思词汇媒体流式服务：直接从 `DATA_DIR/word-atlas/public/atlas/` 读文件，
  支持 HTTP Range（音频拖动进度条必需）。文件不入 git、不进 Docker 镜像，
  部署时随 data volume 挂载即可。

  允许的路径：

  - `img/{slug}.webp`    插画大图（512px）
  - `thumb/{slug}.webp`  缩略图（256px）
  - `audio/{uk|us|ex|ex2}/{slug}.mp3`  单词发音与例句朗读
  """
  use EduBaseWeb, :controller

  @slug_pattern ~r/^[a-z0-9-]+$/
  @audio_kinds ~w(uk us ex ex2)

  def show(conn, %{"path" => path}) do
    case resolve(path) do
      {:ok, file_path, content_type} -> serve(conn, file_path, content_type)
      :error -> send_resp(conn, 404, "not found")
    end
  end

  defp resolve(["img", file]), do: media_file(["img", file], ".webp", "image/webp")
  defp resolve(["thumb", file]), do: media_file(["thumb", file], ".webp", "image/webp")

  defp resolve(["audio", kind, file]) when kind in @audio_kinds,
    do: media_file(["audio", kind, file], ".mp3", "audio/mpeg")

  defp resolve(_), do: :error

  defp media_file(segments, ext, content_type) do
    file = List.last(segments)
    slug = Path.basename(file, ext)

    if Path.extname(file) == ext and Regex.match?(@slug_pattern, slug) do
      path = Path.join([atlas_dir() | segments])

      if File.regular?(path) do
        {:ok, path, content_type}
      else
        :error
      end
    else
      :error
    end
  end

  defp serve(conn, path, content_type) do
    size = File.stat!(path).size

    conn =
      conn
      |> put_resp_content_type(content_type)
      |> put_resp_header("accept-ranges", "bytes")
      |> put_resp_header("cache-control", "public, max-age=86400")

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

  defp atlas_dir do
    Path.join([
      Application.get_env(:edu_base, :data_dir, "data"),
      "word-atlas",
      "public",
      "atlas"
    ])
  end
end
