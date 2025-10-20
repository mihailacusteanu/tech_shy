defmodule TechShy.Messages.Message do
  @moduledoc """
  Schema for messages sent to devices.

  Messages can be either text or images, and track delivery status.
  """
  use Ecto.Schema
  import Ecto.Changeset

  alias TechShy.Accounts.User
  alias TechShy.Devices.Device

  @type_values [:text, :image]
  @status_values [:sent, :delivered, :displayed]

  schema "messages" do
    field :type, Ecto.Enum, values: @type_values
    field :content, :string
    field :status, Ecto.Enum, values: @status_values, default: :sent
    field :deleted_at, :utc_datetime

    belongs_to :user, User
    belongs_to :device, Device

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating a new message.
  """
  def create_changeset(message, attrs) do
    message
    |> cast(attrs, [:type, :content, :user_id, :device_id])
    |> validate_required([:type, :content, :user_id, :device_id])
    |> validate_inclusion(:type, @type_values)
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:device_id)
  end

  @doc """
  Changeset for updating message status.
  """
  def update_status_changeset(message, status) when status in @status_values do
    message
    |> change()
    |> put_change(:status, status)
  end
end
