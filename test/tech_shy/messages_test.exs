defmodule TechShy.MessagesTest do
  use TechShy.DataCase, async: true

  alias TechShy.Messages
  alias TechShy.Messages.Message
  alias TechShy.Devices
  alias TechShy.AccountsFixtures

  setup do
    user = AccountsFixtures.user_fixture()
    {:ok, device} = Devices.register_pending_device(Ecto.UUID.generate())
    {:ok, device} = Devices.pair_device(device, user, "Test Device")

    %{user: user, device: device}
  end

  describe "send_text/3" do
    test "creates a text message", %{user: user, device: device} do
      assert {:ok, %Message{} = message} = Messages.send_text(user, device, "Hello, World!")

      assert message.type == :text
      assert message.content == "Hello, World!"
      assert message.status == :sent
      assert message.user_id == user.id
      assert message.device_id == device.id
    end

    test "returns error with empty content", %{user: user, device: device} do
      assert {:error, changeset} = Messages.send_text(user, device, "")
      assert %{content: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "send_image/3" do
    test "creates an image message", %{user: user, device: device} do
      image_url = "/uploads/test-image.jpg"
      assert {:ok, %Message{} = message} = Messages.send_image(user, device, image_url)

      assert message.type == :image
      assert message.content == image_url
      assert message.status == :sent
      assert message.user_id == user.id
      assert message.device_id == device.id
    end

    test "returns error with empty URL", %{user: user, device: device} do
      assert {:error, changeset} = Messages.send_image(user, device, "")
      assert %{content: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "list_device_messages/1" do
    test "returns messages for a device ordered by insertion", %{user: user, device: device} do
      {:ok, msg1} = Messages.send_text(user, device, "First message")
      {:ok, msg2} = Messages.send_text(user, device, "Second message")
      {:ok, msg3} = Messages.send_image(user, device, "/uploads/image.jpg")

      messages = Messages.list_device_messages(device)

      assert length(messages) == 3
      assert [^msg1, ^msg2, ^msg3] = messages
    end

    test "returns empty list for device with no messages", %{device: device} do
      assert Messages.list_device_messages(device) == []
    end

    test "does not return messages from other devices", %{user: user, device: device} do
      {:ok, other_device} = Devices.register_pending_device(Ecto.UUID.generate())
      {:ok, other_device} = Devices.pair_device(other_device, user, "Other Device")

      {:ok, _} = Messages.send_text(user, device, "For first device")
      {:ok, _} = Messages.send_text(user, other_device, "For second device")

      messages = Messages.list_device_messages(device)
      assert length(messages) == 1
      assert hd(messages).content == "For first device"
    end
  end

  describe "mark_delivered/1" do
    test "updates message status to delivered", %{user: user, device: device} do
      {:ok, message} = Messages.send_text(user, device, "Test")
      assert message.status == :sent

      {:ok, updated_message} = Messages.mark_delivered(message)
      assert updated_message.status == :delivered
    end
  end

  describe "mark_displayed/1" do
    test "updates message status to displayed", %{user: user, device: device} do
      {:ok, message} = Messages.send_text(user, device, "Test")
      {:ok, message} = Messages.mark_delivered(message)

      {:ok, updated_message} = Messages.mark_displayed(message)
      assert updated_message.status == :displayed
    end
  end

  describe "get_message/1" do
    test "returns message by id", %{user: user, device: device} do
      {:ok, created_message} = Messages.send_text(user, device, "Find me")

      message = Messages.get_message(created_message.id)
      assert message.id == created_message.id
      assert message.content == "Find me"
    end

    test "returns nil for non-existent id" do
      assert Messages.get_message(99999) == nil
    end
  end

  describe "count_device_messages/1" do
    test "returns count of messages for a device", %{user: user, device: device} do
      assert Messages.count_device_messages(device) == 0

      {:ok, _} = Messages.send_text(user, device, "Message 1")
      {:ok, _} = Messages.send_text(user, device, "Message 2")

      assert Messages.count_device_messages(device) == 2
    end
  end
end
