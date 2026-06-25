defmodule Paysafe.Client do
  @moduledoc """
  Internal HTTP client for all Paysafe API calls.

  Handles:
  - Base64 Basic Auth header construction
  - JSON serialisation/deserialisation
  - Exponential backoff retry on transient errors
  - Token-bucket rate limiting
  - Telemetry span emission
  - Unified `{:ok, body} | {:error, %Error{}}` return type
  """

  alias Paysafe.{Config, Error, RateLimiter, Telemetry}

  require Logger

  @type method :: :get | :post | :put | :patch | :delete
  @type result :: {:ok, map() | list()} | {:error, Error.t()}

  @doc """
  Perform a GET request.
  """
  @spec get(Config.t(), atom(), String.t(), keyword()) :: result()
  def get(config, api, url, opts \\ []) do
    request(config, api, :get, url, nil, opts)
  end

  @doc """
  Perform a POST request with a JSON body.
  """
  @spec post(Config.t(), atom(), String.t(), map(), keyword()) :: result()
  def post(config, api, url, body, opts \\ []) do
    request(config, api, :post, url, body, opts)
  end

  @doc """
  Perform a PUT request with a JSON body.
  """
  @spec put(Config.t(), atom(), String.t(), map(), keyword()) :: result()
  def put(config, api, url, body, opts \\ []) do
    request(config, api, :put, url, body, opts)
  end

  @doc """
  Perform a PATCH request with a JSON body.
  """
  @spec patch(Config.t(), atom(), String.t(), map(), keyword()) :: result()
  def patch(config, api, url, body, opts \\ []) do
    request(config, api, :patch, url, body, opts)
  end

  @doc """
  Perform a DELETE request.
  """
  @spec delete(Config.t(), atom(), String.t(), keyword()) :: result()
  def delete(config, api, url, opts \\ []) do
    request(config, api, :delete, url, nil, opts)
  end

  # ── Private ────────────────────────────────────────────────────────────────

  defp request(config, api, method, url, body, _opts) do
    operation = "#{api}.#{method}"

    Telemetry.span(config, api, method, url, operation, fn ->
      with :ok <- RateLimiter.check(config) do
        do_request_with_retry(config, api, method, url, body, config.max_retries, 0)
      end
    end)
  end

  defp do_request_with_retry(config, api, method, url, body, max_retries, attempt) do
    result = do_request(config, method, url, body)

    case result do
      {:error, %Error{retryable?: true}} when attempt < max_retries ->
        delay = backoff_delay(config.retry_delay, attempt)

        Logger.warning(
          "[Paysafe] #{api} #{method} #{url} failed (attempt #{attempt + 1}), retrying in #{delay}ms"
        )

        Process.sleep(delay)
        do_request_with_retry(config, api, method, url, body, max_retries, attempt + 1)

      other ->
        other
    end
  end

  defp do_request(config, method, url, body) do
    req_opts =
      [
        method: method,
        url: url,
        headers: build_headers(config),
        receive_timeout: config.recv_timeout,
        connect_options: [timeout: config.timeout]
      ]
      |> maybe_put_body(body)
      |> Keyword.merge(config.http_options)

    case Req.request(req_opts) do
      {:ok, %{status: status, body: resp_body}} when status in 200..299 ->
        {:ok, resp_body}

      {:ok, %{status: status, body: resp_body}} ->
        {:error, Error.from_response(ensure_map(resp_body), status)}

      {:error, exception} ->
        {:error, Error.http_error(exception)}
    end
  rescue
    e -> {:error, Error.http_error(e)}
  end

  defp build_headers(config) do
    [
      {"Authorization", Config.auth_header(config)},
      {"Content-Type", "application/json"},
      {"Accept", "application/json"}
    ]
  end

  defp maybe_put_body(opts, nil), do: opts

  defp maybe_put_body(opts, body) when is_map(body) do
    Keyword.put(opts, :body, Jason.encode!(body))
  end

  defp ensure_map(body) when is_map(body), do: body

  defp ensure_map(body) when is_binary(body) do
    case Jason.decode(body) do
      {:ok, map} -> map
      _ -> %{"message" => body}
    end
  end

  defp ensure_map(_), do: %{}

  # Exponential backoff with jitter: base * 2^attempt + random jitter
  defp backoff_delay(base_ms, attempt) do
    jitter = :rand.uniform(100)
    trunc(base_ms * :math.pow(2, attempt)) + jitter
  end
end
