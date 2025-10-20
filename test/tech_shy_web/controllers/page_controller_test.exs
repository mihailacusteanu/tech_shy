defmodule TechShyWeb.PageControllerTest do
  use TechShyWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Welcome to TechShy"
  end
end
