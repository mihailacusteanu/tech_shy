defmodule TechShyWeb.Router do
  use TechShyWeb, :router

  import TechShyWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {TechShyWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
    plug TechShyWeb.Plugs.DeviceSession
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", TechShyWeb do
    pipe_through :browser

    live "/", PageLive, :home
    get "/uploads/:filename", UploadController, :show
  end

  # Device routes (no navigation bar for elderly users)
  scope "/tech-shy", TechShyWeb do
    pipe_through :browser

    live_session :device,
      root_layout: {TechShyWeb.Layouts, :device_root},
      layout: false do
      live "/", TechShyLive, :pair
      live "/messages", TechShyMessagesLive, :show
    end
  end

  # Other scopes may use custom stacks.
  # scope "/api", TechShyWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:tech_shy, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: TechShyWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", TechShyWeb do
    pipe_through [:browser, :require_authenticated_user]

    live_session :require_authenticated_user,
      on_mount: [{TechShyWeb.UserAuth, :require_authenticated}] do
      live "/users/settings", UserLive.Settings, :edit
      live "/users/settings/confirm-email/:token", UserLive.Settings, :confirm_email
    end

    # Admin dashboard with custom layout (no duplicate navigation)
    live_session :admin_dashboard,
      root_layout: {TechShyWeb.Layouts, :admin_root},
      on_mount: [{TechShyWeb.UserAuth, :require_authenticated}] do
      live "/dashboard", DashboardLive, :index
    end

    post "/users/update-password", UserSessionController, :update_password
  end

  scope "/", TechShyWeb do
    pipe_through [:browser]

    live_session :current_user,
      on_mount: [{TechShyWeb.UserAuth, :mount_current_scope}] do
      live "/users/register", UserLive.Registration, :new
      live "/users/log-in", UserLive.Login, :new
      live "/users/log-in/:token", UserLive.Confirmation, :new
    end

    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
  end
end
