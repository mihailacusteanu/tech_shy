defmodule TechShy.Devices do
  @moduledoc """
  The Devices context.

  Handles device management including registration, pairing, and tracking.
  """

  require Logger
  import Ecto.Query, warn: false
  alias TechShy.Repo
  alias TechShy.Devices.Device
  alias TechShy.Accounts.User

  @doc """
  Generates a unique 6-digit pairing code.

  The code is a string of exactly 6 digits and may start with 0.

  ## Examples

      iex> TechShy.Devices.generate_pairing_code()
      "012345"

  """
  def generate_pairing_code do
    # Generate a random 6-digit code
    Enum.map(1..6, fn _ -> Enum.random(0..9) end)
    |> Enum.join()
  end

  @doc """
  Registers a new device or returns existing device by UUID.

  When a device with the given UUID doesn't exist, creates a new device
  with a unique pairing code. If the device already exists, returns it
  unchanged (pairing code never regenerates).

  ## Examples

      iex> register_pending_device("some-uuid")
      {:ok, %Device{}}

  """
  def register_pending_device(uuid) do
    case Repo.get_by(Device, uuid: uuid) do
      nil ->
        create_device(uuid)

      device ->
        {:ok, device}
    end
  rescue
    error ->
      Logger.error("Failed to register/fetch device: #{inspect(error)}")
      {:error, :database_error}
  end

  defp create_device(uuid) do
    pairing_code = generate_pairing_code()

    %Device{}
    |> Device.create_changeset(%{
      uuid: uuid,
      pairing_code: pairing_code
    })
    |> Repo.insert()
    |> case do
      {:ok, device} ->
        {:ok, device}

      {:error, %Ecto.Changeset{errors: [pairing_code: {"has already been taken", _}]}} ->
        # Rare case: pairing code collision, retry with new code
        create_device(uuid)

      {:error, changeset} ->
        {:error, changeset}
    end
  end

  @doc """
  Finds a device by its pairing code.

  Returns the device if found, nil otherwise.

  ## Examples

      iex> find_by_code("123456")
      %Device{}

      iex> find_by_code("000000")
      nil

  """
  def find_by_code(code) when is_binary(code) do
    Repo.get_by(Device, pairing_code: code)
  rescue
    error ->
      Logger.error("Failed to find device by code: #{inspect(error)}")
      nil
  end

  @doc """
  Pairs a device to a user.

  Sets the user_id, paired_at timestamp, and optional device name.
  If the device is already paired to a different user, returns an error.
  Allows re-pairing to the same user (e.g., to update the name).

  ## Examples

      iex> pair_device(device, user, "Mom's Tablet")
      {:ok, %Device{}}

      iex> pair_device(already_paired_device, different_user, "Name")
      {:error, :already_paired}

  """
  def pair_device(%Device{} = device, %User{} = user, name \\ nil) do
    # Reload device to ensure we have the latest state
    device = Repo.get!(Device, device.id)

    cond do
      device.user_id == nil ->
        # Device not yet paired
        do_pair_device(device, user, name)

      device.user_id == user.id ->
        # Same user, allow re-pairing (e.g., to update name)
        do_pair_device(device, user, name)

      true ->
        # Different user
        {:error, :already_paired}
    end
  rescue
    Ecto.NoResultsError ->
      Logger.error("Device not found: #{device.id}")
      {:error, :device_not_found}

    error ->
      Logger.error("Failed to pair device: #{inspect(error)}")
      {:error, :database_error}
  end

  defp do_pair_device(device, user, name) do
    case device
         |> Device.pair_changeset(user, name)
         |> Repo.update() do
      {:ok, paired_device} = result ->
        # Broadcast pairing event so the device screen can redirect immediately
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{device.id}",
          %{type: :device_paired, device: paired_device}
        )

        result

      error ->
        error
    end
  end

  @doc """
  Updates the last_seen_at timestamp for a device.

  ## Examples

      iex> update_last_seen(device)
      {:ok, %Device{}}

  """
  def update_last_seen(%Device{} = device) do
    case device
         |> Device.update_last_seen_changeset()
         |> Repo.update() do
      {:ok, updated_device} = result ->
        # Broadcast last seen update
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{device.id}",
          %{type: :device_last_seen_updated, device: updated_device}
        )

        result

      error ->
        error
    end
  end

  @doc """
  Lists all devices paired to a specific user.

  ## Examples

      iex> list_user_devices(user)
      [%Device{}, ...]

  """
  def list_user_devices(%User{} = user) do
    Device
    |> where([d], d.user_id == ^user.id)
    |> where([d], not is_nil(d.paired_at))
    |> order_by([d], desc: d.paired_at)
    |> Repo.all()
  rescue
    error ->
      Logger.error("Failed to list user devices for user #{user.id}: #{inspect(error)}")
      []
  end

  @doc """
  Gets a single device by ID.

  Returns nil if the device does not exist.

  ## Examples

      iex> get_device(123)
      %Device{}

      iex> get_device(456)
      nil

  """
  def get_device(id) when is_integer(id) do
    Repo.get(Device, id)
  rescue
    error ->
      Logger.error("Failed to get device #{id}: #{inspect(error)}")
      nil
  end

  @doc """
  Gets a single device by UUID.

  Returns nil if the device does not exist.

  ## Examples

      iex> get_by_uuid("some-uuid")
      %Device{}

      iex> get_by_uuid("unknown-uuid")
      nil

  """
  def get_by_uuid(uuid) when is_binary(uuid) do
    Repo.get_by(Device, uuid: uuid)
  rescue
    error ->
      Logger.error("Failed to get device by UUID #{uuid}: #{inspect(error)}")
      nil
  end

  @doc """
  Updates the language setting for a device.

  Broadcasts a language change event via PubSub so the device can update in real-time.

  ## Examples

      iex> update_language(device, "ro")
      {:ok, %Device{}}

      iex> update_language(device, "invalid")
      {:error, %Ecto.Changeset{}}

  """
  def update_language(%Device{} = device, language) when is_binary(language) do
    case device
         |> Device.update_language_changeset(language)
         |> Repo.update() do
      {:ok, updated_device} = result ->
        # Broadcast language change event so the device can update in real-time
        Phoenix.PubSub.broadcast(
          TechShy.PubSub,
          "device:#{device.id}",
          %{type: :language_changed, device: updated_device, language: language}
        )

        result

      error ->
        error
    end
  rescue
    error ->
      Logger.error("Failed to update language for device #{device.id}: #{inspect(error)}")
      {:error, :database_error}
  end
end
