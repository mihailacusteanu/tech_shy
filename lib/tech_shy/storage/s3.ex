defmodule TechShy.Storage.S3 do
  @moduledoc """
  S3-compatible storage adapter.

  Supports AWS S3, Tigris (Fly.io), MinIO, DigitalOcean Spaces, and other S3-compatible services.
  """

  @behaviour TechShy.Storage.Behaviour

  require Logger

  @impl true
  def put(file_path, opts \\ []) do
    bucket = get_bucket()
    filename = Keyword.get(opts, :filename) || generate_filename(file_path)
    content_type = Keyword.get(opts, :content_type, guess_content_type(file_path))

    file_binary = File.read!(file_path)

    ExAws.S3.put_object(bucket, filename, file_binary,
      content_type: content_type,
      acl: :public_read
    )
    |> ExAws.request()
    |> case do
      {:ok, _} ->
        url = build_url(bucket, filename)
        Logger.info("Successfully uploaded file to S3: #{url}")
        {:ok, url}

      {:error, reason} ->
        Logger.error("Failed to upload file to S3: #{inspect(reason)}")
        {:error, reason}
    end
  rescue
    error ->
      Logger.error("Exception uploading to S3: #{inspect(error)}")
      {:error, error}
  end

  @impl true
  def get(key) do
    # For public files, just return the URL
    # For private files, generate a presigned URL
    bucket = get_bucket()
    
    # Extract filename from key (handles both "/uploads/file.jpg" and full URLs)
    filename = extract_filename(key)

    if get_config(:public_read, true) do
      {:ok, build_url(bucket, filename)}
    else
      # Generate presigned URL (expires in 1 hour)
      config = ExAws.Config.new(:s3)
      
      case ExAws.S3.presigned_url(config, :get, bucket, filename, expires_in: 3600) do
        {:ok, url} -> {:ok, url}
        error -> error
      end
    end
  end

  @impl true
  def delete(key) do
    bucket = get_bucket()
    filename = extract_filename(key)

    ExAws.S3.delete_object(bucket, filename)
    |> ExAws.request()
    |> case do
      {:ok, _} ->
        Logger.info("Successfully deleted file from S3: #{filename}")
        :ok

      {:error, reason} ->
        Logger.error("Failed to delete file from S3: #{inspect(reason)}")
        {:error, reason}
    end
  end

  defp get_bucket do
    Application.get_env(:tech_shy, :storage)[:bucket] || raise "S3 bucket not configured"
  end

  defp get_config(key, default) do
    Application.get_env(:tech_shy, :storage)[key] || default
  end

  defp extract_filename(key) do
    # Handle different key formats:
    # - "/uploads/file.jpg" -> "uploads/file.jpg"
    # - "https://endpoint.com/bucket/uploads/file.jpg" -> "uploads/file.jpg"
    # - "uploads/file.jpg" -> "uploads/file.jpg"
    
    cond do
      # Full URL - extract path after bucket name
      String.starts_with?(key, "http") ->
        uri = URI.parse(key)
        # Remove leading slash and bucket name from path
        bucket = get_bucket()
        uri.path
        |> String.trim_leading("/")
        |> String.replace_prefix("#{bucket}/", "")
      
      # Relative path with leading slash
      String.starts_with?(key, "/") ->
        String.trim_leading(key, "/")
      
      # Already a clean filename
      true ->
        key
    end
  end

  defp generate_filename(original_path) do
    ext = Path.extname(original_path)
    timestamp = System.system_time(:millisecond)
    random = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    "uploads/#{timestamp}-#{random}#{ext}"
  end

  defp guess_content_type(path) do
    case Path.extname(path) do
      ".jpg" -> "image/jpeg"
      ".jpeg" -> "image/jpeg"
      ".png" -> "image/png"
      ".gif" -> "image/gif"
      ".webp" -> "image/webp"
      _ -> "application/octet-stream"
    end
  end

  defp build_url(bucket, filename) do
    # For Tigris and other S3-compatible services, use the endpoint URL
    endpoint = Application.get_env(:ex_aws, :s3)[:host]
    
    if endpoint do
      # Custom endpoint (Tigris, MinIO, etc.)
      "https://#{endpoint}/#{bucket}/#{filename}"
    else
      # Standard AWS S3
      region = Application.get_env(:ex_aws, :s3)[:region] || "us-east-1"
      "https://#{bucket}.s3.#{region}.amazonaws.com/#{filename}"
    end
  end
end
