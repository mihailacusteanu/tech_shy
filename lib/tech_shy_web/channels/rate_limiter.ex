defmodule TechShyWeb.Channels.RateLimiter do
  @moduledoc """
  Simple ETS-based rate limiter for Phoenix Channels.

  Prevents DoS attacks by limiting message frequency per channel.
  Uses a sliding window approach with configurable limits.
  """

  use GenServer
  require Logger

  @table_name :channel_rate_limiter
  @cleanup_interval :timer.minutes(5)

  # Default: 100 messages per minute
  @default_limit 100
  @default_window_ms :timer.minutes(1)

  @doc """
  Starts the rate limiter GenServer.
  """
  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Checks if a request is allowed for the given key.

  Returns `:ok` if allowed, `{:error, :rate_limited}` if exceeded.

  ## Options
  - `:limit` - Maximum number of requests in the window (default: 100)
  - `:window_ms` - Time window in milliseconds (default: 60000)

  ## Examples

      iex> check_rate("user:123", limit: 10, window_ms: 60000)
      :ok

      iex> check_rate("user:123", limit: 1, window_ms: 60000)
      {:error, :rate_limited}
  """
  def check_rate(key, opts \\ []) do
    limit = Keyword.get(opts, :limit, @default_limit)
    window_ms = Keyword.get(opts, :window_ms, @default_window_ms)

    now = System.monotonic_time(:millisecond)
    window_start = now - window_ms

    # Clean up old entries for this key
    :ets.select_delete(@table_name, [
      {{:"$1", :"$2"}, [{:andalso, {:==, :"$1", key}, {:<, :"$2", window_start}}], [true]}
    ])

    # Count requests in the current window
    count =
      :ets.select_count(@table_name, [
        {{:"$1", :"$2"}, [{:andalso, {:==, :"$1", key}, {:>=, :"$2", window_start}}], [true]}
      ])

    if count < limit do
      :ets.insert(@table_name, {key, now})
      :ok
    else
      Logger.warning("Rate limit exceeded for key: #{key}")
      {:error, :rate_limited}
    end
  rescue
    error ->
      Logger.error("Rate limiter error for key #{key}: #{inspect(error)}")
      # Fail open - allow the request if rate limiter has an error
      :ok
  end

  @impl true
  def init(_opts) do
    :ets.new(@table_name, [:public, :bag, :named_table, read_concurrency: true])
    schedule_cleanup()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:cleanup, state) do
    cleanup_old_entries()
    schedule_cleanup()
    {:noreply, state}
  end

  defp schedule_cleanup do
    Process.send_after(self(), :cleanup, @cleanup_interval)
  end

  defp cleanup_old_entries do
    now = System.monotonic_time(:millisecond)
    window_start = now - @default_window_ms

    deleted =
      :ets.select_delete(@table_name, [
        {{:_, :"$1"}, [{:<, :"$1", window_start}], [true]}
      ])

    if deleted > 0 do
      Logger.debug("Rate limiter cleaned up #{deleted} old entries")
    end

    :ok
  rescue
    error ->
      Logger.error("Rate limiter cleanup error: #{inspect(error)}")
      :ok
  end
end
