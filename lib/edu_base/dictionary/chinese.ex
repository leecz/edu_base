defmodule EduBase.Dictionary.Chinese do
  @moduledoc """
  中文词典查询：按汉字、词语、成语、拼音（含/不含声调）搜索，
  以及单字/词语详情查询。对应 FR-CN-01~06。
  """

  import Ecto.Query, warn: false

  alias EduBase.Repo
  alias EduBase.Dictionary.Chinese.{Character, Pinyin, Word}

  @search_limit 50
  @suggest_limit 10

  ## 搜索

  @doc """
  Searches the Chinese dictionary.

  Returns `%{characters: [...], words: [...]}`:

    * CJK single character — exact character match plus related words
    * CJK multi-character — exact/prefix/similar word matches
    * Anything else — treated as pinyin (tones optional), matched against
      `pinyin_plain` of both characters and words
  """
  def search(raw_query) when is_binary(raw_query) do
    query = String.trim(raw_query)

    cond do
      query == "" ->
        %{characters: [], words: []}

      cjk?(query) ->
        %{characters: search_characters(query), words: search_words_by_cjk(query)}

      true ->
        plain = Pinyin.to_plain(query)
        %{characters: search_characters_by_pinyin(plain), words: search_words_by_pinyin(plain)}
    end
  end

  defp cjk?(query) do
    String.match?(query, ~r/^\p{Han}+$/u)
  end

  defp search_characters(query) do
    chars = String.graphemes(query)
    order = chars |> Enum.with_index() |> Map.new()

    Character
    |> where([c], c.char in ^chars)
    |> Repo.all()
    |> Enum.sort_by(&Map.fetch!(order, &1.char))
  end

  defp search_words_by_cjk(query) do
    exact =
      from w in Word,
        where: w.word == ^query,
        order_by: [asc: w.id]

    prefix =
      from w in Word,
        where: like(w.word, ^"#{query}%") and w.word != ^query,
        order_by: [asc: fragment("length(?)", w.word), asc: w.word],
        limit: ^@search_limit

    similar =
      if String.length(query) >= 2 do
        from w in Word,
          where:
            fragment("similarity(?, ?)", w.word, ^query) > 0.3 and
              not like(w.word, ^"#{query}%"),
          order_by: [desc: fragment("similarity(?, ?)", w.word, ^query)],
          limit: ^@search_limit
      else
        from w in Word, where: false
      end

    Repo.all(exact) ++ Repo.all(prefix) ++ Repo.all(similar)
  end

  defp search_characters_by_pinyin(plain) when byte_size(plain) > 0 do
    Repo.all(
      from c in Character,
        where:
          like(c.pinyin_plain, ^"%#{plain}%") or
            fragment("similarity(?, ?)", c.pinyin_plain, ^plain) > 0.4,
        order_by: [desc: fragment("similarity(?, ?)", c.pinyin_plain, ^plain), asc: c.char],
        limit: ^@search_limit
    )
  end

  defp search_characters_by_pinyin(_), do: []

  defp search_words_by_pinyin(plain) when byte_size(plain) > 0 do
    Repo.all(
      from w in Word,
        where:
          like(w.pinyin_plain, ^"%#{plain}%") or
            fragment("similarity(?, ?)", w.pinyin_plain, ^plain) > 0.4,
        order_by: [desc: fragment("similarity(?, ?)", w.pinyin_plain, ^plain), asc: w.word],
        limit: ^@search_limit
    )
  end

  defp search_words_by_pinyin(_), do: []

  @doc """
  Returns up to #{@suggest_limit} word suggestions close to the query,
  used when a search yields no results (FR-CN-06).
  """
  def suggest(raw_query) when is_binary(raw_query) do
    query = String.trim(raw_query)

    if query == "" do
      []
    else
      target = if cjk?(query), do: query, else: Pinyin.to_plain(query)

      Repo.all(
        from w in Word,
          where:
            fragment("similarity(?, ?)", w.word, ^query) > 0.15 or
              fragment("similarity(?, ?)", w.pinyin_plain, ^target) > 0.25,
          order_by: [
            desc:
              fragment(
                "greatest(similarity(?, ?), similarity(?, ?))",
                w.word,
                ^query,
                w.pinyin_plain,
                ^target
              )
          ],
          limit: ^@suggest_limit,
          select: w.word
      )
    end
  end

  ## 详情查询

  @doc """
  Fetches a single character by its glyph, e.g. `lookup_character("学")`.
  """
  def lookup_character(char) when is_binary(char) do
    Repo.get_by(Character, char: char)
  end

  @doc """
  Fetches a word or idiom entry by its exact form.
  """
  def lookup_word(word) when is_binary(word) do
    Repo.get_by(Word, word: word)
  end

  @doc """
  Lists the characters composing the word, in order, for cross-linking
  from the word detail page to each character's detail page.
  """
  def word_characters(%Word{} = word) do
    Repo.all(
      from wc in EduBase.Dictionary.Chinese.WordCharacter,
        join: c in assoc(wc, :character),
        where: wc.word_id == ^word.id,
        order_by: [asc: wc.position],
        select: c
    )
  end

  ## 笔顺数据

  @doc """
  Returns the static asset path of the stroke-order data for the
  character, or `nil` when no stroke data has been imported for it.
  """
  def stroke_data_path(char) when is_binary(char) do
    path = "/assets/strokes/#{stroke_codepoint(char)}.json"

    if File.exists?(
         Path.join([:code.priv_dir(:edu_base), "static", String.trim_leading(path, "/")])
       ) do
      path
    end
  end

  defp stroke_codepoint(<<c::utf8>>) do
    c |> Integer.to_string(16) |> String.upcase()
  end
end
