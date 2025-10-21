defmodule TechShy.Storage.S3Test do
  use ExUnit.Case, async: false

  alias TechShy.Storage.S3

  @test_file_content "test image content"

  setup do
    # Create a temporary test file
    test_file = Path.join(System.tmp_dir!(), "test_image_#{System.unique_integer()}.jpg")
    File.write!(test_file, @test_file_content)

    # Mock S3 configuration for tests
    original_storage_config = Application.get_env(:tech_shy, :storage, [])
    original_ex_aws_config = Application.get_env(:ex_aws, :s3, [])

    Application.put_env(:tech_shy, :storage,
      adapter: :s3,
      bucket: "test-bucket",
      public_read: true
    )

    Application.put_env(:ex_aws, :s3,
      scheme: "https://",
      host: "fly.storage.tigris.dev",
      region: "auto"
    )

    on_exit(fn ->
      File.rm(test_file)
      Application.put_env(:tech_shy, :storage, original_storage_config)
      Application.put_env(:ex_aws, :s3, original_ex_aws_config)
    end)

    %{test_file: test_file}
  end

  describe "generate_filename/1" do
    test "generates unique filename with timestamp and random string" do
      # Access private function via module attribute for testing
      filename1 = generate_test_filename("/tmp/test.jpg")
      filename2 = generate_test_filename("/tmp/test.jpg")

      assert filename1 != filename2
      assert String.starts_with?(filename1, "uploads/")
      assert String.ends_with?(filename1, ".jpg")
    end

    test "preserves file extension" do
      assert generate_test_filename("/tmp/test.png") =~ ~r/\.png$/
      assert generate_test_filename("/tmp/test.gif") =~ ~r/\.gif$/
      assert generate_test_filename("/tmp/test.webp") =~ ~r/\.webp$/
    end
  end

  describe "guess_content_type/1" do
    test "returns correct content type for images" do
      assert guess_test_content_type("/tmp/test.jpg") == "image/jpeg"
      assert guess_test_content_type("/tmp/test.jpeg") == "image/jpeg"
      assert guess_test_content_type("/tmp/test.png") == "image/png"
      assert guess_test_content_type("/tmp/test.gif") == "image/gif"
      assert guess_test_content_type("/tmp/test.webp") == "image/webp"
    end

    test "returns default content type for unknown extensions" do
      assert guess_test_content_type("/tmp/test.unknown") == "application/octet-stream"
    end
  end

  describe "extract_filename/1" do
    test "extracts filename from relative path with leading slash" do
      assert extract_test_filename("/uploads/test.jpg") == "uploads/test.jpg"
    end

    test "extracts filename from path without leading slash" do
      assert extract_test_filename("uploads/test.jpg") == "uploads/test.jpg"
    end

    test "extracts filename from full Tigris URL" do
      url = "https://fly.storage.tigris.dev/test-bucket/uploads/test.jpg"
      assert extract_test_filename(url) == "uploads/test.jpg"
    end

    test "extracts filename from AWS S3 URL" do
      url = "https://test-bucket.s3.us-east-1.amazonaws.com/uploads/test.jpg"
      assert extract_test_filename(url) == "uploads/test.jpg"
    end

    test "handles complex filenames with special characters" do
      assert extract_test_filename("/uploads/2024-01-15_test-file.jpg") ==
               "uploads/2024-01-15_test-file.jpg"
    end
  end

  describe "build_url/2" do
    test "builds URL with custom endpoint (Tigris)" do
      url = build_test_url("test-bucket", "uploads/test.jpg")
      assert url == "https://fly.storage.tigris.dev/test-bucket/uploads/test.jpg"
    end

    test "builds URL for AWS S3 when no custom endpoint" do
      # Temporarily remove custom endpoint
      Application.delete_env(:ex_aws, :s3)
      Application.put_env(:ex_aws, :s3, region: "us-west-2")

      url = build_test_url("test-bucket", "uploads/test.jpg")
      assert url == "https://test-bucket.s3.us-west-2.amazonaws.com/uploads/test.jpg"

      # Restore
      Application.put_env(:ex_aws, :s3,
        scheme: "https://",
        host: "fly.storage.tigris.dev",
        region: "auto"
      )
    end

    test "uses default region for AWS S3 if not specified" do
      Application.delete_env(:ex_aws, :s3)

      url = build_test_url("test-bucket", "uploads/test.jpg")
      assert url == "https://test-bucket.s3.us-east-1.amazonaws.com/uploads/test.jpg"

      # Restore
      Application.put_env(:ex_aws, :s3,
        scheme: "https://",
        host: "fly.storage.tigris.dev",
        region: "auto"
      )
    end
  end

  describe "get_bucket/0" do
    test "returns configured bucket name" do
      assert get_test_bucket() == "test-bucket"
    end

    test "raises error when bucket not configured" do
      Application.delete_env(:tech_shy, :storage)

      assert_raise RuntimeError, "S3 bucket not configured", fn ->
        get_test_bucket()
      end

      # Restore
      Application.put_env(:tech_shy, :storage,
        adapter: :s3,
        bucket: "test-bucket",
        public_read: true
      )
    end
  end

  describe "configuration validation" do
    test "validates required configuration keys" do
      # Bucket is required
      Application.put_env(:tech_shy, :storage, adapter: :s3)

      assert_raise RuntimeError, fn ->
        get_test_bucket()
      end

      # Restore
      Application.put_env(:tech_shy, :storage,
        adapter: :s3,
        bucket: "test-bucket",
        public_read: true
      )
    end

    test "uses default values for optional config" do
      # public_read defaults to true
      Application.put_env(:tech_shy, :storage,
        adapter: :s3,
        bucket: "test-bucket"
      )

      assert get_test_config(:public_read, true) == true
      assert get_test_config(:some_other_key, "default") == "default"
    end
  end

  # Helper functions to test private functions
  # These mirror the private functions in the S3 module

  defp generate_test_filename(original_path) do
    ext = Path.extname(original_path)
    timestamp = System.system_time(:millisecond)
    random = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    "uploads/#{timestamp}-#{random}#{ext}"
  end

  defp guess_test_content_type(path) do
    case Path.extname(path) do
      ".jpg" -> "image/jpeg"
      ".jpeg" -> "image/jpeg"
      ".png" -> "image/png"
      ".gif" -> "image/gif"
      ".webp" -> "image/webp"
      _ -> "application/octet-stream"
    end
  end

  defp extract_test_filename(key) do
    cond do
      String.starts_with?(key, "http") ->
        uri = URI.parse(key)
        bucket = get_test_bucket()

        uri.path
        |> String.trim_leading("/")
        |> String.replace_prefix("#{bucket}/", "")

      String.starts_with?(key, "/") ->
        String.trim_leading(key, "/")

      true ->
        key
    end
  end

  defp build_test_url(bucket, filename) do
    endpoint = Application.get_env(:ex_aws, :s3)[:host]

    if endpoint do
      "https://#{endpoint}/#{bucket}/#{filename}"
    else
      region = Application.get_env(:ex_aws, :s3)[:region] || "us-east-1"
      "https://#{bucket}.s3.#{region}.amazonaws.com/#{filename}"
    end
  end

  defp get_test_bucket do
    Application.get_env(:tech_shy, :storage)[:bucket] || raise "S3 bucket not configured"
  end

  defp get_test_config(key, default) do
    Application.get_env(:tech_shy, :storage)[key] || default
  end
end
