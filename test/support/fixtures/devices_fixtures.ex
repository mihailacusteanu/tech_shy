defmodule TechShy.DevicesFixtures do
  @moduledoc """
  This module defines test helpers for creating
  entities via the `TechShy.Devices` context.
  """

  alias TechShy.Repo
  alias TechShy.Devices.Device

  @doc """
  Generate a device.
  """
  def device_fixture(attrs \\ %{}) do
    defaults = %{
      uuid: Ecto.UUID.generate(),
      pairing_code: generate_pairing_code(),
      name: "Test Device",
      paired_at: nil,
      user_id: nil
    }

    device_attrs = Enum.into(attrs, defaults)

    device =
      %Device{
        uuid: device_attrs.uuid,
        pairing_code: device_attrs.pairing_code,
        name: device_attrs.name,
        paired_at: device_attrs.paired_at,
        user_id: device_attrs.user_id
      }
      |> Repo.insert!()

    device
  end

  defp generate_pairing_code do
    Enum.random(100_000..999_999) |> to_string()
  end
end
