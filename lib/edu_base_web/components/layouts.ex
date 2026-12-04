defmodule EduBaseWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use EduBaseWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  attr :wide, :boolean, default: false
  slot :inner_block, required: true

  def app(assigns) do
    user = assigns.current_scope && assigns.current_scope.user
    due_count = if user, do: EduBase.Cognitive.due_count(user), else: 0
    assigns = assign(assigns, due_count: due_count)

    ~H"""
    <div class="min-h-screen bg-base-200">
      <input type="checkbox" id="nav-sheet-toggle" class="hidden peer" />

      <aside
        id="app-sidebar"
        class="fixed inset-y-0 left-0 z-50 flex w-[230px] -translate-x-full flex-col border-r border-base-300 bg-base-100 transition-transform duration-200 peer-checked:translate-x-0 lg:translate-x-0"
      >
        <div class="flex h-16 shrink-0 items-center gap-2.5 border-b border-base-300 px-5">
          <a href="/" class="group flex items-center gap-2.5">
            <.logo class="size-8 transition-transform duration-300 group-hover:-rotate-6" />
            <span class="flex flex-col leading-none">
              <span class="text-base font-bold">贰柒拾</span>
              <span class="mt-0.5 text-[0.65rem] opacity-60">课外学习平台</span>
            </span>
          </a>
          <label
            for="nav-sheet-toggle"
            class="ml-auto cursor-pointer p-1 lg:hidden"
            aria-label="关闭菜单"
          >
            <.icon name="hero-x-mark" class="size-5" />
          </label>
        </div>
        <nav id="app-nav" phx-hook="NavActive" class="flex-1 overflow-y-auto p-3 text-sm">
          <.nav_group label="学习">
            <.nav_item href={~p"/"} icon="hero-home" label="首页" />
            <%= if @current_scope && @current_scope.user do %>
              <.nav_item
                href={~p"/review"}
                icon="hero-arrow-path"
                label="今日复习"
                badge={@due_count}
              />
              <.nav_item href={~p"/learning"} icon="hero-bookmark" label="我的学习" />
              <.nav_item href={~p"/dashboard"} icon="hero-squares-2x2" label="学习仪表盘" />
              <.nav_item href={~p"/decks"} icon="hero-rectangle-stack" label="我的学习集" />
            <% end %>
          </.nav_group>
          <.nav_group label="工具">
            <.nav_item href={~p"/dictionary/cn"} icon="hero-language" label="中文词典" />
            <.nav_item href={~p"/dictionary/en"} icon="hero-book-open" label="英文词典" />
            <.nav_item href={~p"/poetry"} icon="hero-book-open" label="诗词" />
            <.nav_item href={~p"/courses"} icon="hero-speaker-wave" label="新概念英语" />
            <.nav_item href={~p"/englishpod"} icon="hero-microphone" label="EnglishPod 365" />
            <.nav_item href={~p"/phonics"} icon="hero-megaphone" label="自然拼读" />
            <.nav_item href={~p"/math"} icon="hero-calculator" label="融会贯通 · 数学" />
            <.nav_item href={~p"/advanced-math"} icon="hero-share" label="高等数学" />
            <.nav_item href={~p"/articles"} icon="hero-document-text" label="文章阅读" />
            <.nav_item href={~p"/ielts"} icon="hero-academic-cap" label="雅思词汇" />
          </.nav_group>
          <%= if @current_scope && @current_scope.user && EduBase.Accounts.User.admin?(@current_scope.user) do %>
            <.nav_group label="管理">
              <.nav_item href={~p"/admin/users"} icon="hero-cog-6-tooth" label="管理后台" />
            </.nav_group>
          <% end %>
        </nav>
      </aside>

      <label
        for="nav-sheet-toggle"
        class="fixed inset-0 z-40 hidden bg-black/30 peer-checked:block lg:hidden"
        aria-label="关闭菜单"
      ></label>

      <div class="lg:pl-[230px]">
        <header class="sticky top-0 z-30 flex h-16 items-center gap-3 border-b border-base-300 bg-base-100 px-4 sm:px-6 lg:px-8">
          <label for="nav-sheet-toggle" class="cursor-pointer p-1 lg:hidden" aria-label="打开菜单">
            <.icon name="hero-bars-3" class="size-6" />
          </label>
          <span class="shrink-0 whitespace-nowrap text-sm font-medium">课外学习平台</span>
          <div class="ml-auto flex items-center gap-3">
            <%= if @current_scope && @current_scope.user do %>
              <.button navigate={~p"/users/settings"} variant="text" size="sm">
                {EduBase.Accounts.User.name(@current_scope.user)}
              </.button>
              <.theme_toggle />
              <.button href={~p"/users/log-out"} method="delete" variant="text" size="sm">
                退出
              </.button>
            <% else %>
              <.theme_toggle />
              <.button navigate={~p"/users/log-in"} variant="primary" size="sm">登录</.button>
            <% end %>
          </div>
        </header>

        <main class="px-4 py-8 sm:px-6 lg:px-8">
          <div class={["mx-auto space-y-4", if(@wide, do: "max-w-[90rem]", else: "max-w-[68.5rem]")]}>
            {render_slot(@inner_block)}
          </div>
        </main>
      </div>
    </div>

    <.flash_group flash={@flash} />
    """
  end

  attr :label, :string, required: true
  slot :inner_block, required: true

  defp nav_group(assigns) do
    ~H"""
    <div class="mt-5 first:mt-0">
      <p class="px-3 pb-1.5 text-xs text-base-content/45">{@label}</p>
      <div class="flex flex-col gap-0.5">{render_slot(@inner_block)}</div>
    </div>
    """
  end

  attr :href, :string, required: true
  attr :icon, :string, required: true
  attr :label, :string, required: true
  attr :badge, :integer, default: 0

  defp nav_item(assigns) do
    ~H"""
    <a
      href={@href}
      class="nav-item flex items-center gap-2.5 rounded-lg px-3 py-2 text-base-content/75 transition-colors hover:bg-base-200"
    >
      <.icon name={@icon} class="size-4 shrink-0 text-base-content/50" />
      <span class="flex-1">{@label}</span>
      <span :if={@badge > 0} class="rounded-full bg-primary/10 px-1.5 text-xs text-primary">
        {@badge}
      </span>
    </a>
    """
  end

  @doc """
  Renders the Learniverse logo: a ringed planet with an orbit ring
  and small stars, on a rounded gradient badge.
  """
  attr :class, :string, default: "size-9"

  def logo(assigns) do
    ~H"""
    <svg viewBox="0 0 48 48" fill="none" class={@class} aria-hidden="true">
      <defs>
        <linearGradient
          id="learniverse-logo-gradient"
          x1="0"
          y1="0"
          x2="48"
          y2="48"
          gradientUnits="userSpaceOnUse"
        >
          <stop offset="0" stop-color="#7c3aed" />
          <stop offset="1" stop-color="#06b6d4" />
        </linearGradient>
      </defs>
      <rect width="48" height="48" rx="12" fill="url(#learniverse-logo-gradient)" />
      <ellipse
        cx="24"
        cy="26"
        rx="13"
        ry="4.6"
        stroke="white"
        stroke-width="1.8"
        opacity="0.85"
        transform="rotate(-18 24 26)"
      />
      <circle cx="24" cy="26" r="7.5" fill="white" />
      <circle cx="21.5" cy="24" r="1.4" fill="#7c3aed" opacity="0.35" />
      <circle cx="26.5" cy="28.5" r="1" fill="#06b6d4" opacity="0.4" />
      <path
        d="M13 9.2 L13.9 12.1 L16.8 13 L13.9 13.9 L13 16.8 L12.1 13.9 L9.2 13 L12.1 12.1 Z"
        fill="white"
      />
      <circle cx="37.5" cy="12.5" r="1.5" fill="white" opacity="0.8" />
      <circle cx="12" cy="38" r="1.2" fill="white" opacity="0.6" />
    </svg>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/4 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/4 [[data-theme=sepia]_&]:left-2/4 [[data-theme=dark]_&]:left-3/4 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/4 justify-center"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
        aria-label="跟随系统主题"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/4 justify-center"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
        aria-label="浅色主题"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/4 justify-center"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="sepia"
        aria-label="护眼羊皮纸主题"
      >
        <.icon name="hero-swatch-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/4 justify-center"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
        aria-label="深色主题"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
