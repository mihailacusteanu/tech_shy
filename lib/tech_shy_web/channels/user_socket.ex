defmodule TechShyWeb.UserSocket do
  use Phoenix.Socket

  # Channels
  channel "video_call:*", TechShyWeb.VideoCallChannel

  @impl true
  def connect(%{"current_user_id" => user_id}, socket, _connect_info) when is_binary(user_id) do
    # Admin user connecting
    case TechShy.Accounts.get_user(String.to_integer(user_id)) do
      nil -> :error
      user -> {:ok, assign(socket, :current_user, user)}
    end
  end

  def connect(%{"device_uuid" => device_uuid}, socket, _connect_info) when is_binary(device_uuid) do
    # Device connecting
    {:ok, assign(socket, :device_uuid, device_uuid)}
  end

  def connect(_params, _socket, _connect_info) do
    :error
  end

  @impl true
  def id(socket) do
    cond do
      socket.assigns[:current_user] ->
        "user_socket:#{socket.assigns.current_user.id}"

      socket.assigns[:device_uuid] ->
        "device_socket:#{socket.assigns.device_uuid}"

      true ->
        nil
    end
  end
end
