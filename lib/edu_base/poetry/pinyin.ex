defmodule EduBase.Poetry.Pinyin do
  @moduledoc """
  诗词拼音（数字声调，如 `chuang2`）转换为声调符号形式（`chuáng`）。

  标调规则：a/e 优先，`ou` 标在 o 上，其余标在最后一个元音上；
  轻声（5）不标调；`v` 视为 `ü`。
  """

  @marks %{
    {"a", "1"} => "ā",
    {"a", "2"} => "á",
    {"a", "3"} => "ǎ",
    {"a", "4"} => "à",
    {"e", "1"} => "ē",
    {"e", "2"} => "é",
    {"e", "3"} => "ě",
    {"e", "4"} => "è",
    {"i", "1"} => "ī",
    {"i", "2"} => "í",
    {"i", "3"} => "ǐ",
    {"i", "4"} => "ì",
    {"o", "1"} => "ō",
    {"o", "2"} => "ó",
    {"o", "3"} => "ǒ",
    {"o", "4"} => "ò",
    {"u", "1"} => "ū",
    {"u", "2"} => "ú",
    {"u", "3"} => "ǔ",
    {"u", "4"} => "ù",
    {"v", "1"} => "ǖ",
    {"v", "2"} => "ǘ",
    {"v", "3"} => "ǚ",
    {"v", "4"} => "ǜ"
  }

  @doc """
  Converts one numbered-pinyin syllable to tone marks.
  Non-syllable tokens (punctuation etc.) are returned unchanged.

  ## Examples

      iex> EduBase.Poetry.Pinyin.with_tone_marks("chuang2")
      "chuáng"

      iex> EduBase.Poetry.Pinyin.with_tone_marks("lv4")
      "lǜ"

  """
  def with_tone_marks(token) when is_binary(token) do
    case Regex.run(~r/^([a-zv]+)([1-5])$/, token) do
      [_, base, "5"] -> String.replace(base, "v", "ü")
      [_, base, tone] -> mark_vowel(base, tone)
      _ -> token
    end
  end

  defp mark_vowel(base, tone) do
    graphemes = String.graphemes(base)

    with idx when is_integer(idx) <- vowel_index(graphemes),
         marked when is_binary(marked) <- Map.get(@marks, {Enum.at(graphemes, idx), tone}) do
      graphemes |> List.replace_at(idx, marked) |> Enum.join()
    else
      _ -> base
    end
  end

  defp vowel_index(graphemes) do
    cond do
      idx = Enum.find_index(graphemes, &(&1 == "a")) -> idx
      idx = Enum.find_index(graphemes, &(&1 == "e")) -> idx
      idx = Enum.find_index(graphemes, &(&1 == "o")) -> idx
      true -> graphemes |> Enum.reverse() |> last_vowel_index(length(graphemes))
    end
  end

  defp last_vowel_index(reversed, length) do
    case Enum.find_index(reversed, &(&1 in ~w(i u v))) do
      nil -> nil
      idx -> length - 1 - idx
    end
  end
end
