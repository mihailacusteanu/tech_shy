defmodule TechShyWeb.DashboardLiveTest do
  use TechShyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import TechShy.AccountsFixtures

  alias TechShy.Devices

  describe "Dashboard page" do
    setup %{conn: conn} do
      user = user_fixture()
      %{conn: log_in_user(conn, user), user: user}
    end

    test "renders dashboard page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/dashboard")

      assert html =~ "Admin Dashboard"
      assert html =~ "Pair New Device"
    end

    test "displays single navigation bar with Settings link", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/dashboard")

      # Should have Settings link in the header
      assert html =~ "Settings"
      assert html =~ "Log Out"

      # Should NOT have duplicate menu from root layout
      # The root layout has "Register" and "Log in" for unauthenticated users
      # or Settings/Logout in a simple menu - we should NOT see that duplicate menu
      refute html =~ ~r/menu menu-horizontal/
    end

    test "displays last seen timestamp for paired devices", %{conn: conn, user: user} do
      # Create and pair a device
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      {:ok, paired_device} = Devices.pair_device(device, user, "Test Device")

      # Update last_seen_at
      {:ok, _updated_device} = Devices.update_last_seen(paired_device)

      # Load the dashboard
      {:ok, _lv, html} = live(conn, ~p"/dashboard")

      # Should display the device with last seen info
      assert html =~ "Test Device"
      assert html =~ "Last seen"
    end

    test "redirects if user is not logged in", %{conn: _conn} do
      conn = build_conn()
      assert {:error, redirect} = live(conn, ~p"/dashboard")

      assert {:redirect, %{to: path}} = redirect
      assert path == ~p"/users/log-in"
    end
  end
end
