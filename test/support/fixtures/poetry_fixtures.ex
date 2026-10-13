defmodule EduBase.PoetryFixtures do
  @moduledoc """
  Test helpers for poetry entries.
  """

  alias EduBase.Poetry.Poem
  alias EduBase.Poetry.Simplified
  alias EduBase.Repo

  def poem_fixture(attrs \\ %{}) do
    attrs = Enum.into(attrs, %{})

    content = Map.get(attrs, :content, "示例诗句")
    title = Map.get(attrs, :title, "诗#{System.unique_integer([:positive])}")
    author = Map.get(attrs, :author, "李白")

    digest =
      Map.get_lazy(attrs, :digest, fn ->
        :crypto.hash(:sha256, content <> Integer.to_string(System.unique_integer([:positive])))
        |> Base.encode16(case: :lower)
      end)

    %Poem{}
    |> Poem.changeset(%{
      title: title,
      author: author,
      collection: Map.get(attrs, :collection, "唐诗"),
      content: content,
      digest: digest,
      searchable:
        Map.get(attrs, :searchable, Simplified.convert("#{title} #{author} #{content}")),
      pinyin: Map.get(attrs, :pinyin),
      translation: Map.get(attrs, :translation),
      appreciation: Map.get(attrs, :appreciation),
      notes: Map.get(attrs, :notes)
    })
    |> Repo.insert!()
  end
end
