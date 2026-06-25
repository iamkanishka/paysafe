defmodule Paysafe.RateLimiter do
  @moduledoc """
  Token-bucket rate limiter backed by `ExRated`.

  Each `Config` gets its own bucket keyed by `username`. The default
  rate is 100 requests/second, configurable via `:rate_limit` in config.
  """

  alias Paysafe.{Config, Error}

  @doc """
  Check and consume one token for the given config.

  Returns `:ok` if the request can proceed, or `{:error, %Error{}}` if
  the rate limit has been exceeded.
  """
  @spec check(Config.t()) :: :ok | {:error, Error.t()}
  def check(%Config{username: username, rate_limit: {scale_ms, limit}}) do
    bucket = "paysafe:#{username}"

    case ExRated.check_rate(bucket, scale_ms, limit) do
      {:ok, _count} -> :ok
      {:error, _limit} -> {:error, Error.rate_limited()}
    end
  end
end
