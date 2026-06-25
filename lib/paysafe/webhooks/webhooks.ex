defmodule Paysafe.Webhooks do
  @moduledoc """
  Webhook verification and parsing for Paysafe event notifications.

  Paysafe sends real-time event notifications as HTTP POST requests with a
  JSON body and a `Signature` header.

  ## Security

  **Always verify the webhook signature** before processing events. The
  signature is an HMAC-SHA256 of the raw request body using your webhook
  HMAC key, Base64-encoded:

      digest = HMAC_SHA256(hmac_key, raw_body_utf8)
      signature = Base64(digest)

  The signature appears in the `Signature` HTTP header.

  ## Webhook event types

  ### Payment Handle events

    * `PAYMENT_HANDLE_INITIATED` — Handle created, redirect pending.
    * `PAYMENT_HANDLE_PROCESSING` — Customer redirected (3DS/APM).
    * `PAYMENT_HANDLE_PAYABLE` — Handle ready for payment call.
    * `PAYMENT_HANDLE_COMPLETED` — Payment submitted successfully.
    * `PAYMENT_HANDLE_FAILED` — Handle or transaction failed.
    * `PAYMENT_HANDLE_EXPIRED` — Handle TTL elapsed unused.
    * `PAYMENT_HANDLE_CANCELLED` — Handle cancelled.

  ### Payment events

    * `PAYMENT_COMPLETED`
    * `PAYMENT_FAILED`
    * `PAYMENT_PENDING`

  ### Settlement events

    * `SETTLEMENT_COMPLETED`
    * `SETTLEMENT_FAILED`
    * `SETTLEMENT_CANCELLED`

  ### Refund events

    * `REFUND_COMPLETED`
    * `REFUND_FAILED`
    * `REFUND_CANCELLED`

  ### Scheduler events

    * `SUBSCRIPTION_PAYMENT_SCHEDULED`
    * `SUBSCRIPTION_PAYMENT_COMPLETED`
    * `SUBSCRIPTION_PAYMENT_FAILED`
    * `SUBSCRIPTION_PAYMENT_RETRY`
    * `SUBSCRIPTION_SUSPENDED`
    * `SUBSCRIPTION_CANCELLED`
    * `SUBSCRIPTION_TRIAL_COMPLETED`
    * `SUBSCRIPTION_COMPLETED`

  ### Account Updater events

    * `ACCOUNT_UPDATER_BATCH_COMPLETED`

  ## Example — Phoenix controller

      def webhook(conn, _params) do
        signature = get_req_header(conn, "signature") |> List.first()
        raw_body = conn.assigns[:raw_body]   # Must capture before parsing

        case Paysafe.Webhooks.verify_and_parse(raw_body, signature, hmac_key) do
          {:ok, event} ->
            handle_event(event)
            send_resp(conn, 200, "ok")

          {:error, %Paysafe.Error{kind: :webhook_signature_mismatch}} ->
            send_resp(conn, 401, "invalid signature")

          {:error, _} ->
            send_resp(conn, 400, "bad request")
        end
      end

  """

  alias Paysafe.Error
  alias Paysafe.Types.WebhookEvent

  @doc """
  Verify the HMAC-SHA256 signature and decode the webhook payload.

  ## Parameters

    * `raw_body` — The raw (unmodified) request body binary.
    * `signature` — The value from the `Signature` HTTP header.
    * `hmac_key` — Your webhook HMAC key (obtained from Paysafe support/portal).

  Returns `{:ok, %WebhookEvent{}}` or `{:error, %Error{}}`.

  ## Notes

  Uses constant-time comparison (`Plug.Crypto.secure_compare/2`-style) to
  prevent timing attacks.
  """
  @spec verify_and_parse(binary(), String.t(), String.t()) ::
          {:ok, WebhookEvent.t()} | {:error, Error.t()}
  def verify_and_parse(raw_body, signature, hmac_key)
      when is_binary(raw_body) and is_binary(signature) and is_binary(hmac_key) do
    with :ok <- verify_signature(raw_body, signature, hmac_key),
         {:ok, payload} <- decode_body(raw_body) do
      {:ok, WebhookEvent.from_map(payload)}
    end
  end

  def verify_and_parse(_raw_body, _signature, _hmac_key) do
    {:error, Error.invalid_params("raw_body, signature, and hmac_key must all be strings.")}
  end

  @doc """
  Verify the webhook signature without parsing the body.

  Returns `:ok` or `{:error, %Error{kind: :webhook_signature_mismatch}}`.
  """
  @spec verify_signature(binary(), String.t(), String.t()) :: :ok | {:error, Error.t()}
  def verify_signature(raw_body, signature, hmac_key) do
    expected =
      :crypto.mac(:hmac, :sha256, hmac_key, raw_body)
      |> Base.encode64()

    if secure_compare(expected, signature) do
      :ok
    else
      {:error, Error.webhook_mismatch()}
    end
  end

  @doc """
  Parse a webhook body that has already been verified.

  Use this when you handle verification separately (e.g. in a plug).
  """
  @spec parse(binary()) :: {:ok, WebhookEvent.t()} | {:error, Error.t()}
  def parse(raw_body) when is_binary(raw_body) do
    with {:ok, payload} <- decode_body(raw_body) do
      {:ok, WebhookEvent.from_map(payload)}
    end
  end

  @doc """
  Parse an already-decoded map into a `WebhookEvent` struct.
  """
  @spec parse_map(map()) :: {:ok, WebhookEvent.t()} | {:error, Error.t()}
  def parse_map(map) when is_map(map) do
    {:ok, WebhookEvent.from_map(map)}
  end

  # ── Helpers ─────────────────────────────────────────────────────────────────

  defp decode_body(body) do
    case Jason.decode(body) do
      {:ok, map} -> {:ok, map}
      {:error, reason} -> {:error, Error.decode_error(reason)}
    end
  end

  # Constant-time binary comparison to prevent timing attacks.
  defp secure_compare(left, right)
       when is_binary(left) and is_binary(right) and byte_size(left) == byte_size(right) do
    :crypto.hash_equals(left, right)
  end

  defp secure_compare(_left, _right), do: false

  @doc """
  Return the topic category of a webhook event.

  Useful for routing events to handlers without pattern matching on raw strings.

  ## Returns

    * `:payment_handle` — Payment handle lifecycle events.
    * `:payment` — Payment authorisation/capture events.
    * `:settlement` — Settlement events.
    * `:refund` — Refund events.
    * `:payout` — Standalone credit/original credit events.
    * `:subscription` — Scheduler subscription events.
    * `:account_updater` — Account updater batch events.
    * `:unknown` — Unrecognised event type.
  """
  @spec event_topic(WebhookEvent.t()) :: atom()
  def event_topic(%WebhookEvent{event_name: name}),
    do: event_topic_name(name || "")

  defp event_topic_name(<<"PAYMENT_HANDLE_", _::binary>>), do: :payment_handle
  defp event_topic_name(<<"PAYMENT_", _::binary>>), do: :payment
  defp event_topic_name(<<"SETTLEMENT_", _::binary>>), do: :settlement
  defp event_topic_name(<<"REFUND_", _::binary>>), do: :refund
  defp event_topic_name(<<"STANDALONE_CREDIT_", _::binary>>), do: :payout
  defp event_topic_name(<<"ORIGINAL_CREDIT_", _::binary>>), do: :payout
  defp event_topic_name(<<"SUBSCRIPTION_", _::binary>>), do: :subscription
  defp event_topic_name(<<"ACCOUNT_UPDATER_", _::binary>>), do: :account_updater
  defp event_topic_name(_), do: :unknown

  @doc """
  Extract the payment handle status from a payment handle webhook event.

  Returns `nil` for non-payment-handle events.
  """
  @spec payment_handle_status(WebhookEvent.t()) :: atom() | nil
  def payment_handle_status(%WebhookEvent{event_name: name}) do
    case name do
      "PAYMENT_HANDLE_INITIATED" -> :initiated
      "PAYMENT_HANDLE_PROCESSING" -> :processing
      "PAYMENT_HANDLE_PAYABLE" -> :payable
      "PAYMENT_HANDLE_COMPLETED" -> :completed
      "PAYMENT_HANDLE_FAILED" -> :failed
      "PAYMENT_HANDLE_EXPIRED" -> :expired
      "PAYMENT_HANDLE_CANCELLED" -> :cancelled
      _ -> nil
    end
  end
end
