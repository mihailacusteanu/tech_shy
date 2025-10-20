defmodule TechShyWeb.UploadController do
  use TechShyWeb, :controller

  @upload_dir "uploads"

  def show(conn, %{"filename" => filename}) do
    file_path = Path.join(@upload_dir, filename)

    if File.exists?(file_path) do
      content_type = get_content_type(filename)

      conn
      |> put_resp_content_type(content_type)
      |> send_file(200, file_path)
    else
      conn
      |> put_status(404)
      |> text("File not found")
    end
  end

  defp get_content_type(filename) do
    case Path.extname(filename) do
      ".jpg" -> "image/jpeg"
      ".jpeg" -> "image/jpeg"
      ".png" -> "image/png"
      ".gif" -> "image/gif"
      ".webp" -> "image/webp"
      _ -> "application/octet-stream"
    end
  end
end
