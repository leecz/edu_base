defmodule EduBaseWeb.Router do
  use EduBaseWeb, :router

  import EduBaseWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {EduBaseWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:edu_base, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: EduBaseWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Routes that require a logged-in user

  scope "/", EduBaseWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{EduBaseWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/review", ReviewLive, :index
      live "/learning", LearningLive.Index, :index
      live "/dashboard", DashboardLive, :index
      live "/study/sessions", StudyLive.Sessions, :index
      live "/study/sessions/:id", StudyLive.Session, :show
      live "/ielts", IeltsLive.Today, :index
      live "/ielts/atlas", IeltsLive.Atlas, :index
      live "/ielts/word/:id", IeltsLive.Word, :show
      live "/ielts/learn", IeltsLive.Learn, :index
      live "/decks", DeckLive.Index, :index
      live "/decks/:id", DeckLive.Show, :show
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  ## Admin routes (role == "admin"), double-checked by plug + on_mount

  scope "/admin", EduBaseWeb.Admin, as: :admin do
    pipe_through [:browser, :require_authenticated_user, :require_admin]

    live_session :require_admin,
      layout: {EduBaseWeb.Admin.Layouts, :app},
      on_mount: [{EduBaseWeb.UserAuth, :require_admin}] do
      live "/knowledge", KnowledgeLive.Index, :index
      live "/knowledge/:id", KnowledgeLive.Show, :show
      live "/articles", ArticleLive.Index, :index
      live "/math", MathLive.Index, :index
      live "/users", UserLive.Index, :index
      live "/imports", ImportLive.Index, :index
    end
  end

  ## Routes usable with or without login (tools are anonymous-friendly)

  scope "/", EduBaseWeb do
    pipe_through [:browser]

    get "/math/graph", MathGraphRedirectController, :show
    get "/math/graph/*path", MathGraphRedirectController, :show

    live_session :current_user,
      on_mount: [{EduBaseWeb.UserAuth, :mount_current_scope}] do
      live "/", HomeLive, :index
      live "/dictionary", DictionaryLive.Index, :index
      live "/dictionary/cn", DictionaryLive.Index, :index
      live "/dictionary/en", DictionaryLive.English.Index, :index
      live "/dictionary/zh/:query", DictionaryLive.Chinese.Show, :show
      live "/poetry", PoetryLive.Index, :index
      live "/articles", ArticlesLive.Index, :index
      live "/articles/:id", ArticlesLive.Show, :show
      live "/articles/:id/dictation", ArticlesLive.Dictation, :show
      live "/courses", CoursesLive.Index, :index
      live "/courses/:book_id", CoursesLive.Book, :show
      live "/courses/:book_id/lessons/:id", CoursesLive.Book, :lesson
      live "/courses/:book_id/lessons/:id/dictation", CoursesLive.Dictation, :show
      live "/englishpod", EnglishpodLive.Show, :index
      live "/englishpod/episodes/:id", EnglishpodLive.Show, :show
      live "/math", MathLive.Path, :index
      live "/advanced-math", MathLive.Graph, :index
      live "/advanced-math/:id", MathLive.Graph, :show
      live "/advanced-math/:id/read", MathLive.Graph, :read
      live "/math/review", MathLive.Review, :index
      live "/math/progress", MathLive.Progress, :index
      live "/math/:code", MathLive.Learn, :show
      live "/math/:code/practice", MathLive.Practice, :show
      live "/users/log-in", UserLive.Login, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete

    # EnglishPod 音频流（从 DATA_DIR 读文件，支持 Range）
    get "/englishpod-audio/:filename", EnglishpodAudioController, :show

    # 雅思词汇媒体（词光词库插画/音频，从 DATA_DIR 读文件，支持 Range）
    get "/ielts-media/*path", IeltsMediaController, :show

    # Algebrica 数学条目插图（仅 SVG / PNG）
    get "/algebrica-media/*path", AlgebricaMediaController, :show

    # 自然拼读单文件应用（从 DATA_DIR/phonics-app 伺服）
    get "/phonics", PhonicsController, :show
  end
end
