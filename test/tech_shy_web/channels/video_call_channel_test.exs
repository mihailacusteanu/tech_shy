defmodule TechShyWeb.VideoCallChannelTest do
  use TechShyWeb.ChannelCase

  import TechShy.AccountsFixtures
  import TechShy.DevicesFixtures

  setup do
    user = user_fixture()
    device = device_fixture(user_id: user.id, paired_at: DateTime.utc_now() |> DateTime.truncate(:second))

    {:ok, user: user, device: device}
  end

  describe "join/3" do
    test "admin can join video call channel for their paired device", %{user: user, device: device} do
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})

      assert {:ok, _, _socket} = subscribe_and_join(socket, "video_call:#{device.id}", %{})
    end

    test "admin cannot join channel for device they don't own", %{device: device} do
      other_user = user_fixture()
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(other_user.id)})

      assert {:error, %{reason: "unauthorized"}} =
        subscribe_and_join(socket, "video_call:#{device.id}", %{})
    end

    test "device can join video call channel using device_uuid", %{device: device} do
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"device_uuid" => device.uuid})

      assert {:ok, _, _socket} = subscribe_and_join(socket, "video_call:#{device.id}", %{})
    end

    test "returns error for invalid device_id (non-numeric)", %{user: user} do
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})

      assert {:error, %{reason: "invalid_device_id"}} =
        subscribe_and_join(socket, "video_call:invalid", %{})
    end

    test "returns error for invalid device_id (SQL injection attempt)", %{user: user} do
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})

      assert {:error, %{reason: "invalid_device_id"}} =
        subscribe_and_join(socket, "video_call:1'; DROP TABLE devices--", %{})
    end

    test "returns error when device_id doesn't exist", %{user: user} do
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})

      assert {:error, %{reason: "unauthorized"}} =
        subscribe_and_join(socket, "video_call:999999", %{})
    end

    test "returns error for unpaired device", %{user: user} do
      unpaired_device = device_fixture(user_id: user.id, paired_at: nil)
      {:ok, socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})

      assert {:error, %{reason: "unauthorized"}} =
        subscribe_and_join(socket, "video_call:#{unpaired_device.id}", %{})
    end

    test "returns error when neither user nor device_uuid provided" do
      assert :error = connect(TechShyWeb.UserSocket, %{})
    end
  end

  describe "handle_in/3 - signaling messages" do
    setup %{user: user, device: device} do
      {:ok, admin_socket} = connect(TechShyWeb.UserSocket, %{"current_user_id" => to_string(user.id)})
      {:ok, device_socket} = connect(TechShyWeb.UserSocket, %{"device_uuid" => device.uuid})

      {:ok, _, admin_socket} = subscribe_and_join(admin_socket, "video_call:#{device.id}", %{})
      {:ok, _, device_socket} = subscribe_and_join(device_socket, "video_call:#{device.id}", %{})

      {:ok, admin_socket: admin_socket, device_socket: device_socket}
    end

    test "call_initiated broadcasts to other participants", %{admin_socket: admin_socket} do
      push(admin_socket, "call_initiated", %{})
      assert_broadcast "call_initiated", %{}
    end

    test "call_accepted broadcasts to other participants", %{device_socket: device_socket} do
      push(device_socket, "call_accepted", %{})
      assert_broadcast "call_accepted", %{}
    end

    test "call_rejected broadcasts to other participants", %{device_socket: device_socket} do
      push(device_socket, "call_rejected", %{})
      assert_broadcast "call_rejected", %{}
    end

    test "call_ended broadcasts to all participants", %{admin_socket: admin_socket} do
      push(admin_socket, "call_ended", %{})
      assert_broadcast "call_ended", %{}
    end

    test "webrtc_offer broadcasts offer to other participant", %{admin_socket: admin_socket} do
      offer = %{"type" => "offer", "sdp" => "mock_sdp_data"}
      push(admin_socket, "webrtc_offer", %{"offer" => offer})
      assert_broadcast "webrtc_offer", %{offer: ^offer}
    end

    test "webrtc_answer broadcasts answer to other participant", %{device_socket: device_socket} do
      answer = %{"type" => "answer", "sdp" => "mock_sdp_data"}
      push(device_socket, "webrtc_answer", %{"answer" => answer})
      assert_broadcast "webrtc_answer", %{answer: ^answer}
    end

    test "ice_candidate broadcasts candidate to other participant", %{admin_socket: admin_socket} do
      candidate = %{"candidate" => "mock_ice_candidate", "sdpMid" => "0"}
      push(admin_socket, "ice_candidate", %{"candidate" => candidate})
      assert_broadcast "ice_candidate", %{candidate: ^candidate}
    end
  end
end
