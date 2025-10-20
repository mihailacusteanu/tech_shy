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

    test "displays tab navigation when device is selected", %{conn: conn, user: user} do
      # Create and pair a device
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      {:ok, _paired_device} = Devices.pair_device(device, user, "Test Device")

      # Load the dashboard
      {:ok, lv, html} = live(conn, ~p"/dashboard")

      # Should display tab navigation
      assert html =~ "Messages"
      assert html =~ "Video Call"

      # Messages tab should be active by default
      assert has_element?(lv, "button[phx-value-tab=\"messages\"].bg-blue-600")
    end

    test "switches between Messages and Video Call tabs", %{conn: conn, user: user} do
      # Create and pair a device
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      {:ok, _paired_device} = Devices.pair_device(device, user, "Test Device")

      # Load the dashboard
      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      # Initially on Messages tab - should show message form
      assert has_element?(lv, "textarea[name=\"message\"]")
      assert has_element?(lv, "button", "Send Text")
      refute has_element?(lv, "h3", "Video Call")

      # Switch to Video Call tab
      lv
      |> element("button[phx-value-tab=\"video_call\"]")
      |> render_click()

      # Should now show Video Call content
      assert has_element?(lv, "h3", "Video Call")
      assert has_element?(lv, "p", "Video calling will be available soon!")

      # Should NOT show message form
      refute has_element?(lv, "textarea[name=\"message\"]")
      refute has_element?(lv, "button", "Send Text")

      # Switch back to Messages tab
      lv
      |> element("button[phx-value-tab=\"messages\"]")
      |> render_click()

      # Should show message form again
      assert has_element?(lv, "textarea[name=\"message\"]")
      assert has_element?(lv, "button", "Send Text")
      refute has_element?(lv, "h3", "Video Call")
    end

    test "does not display tabs when no device is selected", %{conn: conn} do
      # Load the dashboard with no paired devices
      {:ok, _lv, html} = live(conn, ~p"/dashboard")

      # Should NOT display tab navigation
      refute html =~ "phx-value-tab=\"messages\""
      refute html =~ "phx-value-tab=\"video_call\""
    end

    test "Messages tab displays message history", %{conn: conn, user: user} do
      # Create and pair a device
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      {:ok, paired_device} = Devices.pair_device(device, user, "Test Device")

      # Send a message
      alias TechShy.Messages
      {:ok, _message} = Messages.send_text(user, paired_device, "Test message")

      # Load the dashboard
      {:ok, lv, _html} = live(conn, ~p"/dashboard")

      # Should be on Messages tab by default and show message history
      assert has_element?(lv, "h2", "Message History")
      assert has_element?(lv, "p", "Test message")
    end
  end
end
