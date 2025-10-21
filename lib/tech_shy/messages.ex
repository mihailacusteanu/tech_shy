defmodule TechShy.Messages do
  @moduledoc """
  The Messages context.

  Handles message creation, delivery, and tracking.
  """

  require Logger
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
  rescue
    error ->
      Logger.error("Failed to send text message to device #{device.id}: #{inspect(error)}")
      {:error, :database_error}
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
  rescue
    error ->
      Logger.error("Failed to send image message to device #{device.id}: #{inspect(error)}")
      {:error, :database_error}
  end

  defp create_message(attrs) do
    %Message{}
    |> Message.create_changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Lists all non-deleted messages for a device, ordered by insertion time (oldest first).

  ## Examples

      iex> list_device_messages(device)
      [%Message{}, ...]

  """
  def list_device_messages(%Device{} = device) do
    Message
    |> where([m], m.device_id == ^device.id)
    |> where([m], is_nil(m.deleted_at))
    |> order_by([m], asc: m.inserted_at)
    |> Repo.all()
  rescue
    error ->
      Logger.error("Failed to list messages for device #{device.id}: #{inspect(error)}")
      []
  end

  @doc """
  Lists messages for a device with pagination (most recent first for admin view).
  Includes both active and deleted messages.

  Returns a map with:
  - messages: List of messages
  - has_more: Boolean indicating if there are more messages

  ## Examples

      iex> list_device_messages_paginated(device, page: 1, per_page: 10)
      %{messages: [...], has_more: true}

  """
  def list_device_messages_paginated(%Device{} = device, opts \\ []) do
    page = Keyword.get(opts, :page, 1)
    per_page = Keyword.get(opts, :per_page, 10)
    offset = (page - 1) * per_page

    messages =
      Message
      |> where([m], m.device_id == ^device.id)
      |> order_by([m], desc: m.inserted_at)
      |> limit(^(per_page + 1))
      |> offset(^offset)
      |> Repo.all()

    has_more = length(messages) > per_page
    messages = Enum.take(messages, per_page)

    %{messages: messages, has_more: has_more}
  rescue
    error ->
      Logger.error("Failed to list paginated messages for device #{device.id}: #{inspect(error)}")
      %{messages: [], has_more: false}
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
  rescue
    error ->
      Logger.error("Failed to mark message #{message.id} as delivered: #{inspect(error)}")
      {:error, :database_error}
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
  rescue
    error ->
      Logger.error("Failed to mark message #{message.id} as displayed: #{inspect(error)}")
      {:error, :database_error}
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
  rescue
    error ->
      Logger.error("Failed to get message #{id}: #{inspect(error)}")
      nil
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
  rescue
    error ->
      Logger.error("Failed to count messages for device #{device.id}: #{inspect(error)}")
      0
  end

  @doc """
  Soft deletes a message by setting deleted_at timestamp.
  The message will no longer appear on the device but can be restored.

  ## Examples

      iex> delete_message(message)
      {:ok, %Message{}}

  """
  def delete_message(%Message{} = message) do
    message
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.put_change(:deleted_at, DateTime.utc_now() |> DateTime.truncate(:second))
    |> Repo.update()
  rescue
    error ->
      Logger.error("Failed to delete message #{message.id}: #{inspect(error)}")
      {:error, :database_error}
  end

  @doc """
  Restores a soft-deleted message by clearing the deleted_at timestamp.

  ## Examples

      iex> restore_message(message)
      {:ok, %Message{}}

  """
  def restore_message(%Message{} = message) do
    message
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.put_change(:deleted_at, nil)
    |> Repo.update()
  rescue
    error ->
      Logger.error("Failed to restore message #{message.id}: #{inspect(error)}")
      {:error, :database_error}
  end

  @doc """
  Checks if a message is deleted.

  ## Examples

      iex> deleted?(message)
      true

  """
  def deleted?(%Message{deleted_at: nil}), do: false
  def deleted?(%Message{deleted_at: _}), do: true
end
