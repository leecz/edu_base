defmodule EduBase.Poetry.Simplified do
  @moduledoc """
  繁体 → 简体归一化，基于 OpenCC 的 TSCharacters 字表（取第一个候选字），
  仅做字级转换。导入诗词时用它生成 `searchable` 列，
  使简体查询能命中繁体语料（如「静夜思」命中「靜夜思」）。
  """

  @external_resource "priv/opencc/TSCharacters.txt"

  @table (for line <- "priv/opencc/TSCharacters.txt" |> File.read!() |> String.split("\n"),
              line != "",
              not String.starts_with?(line, "#"),
              [trad, simps] <- [String.split(line, "\t")],
              [simp | _] <- [String.split(simps, " ", trim: true)],
              trad != simp do
            {trad, simp}
          end)
         |> Map.new()

  @doc """
  Converts traditional characters in `text` to simplified ones.
  Characters without a mapping are kept as-is.
  """
  def convert(text) when is_binary(text) do
    text
    |> String.graphemes()
    |> Enum.map_join(&Map.get(@table, &1, &1))
  end
end
