defmodule Paysafe.Payments.Settlements do
  @moduledoc """
  Settlement operations for the Paysafe Payments API.

  Settlements capture (settle) an authorized payment. If `settle_with_auth`
  was `false` on the payment, you must call this endpoint to capture funds.

  Partial settlement is supported — you can settle less than the authorized
  amount. You can also cancel a pending settlement.

  Base path: `/paymenthub/v1/payments/{paymentId}/settlements` (no account
  ID anywhere in the URL — settlements are addressed via the payment ID).
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Settlement

  @doc """
  Create a settlement for an authorized payment.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:amount` — Amount to settle (defaults to full authorized amount).
    * `:payment_id` (required) — ID of the authorized payment.
  """
  @spec create(Config.t(), String.t(), map(), keyword()) ::
          {:ok, Settlement.t()} | {:error, Error.t()}
  def create(%Config{} = config, payment_id, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/payments/#{payment_id}/settlements"
    body = ParamEncoder.encode(params)

    Client.post(config, :payments, url, body)
    |> map_response(&Settlement.from_map/1)
  end

  @doc """
  Retrieve a settlement by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) ::
          {:ok, Settlement.t()} | {:error, Error.t()}
  def get(%Config{} = config, settlement_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/settlements/#{settlement_id}"

    Client.get(config, :payments, url)
    |> map_response(&Settlement.from_map/1)
  end

  @doc """
  Cancel a pending settlement.
  """
  @spec cancel(Config.t(), String.t(), keyword()) ::
          {:ok, Settlement.t()} | {:error, Error.t()}
  def cancel(%Config{} = config, settlement_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/settlements/#{settlement_id}/cancels"

    Client.post(config, :payments, url, %{})
    |> map_response(&Settlement.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end

defmodule Paysafe.Payments.Refunds do
  @moduledoc """
  Refund operations for the Paysafe Payments API.

  Refunds return funds to the customer after a completed payment or
  settlement. Full and partial refunds are supported. Multiple partial
  refunds can be issued up to the original payment amount.

  ## Important: refunds are addressed by *settlement* ID, not payment ID

  Base path: `/paymenthub/v1/settlements/{settlementId}/refunds`.

  If `settle_with_auth` was `true` on the original payment, the settlement
  ID is the same value as the payment ID — pass it directly. If you settled
  separately afterwards, pass the settlement ID returned by
  `Paysafe.Payments.Settlements.create/4`, not the original payment ID.

  > #### Don't mix refund paths on the same transaction {: .warning}
  >
  > If you've already issued a partial refund against a settlement, you
  > cannot also issue a subsequent refund using a different settlement ID
  > tied to the same payment. Stick to one settlement ID per transaction's
  > refund history.
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Refund

  @doc """
  Issue a refund for a completed payment or settlement.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:amount` — Amount to refund in minor units (defaults to full amount).
    * `:settlement_id` (required) — ID of the completed settlement (or
       payment ID, if `settle_with_auth` was `true`).
  """
  @spec create(Config.t(), String.t(), map(), keyword()) ::
          {:ok, Refund.t()} | {:error, Error.t()}
  def create(%Config{} = config, settlement_id, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/settlements/#{settlement_id}/refunds"
    body = ParamEncoder.encode(params)

    Client.post(config, :payments, url, body)
    |> map_response(&Refund.from_map/1)
  end

  @doc """
  Retrieve a refund by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) ::
          {:ok, Refund.t()} | {:error, Error.t()}
  def get(%Config{} = config, refund_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/refunds/#{refund_id}"

    Client.get(config, :payments, url)
    |> map_response(&Refund.from_map/1)
  end

  @doc """
  Cancel a pending refund.
  """
  @spec cancel(Config.t(), String.t(), keyword()) ::
          {:ok, Refund.t()} | {:error, Error.t()}
  def cancel(%Config{} = config, refund_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/refunds/#{refund_id}/cancels"

    Client.post(config, :payments, url, %{})
    |> map_response(&Refund.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end

defmodule Paysafe.Payments.Payouts do
  @moduledoc """
  Payout (credit) operations for the Paysafe Payments API.

  Payouts push money to a customer's card or account. Two payout types are
  supported, each its own flat resource (no account ID in the URL —
  `accountId` is an optional field in the request body, used only when your
  API key has multiple accounts configured for the same payment method):

    * `/paymenthub/v1/standalonecredits` — General payouts (non-iGaming).
    * `/paymenthub/v1/originalcredits` — iGaming sector payouts.

  Note: 3DS does not apply to payouts. Use `transactionType: STANDALONE_CREDIT`
  or `ORIGINAL_CREDIT` in your payment handle.
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}

  @doc """
  Create a standalone credit (payout for non-iGaming merchants).

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:amount` (required) — Amount in minor units.
    * `:currency_code` (required) — ISO 4217 currency code.
    * `:payment_handle_token` (required) — Token from a `STANDALONE_CREDIT` handle.
    * `:account_id` — Only needed if your API key has multiple accounts
       configured for the same payment method/currency combination.
  """
  @spec standalone_credit(Config.t(), map(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def standalone_credit(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.payments_url(config)}/standalonecredits"
    body = params |> Map.put(:account_id, account_id) |> ParamEncoder.encode()

    Client.post(config, :payments, url, body)
  end

  @doc """
  Create an original credit (payout for iGaming merchants).

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:amount` (required) — Amount in minor units.
    * `:currency_code` (required) — ISO 4217 currency code.
    * `:payment_handle_token` (required) — Token from an `ORIGINAL_CREDIT` handle.
    * `:account_id` — Only needed if your API key has multiple accounts
       configured for the same payment method/currency combination.
  """
  @spec original_credit(Config.t(), map(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def original_credit(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.payments_url(config)}/originalcredits"
    body = params |> Map.put(:account_id, account_id) |> ParamEncoder.encode()

    Client.post(config, :payments, url, body)
  end

  @doc """
  Get a standalone credit by ID.
  """
  @spec get_standalone_credit(Config.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def get_standalone_credit(%Config{} = config, credit_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/standalonecredits/#{credit_id}"
    Client.get(config, :payments, url)
  end

  @doc """
  Get an original credit by ID.
  """
  @spec get_original_credit(Config.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def get_original_credit(%Config{} = config, credit_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/originalcredits/#{credit_id}"
    Client.get(config, :payments, url)
  end

  @doc """
  Cancel a standalone credit.
  """
  @spec cancel_standalone_credit(Config.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def cancel_standalone_credit(%Config{} = config, credit_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/standalonecredits/#{credit_id}/cancels"
    Client.post(config, :payments, url, %{})
  end
end

defmodule Paysafe.Payments.Verifications do
  @moduledoc """
  Card verification operations for the Paysafe Payments API.

  Verifications check that a card is valid without charging it.
  Use `transactionType: VERIFICATION` in your payment handle.

  Base path: `/paymenthub/v1/verifications` (flat, no account ID in the URL).
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}

  @doc """
  Create a card verification.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:payment_handle_token` (required) — Token from a `VERIFICATION` handle.
    * `:currency_code` — ISO 4217 currency code.
    * `:amount` — Some payment methods (e.g. Mazooma) require an amount even
       for verification calls; most do not.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, map()} | {:error, Error.t()}
  def create(%Config{} = config, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/verifications"
    body = ParamEncoder.encode(params)

    Client.post(config, :payments, url, body)
  end

  @doc """
  Get a verification by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, map()} | {:error, Error.t()}
  def get(%Config{} = config, verification_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/verifications/#{verification_id}"
    Client.get(config, :payments, url)
  end
end
