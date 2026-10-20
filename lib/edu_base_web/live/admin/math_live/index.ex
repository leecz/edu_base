defmodule EduBaseWeb.Admin.MathLive.Index do
  @moduledoc """
  管理端 · 数学章节（技巧）：列表、drawer 新建/编辑、删除。
  新建/更新会同步知识图谱节点，行为与 `mix edu_base.import math_techniques` 一致。
  注意：has_qgen 的技巧由前端出题器动态出题，仅编辑元数据不会改变题目。
  """
  use EduBaseWeb, :live_view

  alias EduBase.Math
  alias EduBase.Math.Technique

  @stages ["小学", "中学", "高中"]
  @anims ~w(chicken general melon move func trip geo conic solid euler taylor numshape tree linearprog normal definite cgeo lim gtrans)

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:page_title, "数学章节")
     |> assign(:drawer_open, false)
     |> assign(:editing, nil)
     |> assign(:form, empty_form())}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, assign(socket, :techniques, Math.list_techniques())}
  end

  @impl true
  def handle_event("open_create", _params, socket) do
    next_position =
      (socket.assigns.techniques |> Enum.map(& &1.position) |> Enum.max(fn -> -1 end)) + 1

    {:noreply,
     socket
     |> assign(:drawer_open, true)
     |> assign(:editing, nil)
     |> assign(:form, empty_form(%{"position" => to_string(next_position)}))}
  end

  def handle_event("open_edit", %{"id" => id}, socket) do
    technique = Enum.find(socket.assigns.techniques, &(&1.id == String.to_integer(id)))

    {:noreply,
     socket
     |> assign(:drawer_open, true)
     |> assign(:editing, technique)
     |> assign(:form, form_for(technique))}
  end

  def handle_event("close_drawer", _params, socket) do
    {:noreply, assign(socket, :drawer_open, false)}
  end

  def handle_event("validate", %{"technique" => params}, socket) do
    {:noreply, assign(socket, :form, validate_form(params, socket.assigns.editing))}
  end

  def handle_event("save", %{"technique" => params}, socket) do
    # 编辑时 code 输入框 disabled 不提交，从原记录补回
    params =
      case socket.assigns.editing do
        nil -> params
        %Technique{} = t -> Map.put(params, "code", t.code)
      end

    case normalize(params) do
      {:ok, attrs} ->
        save(socket, attrs, params)

      {:error, message} ->
        {:noreply,
         assign(
           socket,
           :form,
           to_form(params,
             as: :technique,
             errors: [questions_text: {message, []}]
           )
         )}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    technique = Enum.find(socket.assigns.techniques, &(&1.id == String.to_integer(id)))
    {:ok, _} = Math.delete_technique(technique)

    {:noreply,
     socket
     |> assign(:techniques, Math.list_techniques())
     |> put_flash(:info, "已删除「#{technique.name}」。")}
  end

  defp save(socket, attrs, params) do
    result =
      case socket.assigns.editing do
        nil -> Math.create_technique(attrs)
        %Technique{} = technique -> Math.update_technique(technique, attrs)
      end

    case result do
      {:ok, technique} ->
        {:noreply,
         socket
         |> assign(:techniques, Math.list_techniques())
         |> assign(:drawer_open, false)
         |> assign(:editing, nil)
         |> assign(:form, empty_form())
         |> put_flash(:info, "「#{technique.name}」已保存。")}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         assign(
           socket,
           :form,
           to_form(params, as: :technique, errors: changeset_error_kw(changeset))
         )}
    end
  end

  ## 表单参数 <-> schema 字段

  defp empty_form(extra \\ %{}), do: to_form(Map.merge(%{"stage" => "小学"}, extra), as: :technique)

  defp form_for(%Technique{} = t) do
    to_form(
      %{
        "code" => t.code,
        "stage" => t.stage,
        "grade" => t.grade,
        "name" => t.name,
        "summary" => t.summary,
        "kou" => t.kou,
        "steps_text" => Enum.join(t.steps, "\n"),
        "questions_text" => Jason.encode!(t.questions, pretty: true),
        "anim" => t.anim,
        "has_qgen" => to_string(t.has_qgen),
        "position" => to_string(t.position)
      },
      as: :technique
    )
  end

  defp validate_form(params, editing) do
    case normalize(params) do
      {:ok, attrs} ->
        changeset =
          case editing do
            nil -> Technique.changeset(%Technique{}, attrs)
            %Technique{} = t -> Technique.changeset(t, attrs)
          end

        to_form(params, as: :technique, errors: changeset_error_kw(changeset))

      {:error, message} ->
        to_form(params, as: :technique, errors: [questions_text: {message, []}])
    end
  end

  defp normalize(params) do
    with {:ok, questions} <- decode_questions(params["questions_text"]) do
      {:ok,
       %{
         code: params["code"],
         stage: params["stage"],
         grade: params["grade"],
         name: params["name"],
         summary: nilify(params["summary"]),
         kou: nilify(params["kou"]),
         steps: split_lines(params["steps_text"]),
         questions: questions,
         anim: nilify(params["anim"]),
         has_qgen: params["has_qgen"] == "true",
         position: parse_int(params["position"])
       }}
    end
  end

  defp decode_questions(nil), do: {:ok, []}

  defp decode_questions(text) do
    case String.trim(text) do
      "" ->
        {:ok, []}

      trimmed ->
        case Jason.decode(trimmed) do
          {:ok, list} when is_list(list) -> {:ok, list}
          {:ok, _} -> {:error, "题库必须是 JSON 数组"}
          {:error, _} -> {:error, "题库不是合法的 JSON"}
        end
    end
  end

  defp split_lines(nil), do: []

  defp split_lines(text),
    do: text |> String.split("\n") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))

  defp nilify(nil), do: nil
  defp nilify(text), do: if(String.trim(text) == "", do: nil, else: text)

  defp parse_int(nil), do: 0

  defp parse_int(text) do
    case Integer.parse(String.trim(text)) do
      {n, _} -> n
      :error -> 0
    end
  end

  # changeset errors → to_form 的 keyword 形式（schema 字段映射回表单字段）
  defp changeset_error_kw(changeset) do
    field_map = %{steps: :steps_text, questions: :questions_text}

    Enum.map(changeset.errors, fn {field, {msg, opts}} ->
      {Map.get(field_map, field, field), {msg, opts}}
    end)
  end

  @impl true
  def render(assigns) do
    assigns =
      assigns
      |> assign(:stages, @stages)
      |> assign(:anims, @anims)

    ~H"""
    <div>
      <div class="flex flex-wrap items-center justify-between gap-4">
        <.header>
          数学章节
          <:subtitle>
            管理「融会贯通 · 数学」的技巧章节；带「随机出题」的章节题目由前端出题器生成，这里只维护元数据
          </:subtitle>
        </.header>
        <.button id="open-create-drawer" variant="primary" phx-click="open_create">
          <.icon name="hero-plus" class="size-4" /> 新建章节
        </.button>
      </div>

      <div class="mt-8 overflow-x-auto">
        <table class="table w-full" id="techniques-table">
          <thead>
            <tr>
              <th>#</th>
              <th>编码</th>
              <th>名称</th>
              <th>学段 / 年级</th>
              <th>出题</th>
              <th>操作</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={t <- @techniques} id={"technique-#{t.id}"}>
              <td class="text-base-content/50">{t.position}</td>
              <td class="font-mono text-sm">{t.code}</td>
              <td class="font-medium">{t.name}</td>
              <td>{t.stage} · {t.grade}</td>
              <td>
                <span :if={t.has_qgen} class="badge badge-primary badge-outline badge-sm">随机出题</span>
                <span :if={!t.has_qgen} class="badge badge-ghost badge-sm">
                  {length(t.questions)} 题
                </span>
              </td>
              <td class="space-x-2">
                <.button
                  id={"edit-#{t.id}"}
                  phx-click="open_edit"
                  phx-value-id={t.id}
                  class="btn btn-ghost btn-sm"
                >
                  编辑
                </.button>
                <.button
                  id={"delete-#{t.id}"}
                  phx-click="delete"
                  phx-value-id={t.id}
                  data-confirm={"确定要删除「#{t.name}」吗？对应的知识图谱节点会一并删除。"}
                  class="btn btn-ghost btn-sm text-error"
                >
                  删除
                </.button>
              </td>
            </tr>
          </tbody>
        </table>
      </div>

      <%!-- 新建/编辑 drawer --%>
      <div
        id="technique-drawer"
        phx-window-keydown="close_drawer"
        phx-key="Escape"
        class={["fixed inset-0 z-50", !@drawer_open && "pointer-events-none"]}
      >
        <div
          id="technique-drawer-overlay"
          phx-click="close_drawer"
          class={[
            "absolute inset-0 bg-black/40 transition-opacity duration-300",
            if(@drawer_open, do: "opacity-100", else: "opacity-0")
          ]}
        />
        <aside
          id="technique-drawer-panel"
          class={[
            "absolute top-0 right-0 flex h-full w-full max-w-xl flex-col bg-base-100 shadow-2xl transition-transform duration-300 ease-out",
            if(@drawer_open, do: "translate-x-0", else: "translate-x-full")
          ]}
          role="dialog"
          aria-modal="true"
          aria-label="章节编辑"
        >
          <div class="flex items-center justify-between border-b border-base-300 px-6 py-4">
            <h2 class="text-lg font-semibold">{if @editing, do: "编辑章节", else: "新建章节"}</h2>
            <.button
              id="close-technique-drawer"
              phx-click="close_drawer"
              class="btn btn-ghost btn-sm btn-circle"
              aria-label="关闭"
            >
              <.icon name="hero-x-mark" class="size-5" />
            </.button>
          </div>

          <div class="flex-1 overflow-y-auto px-6 py-6">
            <.form
              for={@form}
              id="technique-form"
              phx-change="validate"
              phx-submit="save"
              class="space-y-4"
            >
              <div class="grid gap-4 sm:grid-cols-2">
                <.input
                  field={@form[:code]}
                  type="text"
                  label="编码（唯一，如 chicken）"
                  required
                  disabled={@editing != nil}
                />
                <.input field={@form[:position]} type="number" label="排序位置" />
              </div>
              <div class="grid gap-4 sm:grid-cols-2">
                <.input field={@form[:stage]} type="select" label="学段" options={@stages} />
                <.input field={@form[:grade]} type="text" label="年级（如 一年级）" required />
              </div>
              <.input field={@form[:name]} type="text" label="名称" required />
              <.input field={@form[:summary]} type="textarea" label="一句话简介" rows={2} />
              <.input field={@form[:kou]} type="textarea" label="名师口诀" rows={2} />
              <.input
                field={@form[:steps_text]}
                type="textarea"
                label="解题步骤（每行一步）"
                rows={4}
              />
              <.input
                field={@form[:anim]}
                type="select"
                label="动画演示"
                options={[{"无", ""}] ++ Enum.map(@anims, &{&1, &1})}
              />
              <.input
                field={@form[:has_qgen]}
                type="checkbox"
                label="有随机出题器（前端动态出题）"
              />
              <.input
                field={@form[:questions_text]}
                type="textarea"
                label="静态题库（JSON 数组，可留空）"
                rows={6}
                class="font-mono text-sm"
              />
              <div class="flex gap-3 pt-2">
                <.button variant="primary" phx-disable-with="保存中..." class="flex-1">保存</.button>
                <button type="button" phx-click="close_drawer" class="btn">取消</button>
              </div>
            </.form>
          </div>
        </aside>
      </div>
    </div>
    """
  end
end
