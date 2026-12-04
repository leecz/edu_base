defmodule EduBase.Decks.Deck do
  @moduledoc """
  用户自定义学习集：一组问答卡片（`custom_cards`）的集合。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "custom_decks" do
    field :title, :string
    field :description, :string

    belongs_to :user, EduBase.Accounts.User
    has_many :cards, EduBase.Decks.Card

    timestamps(type: :utc_datetime)
  end

  def changeset(deck, attrs) do
    deck
    |> cast(attrs, [:title, :description])
    |> validate_required([:title])
    |> validate_length(:title, max: 100)
    |> validate_length(:description, max: 500)
  end
end
