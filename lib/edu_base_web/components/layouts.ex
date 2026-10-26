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

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="navbar sticky top-0 z-40 px-4 sm:px-6 lg:px-8 border-b border-base-300 bg-base-100/80 backdrop-blur">
      <div class="flex-1">
        <a href="/" class="group flex w-fit items-center gap-2.5">
          <.logo class="size-9 transition-transform duration-300 group-hover:-rotate-6 group-hover:scale-105" />
          <span class="flex flex-col leading-none">
            <span class="text-lg font-bold tracking-wide">贰柒拾</span>
            <span class="text-[0.65rem] opacity-60 tracking-widest mt-0.5 hidden sm:block">
              课外学习平台
            </span>
          </span>
        </a>
      </div>
      <div class="flex-none">
        <ul class="flex flex-column px-1 space-x-4 items-center">
          <li>
            <.button navigate={~p"/"} variant="text" size="sm">首页</.button>
          </li>
          <%= if @current_scope && @current_scope.user do %>
            <li :if={EduBase.Accounts.User.admin?(@current_scope.user)}>
              <.button navigate={~p"/admin/users"} variant="text" size="sm">管理后台</.button>
            </li>
            <li>
              <.button navigate={~p"/users/settings"} variant="text" size="sm">
                {EduBase.Accounts.User.name(@current_scope.user)}
              </.button>
            </li>
            <li>
              <.theme_toggle />
            </li>
            <li>
              <.button href={~p"/users/log-out"} method="delete" variant="text" size="sm">
                退出
              </.button>
            </li>
          <% else %>
            <li>
              <.theme_toggle />
            </li>
            <li>
              <.button navigate={~p"/users/log-in"} variant="primary" size="sm">登录</.button>
            </li>
          <% end %>
        </ul>
      </div>
    </header>

    <main class="px-4 py-10 sm:px-6 lg:px-8 bg-base-200 min-h-[calc(100vh-4rem)]">
      <div class="mx-auto max-w-[68.5rem] space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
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
