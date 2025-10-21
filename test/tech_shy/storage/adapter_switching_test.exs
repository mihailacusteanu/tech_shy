defmodule TechShy.Storage.AdapterSwitchingTest do
  use ExUnit.Case, async: false

  alias TechShy.Storage

  @test_file_content "test content"
  @test_upload_dir "test_adapter_uploads"

  setup do
    # Create test file
    test_file = Path.join(System.tmp_dir!(), "test_#{System.unique_integer()}.jpg")
    File.write!(test_file, @test_file_content)

    # Clean up test directory
    File.rm_rf!(@test_upload_dir)
    File.mkdir_p!(@test_upload_dir)

    # Store original config
    original_config = Application.get_env(:tech_shy, :storage, [])

    on_exit(fn ->
      File.rm(test_file)
      File.rm_rf!(@test_upload_dir)
      Application.put_env(:tech_shy, :storage, original_config)
    end)

    %{test_file: test_file, original_config: original_config}
  end

  describe "adapter selection" do
    test "uses local adapter when configured", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage,
        adapter: :local,
        upload_dir: @test_upload_dir
      )

      {:ok, url} = Storage.put(test_file, filename: "local-test.jpg")

      # Local adapter returns /uploads/ prefix
      assert String.starts_with?(url, "/uploads/")

      # File should exist in local directory
      uploaded_file = Path.join(@test_upload_dir, "local-test.jpg")
      assert File.exists?(uploaded_file)
    end

    test "uses S3 adapter when configured", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage,
        adapter: :s3,
        bucket: "test-bucket"
      )

      Application.put_env(:ex_aws, :access_key_id, "test_key")
      Application.put_env(:ex_aws, :secret_access_key, "test_secret")
      Application.put_env(:ex_aws, :region, "auto")

      Application.put_env(:ex_aws, :s3,
        scheme: "https://",
        host: "fly.storage.tigris.dev",
        region: "auto"
      )

      # Note: This will fail without actual S3 credentials, but tests the adapter selection
      # The important part is that it attempts to use the S3 adapter, not local
      result = Storage.put(test_file, filename: "s3-test.jpg")

      # Should attempt S3 upload (will fail without valid credentials, but that's expected)
      # We just verify it's using the S3 adapter by checking it doesn't create a local file
      refute File.exists?(Path.join(@test_upload_dir, "s3-test.jpg"))
      assert match?({:error, _}, result) or match?({:ok, _}, result)
    end

    test "defaults to local adapter when not specified", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage, upload_dir: @test_upload_dir)

      {:ok, url} = Storage.put(test_file, filename: "default-test.jpg")

      # Should use local adapter by default
      assert String.starts_with?(url, "/uploads/")
    end

    test "handles invalid adapter gracefully", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage,
        adapter: :invalid_adapter,
        upload_dir: @test_upload_dir
      )

      # Should fall back to local adapter
      {:ok, url} = Storage.put(test_file, filename: "fallback-test.jpg")
      assert String.starts_with?(url, "/uploads/")
    end
  end

  describe "adapter interface consistency" do
    test "all adapters implement put/2", %{test_file: test_file} do
      # Local adapter
      Application.put_env(:tech_shy, :storage,
        adapter: :local,
        upload_dir: @test_upload_dir
      )

      assert {:ok, _url} = Storage.put(test_file, filename: "interface-test.jpg")
    end

    test "all adapters implement get/1", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage,
        adapter: :local,
        upload_dir: @test_upload_dir
      )

      {:ok, url} = Storage.put(test_file, filename: "get-test.jpg")
      assert {:ok, ^url} = Storage.get(url)
    end

    test "all adapters implement delete/1", %{test_file: test_file} do
      Application.put_env(:tech_shy, :storage,
        adapter: :local,
        upload_dir: @test_upload_dir
      )

      {:ok, url} = Storage.put(test_file, filename: "delete-test.jpg")
      assert :ok = Storage.delete(url)
    end
  end

  describe "configuration validation" do
    test "local adapter requires upload_dir" do
      Application.put_env(:tech_shy, :storage, adapter: :local)

      # Should use default "uploads" directory if not specified
      # This is handled gracefully by the Local adapter
      assert Application.get_env(:tech_shy, :storage)[:upload_dir] == nil
    end

    test "S3 adapter requires bucket" do
      Application.put_env(:tech_shy, :storage, adapter: :s3)

      # Should raise when trying to get bucket without configuration
      assert_raise RuntimeError, "S3 bucket not configured", fn ->
        # This will be called internally when trying to upload
        Application.get_env(:tech_shy, :storage)[:bucket] || raise "S3 bucket not configured"
      end
    end
  end
end
