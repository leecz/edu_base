defmodule EduBase.Dictionary.Chinese.Pinyin do
  @moduledoc """
  Pinyin helpers: strip tone marks and tone numbers to produce the
  `pinyin_plain` form used for searching.

  `ü` is normalized to `v` (IME convention), so 「女 nǚ」 becomes `nv`.
  """

  @tone_marks %{
    "ā" => "a",
    "á" => "a",
    "ǎ" => "a",
    "à" => "a",
    "ē" => "e",
    "é" => "e",
    "ě" => "e",
    "è" => "e",
    "ī" => "i",
    "í" => "i",
    "ǐ" => "i",
    "ì" => "i",
    "ō" => "o",
    "ó" => "o",
    "ǒ" => "o",
    "ò" => "o",
    "ū" => "u",
    "ú" => "u",
    "ǔ" => "u",
    "ù" => "u",
    "ǖ" => "v",
    "ǘ" => "v",
    "ǚ" => "v",
    "ǜ" => "v",
    "ü" => "v",
    "ɡ" => "g",
    "ń" => "n",
    "ň" => "n",
    "ǹ" => "n",
    "ḿ" => "m"
  }

  @doc """
  Normalizes a pinyin string for search: lowercase, strips tone marks,
  tone numbers (1-5) and separators (spaces, apostrophes).

  ## Examples

      iex> EduBase.Dictionary.Chinese.Pinyin.to_plain("nǐ hǎo")
      "nihao"

      iex> EduBase.Dictionary.Chinese.Pinyin.to_plain("Nǚ3")
      "nv"

  """
  def to_plain(pinyin) when is_binary(pinyin) do
    pinyin
    |> String.downcase()
    |> String.replace(~r/[1-5]/, "")
    |> String.graphemes()
    |> Enum.map(&Map.get(@tone_marks, &1, &1))
    |> Enum.join()
    |> String.replace(~r/[^a-zv]/, "")
  end
end
