defmodule TechShy.Storage.Behaviour do
  @moduledoc """
  Behaviour for storage adapters.

  Defines the contract that all storage implementations must follow.
  """

  @doc """
  Stores a file and returns its URL/path.

  ## Parameters
    - file_path: Path to the local file to upload
    - opts: Keyword list of options (e.g., content_type, filename)

  ## Returns
    - `{:ok, url}` on success
    - `{:error, reason}` on failure
  """
  @callback put(file_path :: String.t(), opts :: Keyword.t()) ::
              {:ok, String.t()} | {:error, term()}

  @doc """
  Retrieves a file's content or signed URL.

  ## Parameters
    - key: The file identifier/key

  ## Returns
    - `{:ok, url_or_content}` on success
    - `{:error, reason}` on failure
  """
  @callback get(key :: String.t()) :: {:ok, String.t() | binary()} | {:error, term()}

  @doc """
  Deletes a file from storage.

  ## Parameters
    - key: The file identifier/key

  ## Returns
    - `:ok` on success
    - `{:error, reason}` on failure
  """
  @callback delete(key :: String.t()) :: :ok | {:error, term()}
end
