defmodule TechShyWeb.Plugs.DeviceSession do
  @moduledoc """
  Plug to ensure device UUID is stored in session for tablet devices.
  """
  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_session(conn, :device_uuid) do
      nil ->
        # Generate and store new device UUID
        device_uuid = Ecto.UUID.generate()
        put_session(conn, :device_uuid, device_uuid)

      _uuid ->
        conn
    end
  end
end
