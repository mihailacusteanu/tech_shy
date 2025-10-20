defmodule TechShy.Messages do
  @moduledoc """
  The Messages context.

  Handles message creation, delivery, and tracking.
  """

  import Ecto.Query, warn: false
  alias TechShy.Repo
  alias TechShy.Messages.Message
  alias TechShy.Accounts.User
  alias TechShy.Devices.Device

  @doc """
  Sends a text message to a device.

  ## Examples

      iex> send_text(user, device, "Hello!")
      {:ok, %Message{}}

      iex> send_text(user, device, "")
      {:error, %Ecto.Changeset{}}

  """
  def send_text(%User{} = user, %Device{} = device, content) when is_binary(content) do
    create_message(%{
      type: :text,
      content: content,
      user_id: user.id,
      device_id: device.id
    })
  end

  @doc """
  Sends an image message to a device.

  The content should be a URL or path to the image.

  ## Examples

      iex> send_image(user, device, "/uploads/image.jpg")
      {:ok, %Message{}}

  """
  def send_image(%User{} = user, %Device{} = device, image_url) when is_binary(image_url) do
    create_message(%{
      type: :image,
      content: image_url,
      user_id: user.id,
      device_id: device.id
    })
  end

  defp create_message(attrs) do
    %Message{}
    |> Message.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Lists all messages for a device, ordered by insertion time (oldest first).

  ## Examples

      iex> list_device_messages(device)
      [%Message{}, ...]

  """
  def list_device_messages(%Device{} = device) do
    Message
    |> where([m], m.device_id == ^device.id)
    |> order_by([m], asc: m.inserted_at)
    |> Repo.all()
  end

  @doc """
  Marks a message as delivered.

  ## Examples

      iex> mark_delivered(message)
      {:ok, %Message{}}

  """
  def mark_delivered(%Message{} = message) do
    message
    |> Message.update_status_changeset(:delivered)
    |> Repo.update()
  end

  @doc """
  Marks a message as displayed (viewed by the user).

  ## Examples

      iex> mark_displayed(message)
      {:ok, %Message{}}

  """
  def mark_displayed(%Message{} = message) do
    message
    |> Message.update_status_changeset(:displayed)
    |> Repo.update()
  end

  @doc """
  Gets a single message by ID.

  Returns nil if the message does not exist.

  ## Examples

      iex> get_message(123)
      %Message{}

      iex> get_message(456)
      nil

  """
  def get_message(id) do
    Repo.get(Message, id)
  end

  @doc """
  Returns the count of messages for a device.

  ## Examples

      iex> count_device_messages(device)
      42

  """
  def count_device_messages(%Device{} = device) do
    Message
    |> where([m], m.device_id == ^device.id)
    |> Repo.aggregate(:count)
  end
end
