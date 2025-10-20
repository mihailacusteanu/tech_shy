defmodule TechShy.Storage.S3 do
  @moduledoc """
  S3-compatible storage adapter.

  Supports AWS S3, MinIO, DigitalOcean Spaces, and other S3-compatible services.
  Requires ex_aws and ex_aws_s3 packages.
  """

  @behaviour TechShy.Storage.Behaviour

  # Note: To use this adapter, add to mix.exs:
  # {:ex_aws, "~> 2.5"},
  # {:ex_aws_s3, "~> 2.4"},
  # {:sweet_xml, "~> 0.7"},
  # {:hackney, "~> 1.18"}

  @impl true
  def put(file_path, opts \\ []) do
    _bucket = get_bucket()
    _filename = Keyword.get(opts, :filename) || generate_filename(file_path)
    _content_type = Keyword.get(opts, :content_type, guess_content_type(file_path))

    _file_binary = File.read!(file_path)

    # This will use ExAws.S3 when dependencies are added
    # For now, return an error indicating S3 is not configured
    case Application.get_env(:tech_shy, :storage)[:adapter] do
      :s3 ->
        # Placeholder for actual S3 upload
        # ExAws.S3.put_object(bucket, filename, file_binary, content_type: content_type)
        # |> ExAws.request()
        # |> case do
        #   {:ok, _} -> {:ok, build_url(bucket, filename)}
        #   {:error, reason} -> {:error, reason}
        # end

        {:error, :s3_not_implemented}

      _ ->
        {:error, :s3_not_configured}
    end
  end

  @impl true
  def get(key) do
    _bucket = get_bucket()
    # Extract filename from key
    _filename = Path.basename(key)

    # Generate a signed URL (expires in 1 hour)
    # config = ExAws.Config.new(:s3)
    # {:ok, ExAws.S3.presigned_url(config, :get, bucket, filename, expires_in: 3600)}

    {:error, :s3_not_implemented}
  end

  @impl true
  def delete(key) do
    _bucket = get_bucket()
    _filename = Path.basename(key)

    # ExAws.S3.delete_object(bucket, filename)
    # |> ExAws.request()
    # |> case do
    #   {:ok, _} -> :ok
    #   {:error, reason} -> {:error, reason}
    # end

    {:error, :s3_not_implemented}
  end

  defp get_bucket do
    Application.get_env(:tech_shy, :storage)[:bucket] || raise "S3 bucket not configured"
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

  # Placeholder for building public URLs
  # defp build_url(bucket, filename) do
  #   region = Application.get_env(:tech_shy, :storage)[:region] || "us-east-1"
  #   "https://#{bucket}.s3.#{region}.amazonaws.com/#{filename}"
  # end
end
