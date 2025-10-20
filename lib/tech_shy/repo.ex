defmodule TechShy.Repo do
  use Ecto.Repo,
    otp_app: :tech_shy,
    adapter: Ecto.Adapters.Postgres
end
