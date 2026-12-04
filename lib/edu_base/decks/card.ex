defmodule EduBase.Decks.Card do
  @moduledoc """
  学习集里的问答卡片：正面提问、背面答案，可选备注。
  `(deck_id, front)` 唯一，作为批量导入的幂等键。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "custom_cards" do
    field :front, :string
    field :back, :string
    field :note, :string

    belongs_to :deck, EduBase.Decks.Deck

    timestamps(type: :utc_datetime)
  end

  def changeset(card, attrs) do
    card
    |> cast(attrs, [:front, :back, :note])
    |> validate_required([:front, :back])
    # front 是唯一索引的一部分，限制长度避免超出索引行大小上限
    |> validate_length(:front, max: 500)
    |> validate_length(:back, max: 2000)
    |> validate_length(:note, max: 2000)
    |> unique_constraint([:deck_id, :front], name: :custom_cards_deck_front_index)
  end
end
