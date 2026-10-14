defmodule EduBaseWeb.CoursesLive.Components do
  @moduledoc false

  # 每册一个主题色（参照新概念英语经典封面的色彩印象）
  @accents %{
    "NCE1" => %{
      badge: "bg-amber-500",
      text: "text-amber-600",
      hover_border: "hover:border-amber-400",
      soft: "bg-amber-500/10"
    },
    "NCE2" => %{
      badge: "bg-sky-600",
      text: "text-sky-600",
      hover_border: "hover:border-sky-500",
      soft: "bg-sky-600/10"
    },
    "NCE3" => %{
      badge: "bg-emerald-600",
      text: "text-emerald-600",
      hover_border: "hover:border-emerald-500",
      soft: "bg-emerald-600/10"
    },
    "NCE4" => %{
      badge: "bg-violet-600",
      text: "text-violet-600",
      hover_border: "hover:border-violet-500",
      soft: "bg-violet-600/10"
    }
  }

  @default %{
    badge: "bg-primary",
    text: "text-primary",
    hover_border: "hover:border-primary",
    soft: "bg-primary/10"
  }

  def accent(key), do: Map.get(@accents, key, @default)

  @doc """
  分册编号：`"NCE1"` → `"1"`。
  """
  def book_number(key) do
    case String.trim_leading(key || "", "NCE") do
      "" -> "·"
      number -> number
    end
  end
end
