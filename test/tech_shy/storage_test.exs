defmodule TechShy.StorageTest do
  use ExUnit.Case, async: false

  alias TechShy.Storage

  @test_file_content "test image content"
  @test_upload_dir "test_uploads"

  setup do
    # Create a temporary test file
    test_file = Path.join(System.tmp_dir!(), "test_image_#{System.unique_integer()}.jpg")
    File.write!(test_file, @test_file_content)

    # Ensure test upload directory exists and is clean
    File.rm_rf!(@test_upload_dir)
    File.mkdir_p!(@test_upload_dir)

    # Override the upload directory configuration for tests
    original_config = Application.get_env(:tech_shy, :storage, [])
    Application.put_env(:tech_shy, :storage, Keyword.put(original_config, :upload_dir, @test_upload_dir))

    on_exit(fn ->
      File.rm(test_file)
      File.rm_rf!(@test_upload_dir)
      # Restore original config
      Application.put_env(:tech_shy, :storage, original_config)
    end)

    %{test_file: test_file}
  end

  describe "put/2" do
    test "stores a file and returns a URL", %{test_file: test_file} do
      assert {:ok, url} = Storage.put(test_file)
      assert String.starts_with?(url, "/uploads/")
      assert String.ends_with?(url, ".jpg")
    end

    test "uses custom filename when provided", %{test_file: test_file} do
      assert {:ok, url} = Storage.put(test_file, filename: "custom.jpg")
      assert url == "/uploads/custom.jpg"
    end

    test "actually copies the file to upload directory", %{test_file: test_file} do
      {:ok, url} = Storage.put(test_file, filename: "actual-file.jpg")

      # Verify file exists in test upload directory
      filename = Path.basename(url)
      uploaded_file = Path.join(@test_upload_dir, filename)
      assert File.exists?(uploaded_file)

      # Verify content matches
      assert File.read!(uploaded_file) == @test_file_content
    end
  end

  describe "get/1" do
    test "returns the URL for local storage", %{test_file: test_file} do
      {:ok, url} = Storage.put(test_file)
      assert {:ok, ^url} = Storage.get(url)
    end
  end

  describe "delete/1" do
    test "removes the file from storage", %{test_file: test_file} do
      {:ok, url} = Storage.put(test_file, filename: "to-delete.jpg")

      filename = Path.basename(url)
      uploaded_file = Path.join(@test_upload_dir, filename)
      assert File.exists?(uploaded_file)

      assert :ok = Storage.delete(url)
      refute File.exists?(uploaded_file)
    end

    test "returns :ok even if file doesn't exist" do
      assert :ok = Storage.delete("/uploads/nonexistent.jpg")
    end
  end
end
