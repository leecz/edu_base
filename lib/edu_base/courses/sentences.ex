defmodule EduBase.Courses.Sentences do
  @moduledoc """
  课文逐句对照列表的 Ecto 类型：数据库 jsonb 列存 JSON 数组，
  读写均为 `[%{"time" => float, "english" => binary, "chinese" => binary}]`。
  """

  use Ecto.Type

  @impl true
  def type, do: :map

  @impl true
  def cast(list) when is_list(list), do: {:ok, list}
  def cast(_), do: :error

  @impl true
  def load(list) when is_list(list), do: {:ok, list}
  def load(_), do: :error

  @impl true
  def dump(list) when is_list(list), do: {:ok, list}
  def dump(_), do: :error
end
