defmodule Paysafe.Telemetry do
  @moduledoc """
  Telemetry instrumentation for all Paysafe API calls.

  ## Events

  Every API call emits two events:

    * `[:paysafe, :request, :start]` — emitted before the HTTP call.
    * `[:paysafe, :request, :stop]` — emitted after the HTTP call completes.
    * `[:paysafe, :request, :exception]` — emitted if the call raises.

  The prefix `[:paysafe]` can be customised via `:telemetry_prefix` in config.

  ### Measurements

  `:stop` events include:

    * `:duration` — wall time in native units. Use `:telemetry.convert_duration/2`.
    * `:http_status` — integer HTTP status code.

  ### Metadata

  All events include:

    * `:method` — HTTP method atom (`:get`, `:post`, etc.).
    * `:path` — Request path string.
    * `:api` — Atom identifying the Paysafe API (`:payments`, `:scheduler`, etc.).
    * `:operation` — String name of the SDK operation.
    * `:ok` — `true` on success, `false` on error (`:stop` only).
    * `:error` — `%Paysafe.Error{}` on failure (`:stop` only, if applicable).

  ## Example – attaching a handler

      :telemetry.attach(
        "log-paysafe-requests",
        [:paysafe, :request, :stop],
        fn _event, %{duration: d}, %{operation: op, ok: ok}, _cfg ->
          ms = System.convert_time_unit(d, :native, :millisecond)
          status = if ok, do: "ok", else: "error"
          Logger.info("paysafe \#{op} \#{status} \#{ms}ms")
        end,
        nil
      )

  """

  require Logger

  @doc false
  @spec span(Paysafe.Config.t(), atom(), atom(), String.t(), String.t(), (-> result)) :: result
        when result: {:ok, any()} | {:error, Paysafe.Error.t()}
  def span(config, api, method, path, operation, fun) do
    prefix = config.telemetry_prefix
    start_event = prefix ++ [:request, :start]
    stop_event = prefix ++ [:request, :stop]
    exception_event = prefix ++ [:request, :exception]

    meta = %{
      api: api,
      method: method,
      path: path,
      operation: operation
    }

    start_time = System.monotonic_time()
    :telemetry.execute(start_event, %{system_time: System.system_time()}, meta)

    try do
      result = fun.()
      duration = System.monotonic_time() - start_time

      {ok?, http_status, error} =
        case result do
          {:ok, _} -> {true, nil, nil}
          {:error, err} -> {false, err.http_status, err}
        end

      :telemetry.execute(
        stop_event,
        %{duration: duration, http_status: http_status},
        Map.merge(meta, %{ok: ok?, error: error})
      )

      result
    rescue
      e ->
        duration = System.monotonic_time() - start_time

        :telemetry.execute(
          exception_event,
          %{duration: duration},
          Map.merge(meta, %{kind: :error, reason: e, stacktrace: __STACKTRACE__})
        )

        reraise e, __STACKTRACE__
    end
  end
end
