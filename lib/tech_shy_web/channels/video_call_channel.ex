defmodule TechShyWeb.VideoCallChannel do
  @moduledoc """
  Channel for WebRTC signaling between admin dashboard and tablet devices.

  Handles:
  - Call initiation (admin -> tablet)
  - Call acceptance/rejection (tablet -> admin)
  - WebRTC offer/answer exchange
  - ICE candidate exchange
  - Call termination
  """
  use TechShyWeb, :channel

  @doc """
  Join the video call channel for a specific device.

  Topic format: "video_call:<device_id>"

  Only authenticated users (admin) or the paired device can join.
  """
  def join("video_call:" <> device_id_str, _payload, socket) do
    # Safely parse device_id, return error if invalid
    with {:ok, device_id} <- parse_device_id(device_id_str) do
      # Check if the user is authenticated (admin) or if this is the device
      cond do
        # Admin user joining
        socket.assigns[:current_user] && has_device_access?(socket.assigns.current_user, device_id) ->
          {:ok, assign(socket, :device_id, device_id)}

        # Device joining via session
        socket.assigns[:device_uuid] && owns_device?(socket.assigns.device_uuid, device_id) ->
          {:ok, assign(socket, :device_id, device_id)}

        true ->
          {:error, %{reason: "unauthorized"}}
      end
    else
      {:error, :invalid_device_id} ->
        {:error, %{reason: "invalid_device_id"}}
    end
  end

  # Handle call initiation from admin
  def handle_in("call_initiated", _payload, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "call_initiated", %{})

        # Also broadcast via PubSub so LiveView can update
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.device_id}",
          {:incoming_call, %{}}
        )

        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle call acceptance from tablet
  def handle_in("call_accepted", _payload, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "call_accepted", %{})

        # Broadcast via PubSub
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.device_id}",
          {:call_accepted, %{}}
        )

        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle call rejection from tablet
  def handle_in("call_rejected", _payload, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "call_rejected", %{})

        # Broadcast via PubSub
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.device_id}",
          {:call_rejected, %{}}
        )

        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle call termination from either side
  def handle_in("call_ended", _payload, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast!(socket, "call_ended", %{})

        # Broadcast via PubSub
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{socket.assigns.device_id}",
          {:call_ended, %{}}
        )

        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle WebRTC offer from admin
  def handle_in("webrtc_offer", %{"offer" => offer}, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "webrtc_offer", %{offer: offer})
        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle WebRTC answer from tablet
  def handle_in("webrtc_answer", %{"answer" => answer}, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "webrtc_answer", %{answer: answer})
        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Handle ICE candidate exchange
  def handle_in("ice_candidate", %{"candidate" => candidate}, socket) do
    case check_rate_limit(socket) do
      :ok ->
        broadcast_from!(socket, "ice_candidate", %{candidate: candidate})
        {:noreply, socket}

      {:error, :rate_limited} ->
        {:reply, {:error, %{reason: "rate_limited"}}, socket}
    end
  end

  # Private helper functions

  defp check_rate_limit(socket) do
    # Create a unique key per device channel
    key = "video_call:#{socket.assigns.device_id}"

    # 100 messages per minute (default from RateLimiter)
    TechShyWeb.Channels.RateLimiter.check_rate(key)
  end

  defp parse_device_id(device_id_str) do
    case Integer.parse(device_id_str) do
      {device_id, ""} when device_id > 0 ->
        {:ok, device_id}

      _ ->
        {:error, :invalid_device_id}
    end
  end

  defp has_device_access?(user, device_id) do
    alias TechShy.Devices

    case Devices.get_device(device_id) do
      nil -> false
      device -> device.user_id == user.id && device.paired_at != nil
    end
  end

  defp owns_device?(device_uuid, device_id) do
    alias TechShy.Devices

    case Devices.get_by_uuid(device_uuid) do
      nil -> false
      device -> device.id == device_id
    end
  end
end
