defmodule EduBase.Ielts.Word do
  @moduledoc """
  雅思核心词条（来自词光 Word Atlas 词库，CC BY 4.0）。

  `slug` 即词条 id（小写、非字母数字转 `-`），同时是媒体文件名；
  `path_order` 是学习路径顺序（CEFR 升序，同级打散）；
  `media` 是位标志：img=1, uk=2, us=4, ex=8, ex2=16。
  """

  use Ecto.Schema
  import Ecto.Changeset
  import Bitwise, only: [&&&: 2]

  @media %{img: 1, uk: 2, us: 4, ex: 8, ex2: 16}

  schema "ielts_words" do
    field :slug, :string
    field :word, :string
    field :uk, :string
    field :us, :string
    field :senses, {:array, :map}, default: []
    field :examples, {:array, :map}, default: []
    field :collocations, {:array, :string}, default: []
    field :family, {:array, :string}, default: []
    field :synonyms, {:array, :string}, default: []
    field :antonyms, {:array, :string}, default: []
    field :tip, :string
    field :note, :string
    field :cefr, :string
    field :topic, :string
    field :media, :integer, default: 0
    field :path_order, :integer

    timestamps(type: :utc_datetime)
  end

  @doc "媒体位标志表，如 `media_flags().img`。"
  def media_flags, do: @media

  @doc "词条是否带某类媒体（如 `has_media?(word, :img)`）。"
  def has_media?(%__MODULE__{media: media}, kind) when is_atom(kind) do
    flag = Map.fetch!(@media, kind)
    (media &&& flag) != 0
  end

  def changeset(word, attrs) do
    word
    |> cast(attrs, [
      :slug,
      :word,
      :uk,
      :us,
      :senses,
      :examples,
      :collocations,
      :family,
      :synonyms,
      :antonyms,
      :tip,
      :note,
      :cefr,
      :topic,
      :media,
      :path_order
    ])
    |> validate_required([:slug, :word, :senses, :examples, :cefr, :topic, :path_order])
    |> validate_inclusion(:cefr, ~w(A1 A2 B1 B2 C1 C2))
    |> unique_constraint(:slug)
    |> unique_constraint(:path_order)
  end
end
