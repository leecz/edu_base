defmodule EduBaseWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.

  At first glance, this module may seem daunting, but its goal is to provide
  core building blocks for your application, such as tables, forms, and
  inputs. The components consist mostly of markup and are well-documented
  with doc strings and declarative assigns. You may customize and style
  them in any way you want, based on your application growth and needs.

  The foundation for styling is Tailwind CSS, a utility-first CSS framework,
  augmented with daisyUI, a Tailwind CSS plugin that provides UI components
  and themes. Here are useful references:

    * [daisyUI](https://daisyui.com/docs/intro/) - a good place to get
      started and see the available components.

    * [Tailwind CSS](https://tailwindcss.com) - the foundational framework
      we build on. You will use it for layout, sizing, flexbox, grid, and
      spacing.

    * [Heroicons](https://heroicons.com) - see `icon/1` for usage.

    * [Phoenix.Component](https://phoenix-live-view.hexdocs.pm/Phoenix.Component.html) -
      the component system used by Phoenix. Some components, such as `<.link>`
      and `<.form>`, are defined there.

  """
  use Phoenix.Component
  use Gettext, backend: EduBaseWeb.Gettext

  alias Phoenix.LiveView.JS

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash
        id="welcome-back"
        kind={:info}
        phx-mounted={show("#welcome-back") |> JS.remove_attribute("hidden")}
        hidden
      >
        Welcome Back!
      </.flash>
  """
  attr :id, :string, doc: "the optional id of flash container"
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"

  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="toast toast-top toast-end z-50"
      {@rest}
    >
      <div class={[
        "alert w-80 sm:w-96 max-w-80 sm:max-w-96 text-wrap",
        @kind == :info && "alert-info",
        @kind == :error && "alert-error"
      ]}>
        <.icon :if={@kind == :info} name="hero-information-circle" class="size-5 shrink-0" />
        <.icon :if={@kind == :error} name="hero-exclamation-circle" class="size-5 shrink-0" />
        <div>
          <p :if={@title} class="font-semibold">{@title}</p>
          <p>{msg}</p>
        </div>
        <div class="flex-1" />
        <button type="button" class="group self-start cursor-pointer" aria-label={gettext("close")}>
          <.icon name="hero-x-mark" class="size-5 opacity-40 group-hover:opacity-70" />
        </button>
      </div>
    </div>
    """
  end

  @doc """
  Renders a button in Arco Design style: 2px 圆角、32px 标准高度、
  填充/浅填充/描边/虚线/文字五种形态，支持状态色与圆形图标按钮。

  颜色全部走主题 token（primary/error/success/warning/base-*），深色主题自适应。

  ## Examples

      <.button>取消</.button>
      <.button variant="primary" size="sm">保存</.button>
      <.button variant="outline" status="danger">删除</.button>
      <.button variant="text" circle><.icon name="hero-x-mark" class="size-4" /></.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global,
    include: ~w(href navigate patch method download name value disabled type form target)

  attr :class, :any, default: nil, doc: "追加的排版类（间距、宽度等），不用于覆盖按钮形态"

  attr :variant, :string,
    values: ~w(primary secondary soft outline dashed text),
    default: "secondary"

  attr :status, :string,
    values: [nil, "primary", "success", "warning", "danger"],
    default: nil,
    doc: "状态色；仅 primary 形态默认就是 primary 色，无需再传"

  attr :size, :string, values: ~w(xs sm md lg), default: "md"
  attr :circle, :boolean, default: false, doc: "圆形图标按钮（等宽等高）"

  slot :inner_block, required: true

  def button(%{rest: rest} = assigns) do
    assigns = assign(assigns, :classes, button_classes(assigns))

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@classes} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@classes} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  defp button_classes(assigns) do
    base = [
      "inline-flex shrink-0 select-none items-center justify-center gap-1.5 whitespace-nowrap",
      "rounded-sm font-normal transition-colors duration-150 cursor-pointer",
      "focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary",
      "disabled:cursor-not-allowed disabled:opacity-50"
    ]

    [
      base,
      button_size_class(assigns.size, assigns.circle),
      button_variant_class(assigns.variant, assigns.status),
      assigns.class
    ]
  end

  @button_sizes %{
    "xs" => "h-6 px-2 text-xs",
    "sm" => "h-7 px-3 text-xs",
    "md" => "h-8 px-4 text-sm",
    "lg" => "h-9 px-5 text-sm"
  }

  @button_circle_sizes %{
    "xs" => "size-6 text-xs",
    "sm" => "size-7 text-xs",
    "md" => "size-8 text-sm",
    "lg" => "size-9 text-sm"
  }

  defp button_size_class(size, true = _circle),
    do: Map.fetch!(@button_circle_sizes, size) <> " rounded-full px-0"

  defp button_size_class(size, false), do: Map.fetch!(@button_sizes, size)

  # 填充：主题色底 + 反色文字
  defp button_variant_class("primary", nil),
    do: "bg-primary text-primary-content hover:bg-primary/85 active:bg-primary"

  defp button_variant_class("primary", "primary"), do: button_variant_class("primary", nil)

  defp button_variant_class("primary", "success"),
    do: "bg-success text-success-content hover:bg-success/85 active:bg-success"

  defp button_variant_class("primary", "warning"),
    do: "bg-warning text-warning-content hover:bg-warning/85 active:bg-warning"

  defp button_variant_class("primary", "danger"),
    do: "bg-error text-error-content hover:bg-error/85 active:bg-error"

  # 浅填充：灰底（默认形态）
  defp button_variant_class("secondary", nil),
    do: "bg-base-200 text-base-content hover:bg-base-300"

  defp button_variant_class("secondary", "primary"),
    do: "bg-primary/10 text-primary hover:bg-primary/20"

  defp button_variant_class("secondary", "success"),
    do: "bg-success/10 text-success hover:bg-success/20"

  defp button_variant_class("secondary", "warning"),
    do: "bg-warning/10 text-warning hover:bg-warning/20"

  defp button_variant_class("secondary", "danger"), do: "bg-error/10 text-error hover:bg-error/20"

  # soft：主题色浅填充（旧默认形态的保留）
  defp button_variant_class("soft", nil), do: button_variant_class("secondary", "primary")
  defp button_variant_class("soft", status), do: button_variant_class("secondary", status)

  # 描边 / 虚线
  defp button_variant_class(variant, status) when variant in ~w(outline dashed) do
    border = if variant == "dashed", do: "border border-dashed", else: "border"

    case status do
      nil -> "#{border} border-base-300 bg-transparent text-base-content hover:bg-base-200/60"
      "primary" -> "#{border} border-primary/50 bg-transparent text-primary hover:bg-primary/10"
      "success" -> "#{border} border-success/60 bg-transparent text-success hover:bg-success/10"
      "warning" -> "#{border} border-warning/60 bg-transparent text-warning hover:bg-warning/10"
      "danger" -> "#{border} border-error/60 bg-transparent text-error hover:bg-error/10"
    end
  end

  # 文字按钮：无底无边，hover 出灰底
  defp button_variant_class("text", nil),
    do: "text-base-content/70 hover:bg-base-200/70 hover:text-base-content"

  defp button_variant_class("text", "primary"), do: "text-primary hover:bg-primary/10"
  defp button_variant_class("text", "success"), do: "text-success hover:bg-success/10"
  defp button_variant_class("text", "warning"), do: "text-warning hover:bg-warning/10"
  defp button_variant_class("text", "danger"), do: "text-error hover:bg-error/10"

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as radio, are best
  written directly in your templates.

  ## Examples

  ```heex
  <.input field={@form[:email]} type="email" />
  <.input name="my-input" errors={["oh no!"]} />
  ```

  ## Select type

  When using `type="select"`, you must pass the `options` and optionally
  a `value` to mark which option should be preselected.

  ```heex
  <.input field={@form[:user_type]} type="select" options={["Admin": "admin", "User": "user"]} />
  ```

  For more information on what kind of data can be passed to `options` see
  [`options_for_select`](https://phoenix-html.hexdocs.pm/Phoenix.HTML.Form.html#options_for_select/2).
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week hidden)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :any, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :any, default: nil, doc: "the input error class to use over defaults"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "hidden"} = assigns) do
    ~H"""
    <input type="hidden" id={@id} name={@name} value={@value} {@rest} />
    """
  end

  def input(%{type: "checkbox"} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Phoenix.HTML.Form.normalize_value("checkbox", assigns[:value])
      end)

    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <input
          type="hidden"
          name={@name}
          value="false"
          disabled={@rest[:disabled]}
          form={@rest[:form]}
        />
        <span class="label">
          <input
            type="checkbox"
            id={@id}
            name={@name}
            value="true"
            checked={@checked}
            class={@class || "checkbox checkbox-sm"}
            {@rest}
          />{@label}
        </span>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "select"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <select
          id={@id}
          name={@name}
          class={[@class || "w-full select", @errors != [] && (@error_class || "select-error")]}
          multiple={@multiple}
          {@rest}
        >
          <option :if={@prompt} value="">{@prompt}</option>
          {Phoenix.HTML.Form.options_for_select(@options, @value)}
        </select>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  def input(%{type: "textarea"} = assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <textarea
          id={@id}
          name={@name}
          class={[
            @class || "w-full textarea",
            @errors != [] && (@error_class || "textarea-error")
          ]}
          {@rest}
        >{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(assigns) do
    ~H"""
    <div class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="label mb-1">{@label}</span>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={Phoenix.HTML.Form.normalize_value(@type, @value)}
          class={[
            @class || "w-full input",
            @errors != [] && (@error_class || "input-error")
          ]}
          {@rest}
        />
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </div>
    """
  end

  # Helper used by inputs to generate form errors
  defp error(assigns) do
    ~H"""
    <p class="mt-1.5 flex gap-2 items-center text-sm text-error">
      <.icon name="hero-exclamation-circle" class="size-5" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  @doc """
  Renders a header with title.
  """
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <header class={[@actions != [] && "flex items-center justify-between gap-6", "pb-4"]}>
      <div>
        <h1 class="text-lg font-semibold leading-8">
          {render_slot(@inner_block)}
        </h1>
        <p :if={@subtitle != []} class="text-sm text-base-content/70">
          {render_slot(@subtitle)}
        </p>
      </div>
      <div class="flex-none">{render_slot(@actions)}</div>
    </header>
    """
  end

  @doc """
  Renders a side drawer（抽屉，参考 Arco Design Drawer 设计）。

  遮罩淡入、面板从侧边滑入；点击遮罩、右上角关闭按钮或按 ESC 均触发 `on_cancel`
  （通常 `JS.push` 一个事件由服务端把 `show` 置回 false）。

  ## Examples

      <.drawer id="node-drawer" show={@editing != nil} title="编辑知识点" on_cancel={JS.push("cancel_form")}>
        <.form for={@form} id="node-form" phx-submit="save">...</.form>
        <:footer>
          <.button type="button" phx-click="cancel_form" variant="text" size="sm">取消</.button>
          <.button type="submit" form="node-form" variant="primary" size="sm">保存</.button>
        </:footer>
      </.drawer>
  """
  attr :id, :string, required: true
  attr :show, :boolean, default: false, doc: "为 true 时渲染抽屉（由服务端 assign 控制）"
  attr :title, :string, default: nil
  attr :placement, :string, values: ~w(right left), default: "right"
  attr :size, :string, values: ~w(sm md lg), default: "md"
  attr :on_cancel, JS, default: %JS{}, doc: "遮罩点击 / 关闭按钮 / ESC 时执行"

  slot :inner_block, required: true, doc: "抽屉正文（可滚动区域）"
  slot :footer, doc: "底部操作区，按钮右对齐"

  def drawer(assigns) do
    ~H"""
    <div
      :if={@show}
      id={@id}
      role="dialog"
      aria-modal="true"
      phx-window-keydown={@on_cancel}
      phx-key="escape"
      class="fixed inset-0 z-50"
    >
      <div
        id={"#{@id}-mask"}
        phx-click={@on_cancel}
        class="absolute inset-0 animate-fade-in bg-black/45"
        aria-hidden="true"
      />
      <div class={[
        "absolute inset-y-0 flex w-full flex-col bg-base-100 shadow-2xl",
        @placement == "right" && "right-0 animate-drawer-in-right",
        @placement == "left" && "left-0 animate-drawer-in-left",
        @size == "sm" && "sm:max-w-xs",
        @size == "md" && "sm:max-w-md",
        @size == "lg" && "sm:max-w-2xl"
      ]}>
        <div class="flex h-13 shrink-0 items-center justify-between border-b border-base-300 px-4">
          <h2 class="text-base font-medium">{@title}</h2>
          <.button
            type="button"
            id={"#{@id}-close"}
            phx-click={@on_cancel}
            variant="text"
            size="sm"
            circle
            aria-label={gettext("close")}
          >
            <.icon name="hero-x-mark" class="size-5" />
          </.button>
        </div>
        <div class="flex-1 overflow-y-auto px-4 py-4">
          {render_slot(@inner_block)}
        </div>
        <div
          :if={@footer != []}
          class="flex shrink-0 items-center justify-end gap-3 border-t border-base-300 px-4 py-3"
        >
          {render_slot(@footer)}
        </div>
      </div>
    </div>
    """
  end

  @doc """
  Renders a table in Arco Design style: gray header, horizontal dividers
  only, row hover highlight — no vertical borders.

  ## Examples

      <.table id="users" rows={@users}>
        <:col :let={user} label="id">{user.id}</:col>
        <:col :let={user} label="username" class="font-medium">{user.username}</:col>
        <:action :let={user}>
          <.button phx-click="delete" phx-value-id={user.id}>删除</.button>
        </:action>
        <:empty>暂无数据</:empty>
      </.table>
  """
  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :row_id, :any, default: nil, doc: "the function for generating the row id"
  attr :row_click, :any, default: nil, doc: "the function for handling phx-click on each row"

  attr :row_item, :any,
    default: &Function.identity/1,
    doc: "the function for mapping each row before calling the :col and :action slots"

  slot :col, required: true do
    attr :label, :string
    attr :class, :string
  end

  slot :action, doc: "the slot for showing user actions in the last table column"
  slot :empty, doc: "rendered as a full-width row when rows is empty"

  def table(assigns) do
    assigns =
      with %{rows: %Phoenix.LiveView.LiveStream{}} <- assigns do
        assign(assigns, row_id: assigns.row_id || fn {id, _item} -> id end)
      end

    assigns =
      assign(assigns, :colspan, length(assigns.col) + if(assigns.action == [], do: 0, else: 1))

    ~H"""
    <div class="overflow-x-auto rounded-xl border border-base-300 bg-base-100">
      <table class="w-full border-collapse text-sm">
        <thead>
          <tr class="bg-base-200/60">
            <th
              :for={col <- @col}
              class="px-4 py-3 text-left text-[13px] font-medium whitespace-nowrap text-base-content/60"
            >
              {col[:label]}
            </th>
            <th
              :if={@action != []}
              class="px-4 py-3 text-left text-[13px] font-medium whitespace-nowrap text-base-content/60"
            >
              操作
            </th>
          </tr>
        </thead>
        <tbody id={@id} phx-update={is_struct(@rows, Phoenix.LiveView.LiveStream) && "stream"}>
          <tr :if={@rows == []}>
            <td colspan={@colspan} class="px-4 py-10 text-center text-base-content/50">
              {render_slot(@empty) || "暂无数据"}
            </td>
          </tr>
          <tr
            :for={row <- @rows}
            id={@row_id && @row_id.(row)}
            class="border-t border-base-200 transition-colors hover:bg-base-200/40"
          >
            <td
              :for={col <- @col}
              phx-click={@row_click && @row_click.(row)}
              class={["px-4 py-3 align-middle", col[:class], @row_click && "hover:cursor-pointer"]}
            >
              {render_slot(col, @row_item.(row))}
            </td>
            <td :if={@action != []} class="px-4 py-3 align-middle">
              <div class="flex items-center gap-2 whitespace-nowrap">
                <%= for action <- @action do %>
                  {render_slot(action, @row_item.(row))}
                <% end %>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title">{@post.title}</:item>
        <:item title="Views">{@post.views}</:item>
      </.list>
  """
  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <ul class="list">
      <li :for={item <- @item} class="list-row">
        <div class="list-col-grow">
          <div class="font-bold">{item.title}</div>
          <div>{render_slot(item)}</div>
        </div>
      </li>
    </ul>
    """
  end

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in three styles – outline, solid, and mini.
  By default, the outline style is used, but solid and mini may
  be applied by using the `-solid` and `-mini` suffix.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  Icons are extracted from the `deps/heroicons` directory and bundled within
  your compiled app.css by the plugin in `assets/vendor/heroicons.js`.

  ## Examples

      <.icon name="hero-x-mark" />
      <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
  """
  attr :name, :string, required: true
  attr :class, :any, default: "size-4"

  def icon(%{name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} />
    """
  end

  ## JS Commands

  def show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"transition-all ease-out duration-300",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95",
         "opacity-100 translate-y-0 sm:scale-100"}
    )
  end

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all ease-in duration-200", "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end

  @doc """
  Translates an error message using gettext.
  """
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(EduBaseWeb.Gettext, "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(EduBaseWeb.Gettext, "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end

  @doc """
  「加入学习 / 移出学习」切换按钮，仅登录用户可见（`learned` 为 nil 时不渲染）。
  点击后向所在 LiveView 发送 `toggle_learn` 事件，附带 `type` 与 `ref_key`。
  """
  attr :type, :string, required: true
  attr :ref_key, :string, required: true
  attr :learned, :any, required: true

  def learn_button(assigns) do
    ~H"""
    <.button
      :if={@learned != nil}
      type="button"
      id={"learn-btn-#{@type}"}
      phx-click="toggle_learn"
      phx-value-type={@type}
      phx-value-ref_key={@ref_key}
      size="sm"
      variant={if(@learned, do: "outline", else: "text")}
      status={if(@learned, do: "primary", else: nil)}
      class={!@learned && "text-base-content/60 hover:text-primary"}
    >
      <.icon
        name={if(@learned, do: "hero-bookmark-solid", else: "hero-bookmark")}
        class="size-4"
      />
      {if(@learned, do: "移出学习", else: "加入学习")}
    </.button>
    """
  end
end
