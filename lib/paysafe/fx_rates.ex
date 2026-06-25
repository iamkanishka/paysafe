defmodule Paysafe.FxRates do
  @moduledoc """
  FX Rates API — guaranteed exchange rate quotes with expiry timestamps.

  Available for Europe & UK merchants. Use to display localised prices in
  your checkout before the customer confirms payment.

  > #### Unverified endpoint shape {: .warning}
  >
  > Unlike every other module in this library, the exact request/response
  > JSON shape below could not be confirmed against a concrete example in
  > Paysafe's documentation (only marketing-level prose was available at
  > the time this was written). The base path (`/fxrates/v1`) and the
  > account-scoped URL pattern are consistent with every other Payments API
  > resource, but double-check the field names below against the current
  > API reference before relying on this in production.

  ## Example

      {:ok, rate} = Paysafe.FxRates.get_rate(config, %{
        from_currency: "GBP",
        to_currency: "EUR",
        amount: 10000
      })

      rate.rate    #=> 1.1834
      rate.expiry  #=> "2026-07-01T00:00:00Z"

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.FxRate

  @doc """
  Get a guaranteed FX rate for a currency pair.

  ## Parameters

    * `:from_currency` (required) — Source ISO 4217 currency code.
    * `:to_currency` (required) — Target ISO 4217 currency code.
    * `:amount` — Amount in minor units of `from_currency`.
  """
  @spec get_rate(Config.t(), map(), keyword()) :: {:ok, FxRate.t()} | {:error, Error.t()}
  def get_rate(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.fx_rates_url(config)}/accounts/#{account_id}/fxrates"
    body = ParamEncoder.encode(params)

    Client.post(config, :fx_rates, url, body)
    |> map_response(&FxRate.from_map/1)
  end

  @doc """
  Get a specific FX rate by quote ID.
  """
  @spec get_quote(Config.t(), String.t(), keyword()) :: {:ok, FxRate.t()} | {:error, Error.t()}
  def get_quote(%Config{} = config, quote_id, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.fx_rates_url(config)}/accounts/#{account_id}/fxrates/#{quote_id}"

    Client.get(config, :fx_rates, url)
    |> map_response(&FxRate.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end
