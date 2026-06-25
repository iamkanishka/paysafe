defmodule Paysafe.Payments.Payments do
  @moduledoc """
  Payment operations for the Paysafe Payments API.

  Payments are the final transaction step after a payment handle has reached
  `PAYABLE` status. Use the `paymentHandleToken` from your handle response
  to create the actual payment.

  ## Examples

      # Create a payment
      Paysafe.Payments.Payments.create(config, %{
        merchant_ref_num: "order-001",
        amount: 5000,
        currency_code: "USD",
        settle_with_auth: true,
        payment_handle_token: "SCREhpnppPsIqkxO",
        description: "Widget purchase"
      })

      # Auth-only (settle later)
      Paysafe.Payments.Payments.create(config, %{
        merchant_ref_num: "order-002",
        amount: 5000,
        currency_code: "USD",
        settle_with_auth: false,
        payment_handle_token: "SCREhpnppPsIqkxO"
      })

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Payment

  @path "payments"

  @doc """
  Create a payment using a `paymentHandleToken`.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference number (idempotency key).
    * `:amount` (required) — Amount in minor units.
    * `:currency_code` (required) — ISO 4217 currency code.
    * `:payment_handle_token` (required) — Token from a PAYABLE payment handle.
    * `:settle_with_auth` — If `true`, immediately settle (default: `false`).
    * `:description` — Description of the transaction.
    * `:allow_partial_auth` — Enables the Partial Authorization Service (PAS),
       see below.
    * `:group_id` — Links together up to 3 PAS authorization attempts within
       a single checkout session, see below.

  ## Partial Authorization Service (PAS)

  PAS mitigates `3022` insufficient-funds declines by allowing an issuer to
  approve less than the requested amount. To use it, pass:

      Paysafe.Payments.Payments.create(config, %{
        merchant_ref_num: "order-001",
        amount: 10_000,
        currency_code: "EUR",
        payment_handle_token: handle.payment_handle_token,
        allow_partial_auth: true,
        group_id: "checkout-session-abc123"
      })

  If the cardholder only has funds for part of the amount, the response
  comes back with the authorized (partial) amount and you offer the
  cardholder up to two further attempts (same `group_id`, remaining balance
  as the new `amount`) for a maximum of 3 attempts per session. A 4th attempt
  with the same `group_id` is blocked with error `5068`. PAS is supported for
  Visa/Mastercard and is currently UK/EEA-acquired merchants only (North
  America planned for a later date — check current availability with
  Paysafe). Must be pre-enabled on your merchant account.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, Payment.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/#{@path}"
    body = ParamEncoder.encode(params)

    Client.post(config, :payments, url, body)
    |> map_response(&Payment.from_map/1)
  end

  @doc """
  Retrieve a payment by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, Payment.t()} | {:error, Error.t()}
  def get(%Config{} = config, payment_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/#{@path}/#{payment_id}"

    Client.get(config, :payments, url)
    |> map_response(&Payment.from_map/1)
  end

  @doc """
  List payments with optional filters.

  ## Options

    * `:merchant_ref_num` — Filter by merchant ref number.
    * `:start_date` — ISO 8601 start date.
    * `:end_date` — ISO 8601 end date.
    * `:limit` — Maximum records to return.
    * `:offset` — Pagination offset.
  """
  @spec list(Config.t(), keyword()) :: {:ok, [Payment.t()]} | {:error, Error.t()}
  def list(%Config{} = config, opts \\ []) do
    query =
      opts
      |> Keyword.take([:merchant_ref_num, :start_date, :end_date, :limit, :offset])
      |> ParamEncoder.encode_query()

    url = "#{Config.payments_url(config)}/#{@path}" <> if(query != "", do: "?#{query}", else: "")

    Client.get(config, :payments, url)
    |> map_list_response(&Payment.from_map/1)
  end

  @doc """
  Cancel an authorized (not-yet-settled) payment.
  """
  @spec cancel(Config.t(), String.t(), keyword()) :: {:ok, Payment.t()} | {:error, Error.t()}
  def cancel(%Config{} = config, payment_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/#{@path}/#{payment_id}/cancels"

    Client.post(config, :payments, url, %{})
    |> map_response(&Payment.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err

  defp map_list_response({:ok, body}, mapper) when is_map(body) do
    items = body["payments"] || body["items"] || []
    {:ok, Enum.map(items, mapper)}
  end

  defp map_list_response({:ok, list}, mapper) when is_list(list) do
    {:ok, Enum.map(list, mapper)}
  end

  defp map_list_response({:error, _} = err, _), do: err
end
