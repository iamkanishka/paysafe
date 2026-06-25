defmodule Paysafe.TestSupport do
  @moduledoc """
  Shared test helpers for spinning up a `Bypass` server and a matching
  `Paysafe.Config` pointed at it via `base_url_override`.
  """

  @doc """
  Builds a `Paysafe.Config` whose requests target a local `Bypass` instance
  instead of the real Paysafe API.

  Generates a unique `:username` per call by default so that the token-bucket
  rate limiter (keyed by username) does not leak state across `async: true`
  tests. Pass `:username` explicitly to opt out (e.g. when a test specifically
  wants to exercise shared-bucket behaviour).
  """
  def bypass_config(bypass, opts \\ []) do
    base_opts =
      [
        username: "test-user-#{System.unique_integer([:positive])}",
        password: "test-pass",
        account_id: "test-account",
        environment: :test,
        retry_delay: 1,
        max_retries: 2,
        base_url_override: "http://localhost:#{bypass.port}"
      ]
      |> Keyword.merge(opts)

    Paysafe.Config.new!(base_opts)
  end
end
