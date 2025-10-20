defmodule TechShy.Storage.Local do
  @moduledoc """
  Local filesystem storage adapter.

  Stores files in a local directory outside of priv/static.
  Useful for development and testing.
  """

  @behaviour TechShy.Storage.Behaviour

  @impl true
  def put(file_path, opts \\ []) do
    upload_dir = get_upload_dir()
    filename = Keyword.get(opts, :filename) || generate_filename(file_path)
    destination = Path.join(upload_dir, filename)

    # Ensure upload directory exists
    File.mkdir_p!(upload_dir)

    case File.cp(file_path, destination) do
      :ok ->
        # Return a path that can be used to retrieve the file
        {:ok, "/uploads/#{filename}"}

      {:error, reason} ->
        {:error, reason}
    end
  end

  @impl true
  def get(key) do
    # For local storage, we just return the path
    # The actual file serving is handled by Phoenix router
    {:ok, key}
  end

  @impl true
  def delete(key) do
    # Extract filename from key (e.g., "/uploads/filename.jpg" -> "filename.jpg")
    filename = Path.basename(key)
    upload_dir = get_upload_dir()
    file_path = Path.join(upload_dir, filename)

    case File.rm(file_path) do
      :ok -> :ok
      {:error, :enoent} -> :ok  # File doesn't exist, consider it deleted
      {:error, reason} -> {:error, reason}
    end
  end

  defp get_upload_dir do
    Application.get_env(:tech_shy, :storage)[:upload_dir] || "uploads"
  end

  defp generate_filename(original_path) do
    ext = Path.extname(original_path)
    timestamp = System.system_time(:millisecond)
    random = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    "#{timestamp}-#{random}#{ext}"
  end
end
