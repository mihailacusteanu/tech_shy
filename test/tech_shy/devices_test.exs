defmodule TechShy.DevicesTest do
  use TechShy.DataCase, async: true

  alias TechShy.Devices
  alias TechShy.Devices.Device

  describe "register_pending_device/1" do
    test "creates a device with a unique UUID and pairing code" do
      uuid = Ecto.UUID.generate()
      assert {:ok, %Device{} = device} = Devices.register_pending_device(uuid)
      assert device.uuid == uuid
      assert device.pairing_code != nil
      assert String.length(device.pairing_code) == 6
      assert device.paired_at == nil
      assert device.user_id == nil
    end

    test "returns existing device if UUID already exists" do
      uuid = Ecto.UUID.generate()
      {:ok, device1} = Devices.register_pending_device(uuid)
      {:ok, device2} = Devices.register_pending_device(uuid)

      assert device1.id == device2.id
      assert device1.pairing_code == device2.pairing_code
    end

    test "generates unique 6-digit pairing codes" do
      uuid1 = Ecto.UUID.generate()
      uuid2 = Ecto.UUID.generate()

      {:ok, device1} = Devices.register_pending_device(uuid1)
      {:ok, device2} = Devices.register_pending_device(uuid2)

      # Codes should be different (statistically)
      # Note: there's a tiny chance they could be the same, but very unlikely
      assert device1.pairing_code != device2.pairing_code
    end

    test "pairing code can start with zero" do
      # This test ensures our generation logic preserves leading zeros
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)

      assert String.match?(device.pairing_code, ~r/^\d{6}$/)
    end
  end

  describe "find_by_code/1" do
    test "returns device when code exists" do
      uuid = Ecto.UUID.generate()
      {:ok, created_device} = Devices.register_pending_device(uuid)

      found_device = Devices.find_by_code(created_device.pairing_code)
      assert found_device.id == created_device.id
    end

    test "returns nil when code does not exist" do
      assert Devices.find_by_code("999999") == nil
    end
  end

  describe "pair_device/3" do
    setup do
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      user = TechShy.AccountsFixtures.user_fixture()

      %{device: device, user: user}
    end

    test "pairs device to user with name", %{device: device, user: user} do
      assert {:ok, paired_device} = Devices.pair_device(device, user, "Mom's Tablet")

      assert paired_device.user_id == user.id
      assert paired_device.name == "Mom's Tablet"
      assert paired_device.paired_at != nil
      # Pairing code should remain unchanged
      assert paired_device.pairing_code == device.pairing_code
    end

    test "pairs device to user without name", %{device: device, user: user} do
      assert {:ok, paired_device} = Devices.pair_device(device, user, nil)

      assert paired_device.user_id == user.id
      assert paired_device.name == nil
      assert paired_device.paired_at != nil
    end

    test "returns error when device already paired to different user", %{device: device} do
      user1 = TechShy.AccountsFixtures.user_fixture()
      user2 = TechShy.AccountsFixtures.user_fixture()

      {:ok, _} = Devices.pair_device(device, user1, "First User")

      assert {:error, :already_paired} = Devices.pair_device(device, user2, "Second User")
    end

    test "allows re-pairing to same user", %{device: device, user: user} do
      {:ok, _} = Devices.pair_device(device, user, "Old Name")
      assert {:ok, paired_device} = Devices.pair_device(device, user, "New Name")

      assert paired_device.user_id == user.id
      assert paired_device.name == "New Name"
    end
  end

  describe "update_last_seen/1" do
    test "updates last_seen_at timestamp" do
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)

      assert device.last_seen_at == nil

      {:ok, updated_device} = Devices.update_last_seen(device)
      assert updated_device.last_seen_at != nil
      assert DateTime.diff(DateTime.utc_now(), updated_device.last_seen_at) < 2
    end
  end

  describe "list_user_devices/1" do
    test "returns all devices paired to a user" do
      user = TechShy.AccountsFixtures.user_fixture()

      {:ok, device1} = Devices.register_pending_device(Ecto.UUID.generate())
      {:ok, device2} = Devices.register_pending_device(Ecto.UUID.generate())
      {:ok, _device3} = Devices.register_pending_device(Ecto.UUID.generate())

      Devices.pair_device(device1, user, "Device 1")
      Devices.pair_device(device2, user, "Device 2")
      # device3 not paired

      devices = Devices.list_user_devices(user)
      assert length(devices) == 2
      assert Enum.any?(devices, fn d -> d.id == device1.id end)
      assert Enum.any?(devices, fn d -> d.id == device2.id end)
    end

    test "returns empty list when user has no devices" do
      user = TechShy.AccountsFixtures.user_fixture()
      assert Devices.list_user_devices(user) == []
    end
  end

  describe "generate_pairing_code/0" do
    test "generates a 6-digit string" do
      code = Devices.generate_pairing_code()
      assert String.length(code) == 6
      assert String.match?(code, ~r/^\d{6}$/)
    end

    test "generates different codes" do
      codes = for _ <- 1..10, do: Devices.generate_pairing_code()
      unique_codes = Enum.uniq(codes)

      # Should have at least 8 unique codes out of 10 (allowing for rare collisions)
      assert length(unique_codes) >= 8
    end
  end

  describe "update_language/2" do
    setup do
      uuid = Ecto.UUID.generate()
      {:ok, device} = Devices.register_pending_device(uuid)
      {:ok, device: device}
    end

    test "updates device language to Romanian", %{device: device} do
      assert device.language == "en"
      assert {:ok, updated_device} = Devices.update_language(device, "ro")
      assert updated_device.language == "ro"
    end

    test "updates device language to English", %{device: device} do
      # First set to Romanian
      {:ok, device} = Devices.update_language(device, "ro")
      assert device.language == "ro"

      # Then back to English
      assert {:ok, updated_device} = Devices.update_language(device, "en")
      assert updated_device.language == "en"
    end

    test "returns error for invalid language", %{device: device} do
      assert {:error, changeset} = Devices.update_language(device, "invalid")
      assert "must be one of: en, ro" in errors_on(changeset).language
    end

    test "returns error for empty language", %{device: device} do
      assert {:error, changeset} = Devices.update_language(device, "")
      assert "can't be blank" in errors_on(changeset).language
    end

    test "broadcasts language change event via PubSub", %{device: device} do
      Phoenix.PubSub.subscribe(TechShy.PubSub, "device:#{device.id}")

      {:ok, updated_device} = Devices.update_language(device, "ro")

      assert_receive %{type: :language_changed, device: ^updated_device, language: "ro"}
    end
  end

  describe "Device.supported_languages/0" do
    test "returns list of supported languages" do
      languages = Device.supported_languages()
      assert "en" in languages
      assert "ro" in languages
      assert length(languages) == 2
    end
  end
end
