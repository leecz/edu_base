defmodule EduBase.Dictionary.English.Word do
  use Ecto.Schema
  import Ecto.Changeset

  schema "english_words" do
    field :word, :string
    field :phonetic, :string
    field :definition, :string
    field :translation, :string
    field :pos, :string
    field :collins, :integer
    field :oxford, :boolean, default: false
    field :tag, :string
    field :bnc, :integer
    field :frq, :integer
    field :exchange, :string

    timestamps(type: :utc_datetime)
  end

  def changeset(word, attrs) do
    word
    |> cast(attrs, [
      :word,
      :phonetic,
      :definition,
      :translation,
      :pos,
      :collins,
      :oxford,
      :tag,
      :bnc,
      :frq,
      :exchange
    ])
    |> validate_required([:word])
    |> unique_constraint(:word)
  end
end
