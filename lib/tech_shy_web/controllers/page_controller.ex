defmodule TechShyWeb.PageController do
  use TechShyWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
