defmodule TechShy.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      TechShyWeb.Telemetry,
      TechShy.Repo,
      {DNSCluster, query: Application.get_env(:tech_shy, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: TechShy.PubSub},
      # Start rate limiter for WebRTC channels
      TechShyWeb.Channels.RateLimiter,
      # Start a worker by calling: TechShy.Worker.start_link(arg)
      # {TechShy.Worker, arg},
      # Start to serve requests, typically the last entry
      TechShyWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: TechShy.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    TechShyWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
