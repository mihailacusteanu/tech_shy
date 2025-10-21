defmodule TechShy.Devices.Device do
  @moduledoc """
  Schema for devices that receive messages.

  A device represents a physical tablet that displays messages. Each device
  has a unique pairing code that is generated once and never changes.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias TechShy.Accounts.User

  @supported_languages ["en", "ro"]

  schema "devices" do
    field :uuid, :string
    field :pairing_code, :string
    field :name, :string
    field :paired_at, :utc_datetime
    field :last_seen_at, :utc_datetime
    field :language, :string, default: "en"

    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @doc """
  Returns the list of supported language codes.
  """
  def supported_languages, do: @supported_languages

  @doc """
  Changeset for creating a new device.
  Requires uuid and pairing_code.
  """
  def create_changeset(device, attrs) do
    device
    |> cast(attrs, [:uuid, :pairing_code])
    |> validate_required([:uuid, :pairing_code])
    |> validate_length(:pairing_code, is: 6)
    |> validate_format(:pairing_code, ~r/^\d{6}$/, message: "must be exactly 6 digits")
    |> unique_constraint(:uuid)
    |> unique_constraint(:pairing_code)
  end

  @doc """
  Changeset for pairing a device to a user.
  Sets user_id, paired_at, and optionally name.
  """
  def pair_changeset(device, user, name) do
    device
    |> change()
    |> put_change(:user_id, user.id)
    |> put_change(:paired_at, DateTime.utc_now() |> DateTime.truncate(:second))
    |> put_change(:name, name)
  end

  @doc """
  Changeset for updating last_seen_at timestamp.
  """
  def update_last_seen_changeset(device) do
    device
    |> change()
    |> put_change(:last_seen_at, DateTime.utc_now() |> DateTime.truncate(:second))
  end

  @doc """
  Changeset for updating device language.
  Validates that the language is one of the supported languages.
  """
  def update_language_changeset(device, language) do
    device
    |> change()
    |> put_change(:language, language)
    |> validate_required([:language])
    |> validate_inclusion(:language, @supported_languages,
      message: "must be one of: #{Enum.join(@supported_languages, ", ")}"
    )
  end
end
