defmodule EduBase.Learning.Item do
  @moduledoc """
  学习项注册表：以 `(type, ref_key)` 指向现有静态资源
  （汉字/词语/英文单词/诗词/NCE 课文），用户手动「加入学习」
  或发生学习行为时才创建。

  `content_payload` 缓存展示摘要，避免复习页回查源表。
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "learning_items" do
    field :type, :string
    field :ref_key, :string
    field :content_payload, :map

    has_many :attempts, EduBase.Study.Attempt, foreign_key: :learning_item_id

    timestamps(type: :utc_datetime)
  end

  def changeset(item, attrs) do
    item
    |> cast(attrs, [:type, :ref_key, :content_payload])
    |> validate_required([:type, :ref_key])
    |> unique_constraint([:type, :ref_key])
  end
end
