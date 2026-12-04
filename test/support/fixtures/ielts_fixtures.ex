defmodule EduBase.IeltsFixtures do
  @moduledoc """
  雅思词条测试 fixtures。
  """

  alias EduBase.Ielts.Word
  alias EduBase.Repo

  def word_fixture(attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    defaults = %{
      slug: "word-#{unique}",
      word: "word#{unique}",
      uk: "/wɜːd/",
      us: "/wɜːrd/",
      senses: [%{"pos" => "n.", "zh" => "测试词#{unique}", "en" => "a test word"}],
      examples: [%{"en" => "This is a word#{unique} example.", "zh" => "这是一条例句。"}],
      collocations: ["test word｜测试搭配"],
      family: [],
      synonyms: [],
      antonyms: [],
      tip: "",
      note: "",
      cefr: "A1",
      topic: "education",
      media: 31,
      path_order: unique
    }

    {:ok, word} =
      %Word{}
      |> Word.changeset(Map.merge(defaults, Map.new(attrs)))
      |> Repo.insert()

    word
  end
end
