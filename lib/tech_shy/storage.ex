defmodule TechShy.Storage do
  @moduledoc """
  Main storage interface using configured adapter.

  Delegates to the appropriate storage backend (Local or S3) based on configuration.
  """

  @doc """
  Stores a file and returns its URL/path.

  Uses the storage adapter configured in config files.

  ## Examples

      iex> TechShy.Storage.put("/tmp/image.jpg", filename: "my-image.jpg")
      {:ok, "/uploads/my-image.jpg"}

  """
  def put(file_path, opts \\ []) do
    adapter().put(file_path, opts)
  end

  @doc """
  Retrieves a file's content or signed URL.

  ## Examples

      iex> TechShy.Storage.get("/uploads/image.jpg")
      {:ok, "/uploads/image.jpg"}

  """
  def get(key) do
    adapter().get(key)
  end

  @doc """
  Deletes a file from storage.

  ## Examples

      iex> TechShy.Storage.delete("/uploads/image.jpg")
      :ok

  """
  def delete(key) do
    adapter().delete(key)
  end

  defp adapter do
    case Application.get_env(:tech_shy, :storage)[:adapter] do
      :local -> TechShy.Storage.Local
      :s3 -> TechShy.Storage.S3
      _ -> TechShy.Storage.Local  # Default to local
    end
  end
end
