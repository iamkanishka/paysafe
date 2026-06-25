defmodule Paysafe.Payments.Customers do
  @moduledoc """
  Customer profile and multi-use token management for the Paysafe Payments API.

  Customers can have payment instruments stored as multi-use tokens (MUTs),
  enabling saved-card and recurring payment flows. A single-use token (SUT)
  from an initial payment can be converted to a MUT via
  `create_payment_handle/4`.

  Base path: `/paymenthub/v1/customers` (flat — no account ID in the URL).

  ## Flow for saved cards

  1. Customer makes their first payment using a single-use payment handle.
  2. Convert the SUT to a MUT using `create_payment_handle/4`.
  3. For subsequent payments, use the MUT directly — no card re-entry needed.

  ## Flow for updating saved card details (e.g. one-time CVV entry)

  1. Create a single-use customer token via `create_single_use_customer_token/3`,
     which tokenizes the customer's entire saved profile (cards, addresses,
     bank mandates) into one short-lived token (900 seconds).
  2. Use that token together with the customer's chosen saved card's
     `paymentHandleToken` to build a fresh single-use payment handle that
     includes the freshly-entered CVV.

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Customer

  @doc """
  Create a customer profile.

  ## Parameters

    * `:merchant_customer_id` (required) — Your unique customer identifier.
    * `:locale` — Customer locale (e.g. `"en_US"`).
    * `:first_name` — Customer first name.
    * `:last_name` — Customer last name.
    * `:email` — Customer email address.
    * `:phone` — Customer phone number.
    * `:date_of_birth` — `%{year: 1990, month: 6, day: 15}`.
    * `:gender` — `"M"` or `"F"`.
    * `:nationality` — ISO 3166-1 alpha-2 country code.
    * `:addresses` — List of billing/shipping address maps.
    * `:account_id` — Only needed if your API key has multiple accounts
       configured for the same payment method/currency combination.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, Customer.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.payments_url(config)}/customers"
    body = params |> Map.put(:account_id, account_id) |> ParamEncoder.encode()

    Client.post(config, :payments, url, body)
    |> map_response(&Customer.from_map/1)
  end

  @doc """
  Retrieve a customer profile by Paysafe's customer ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, Customer.t()} | {:error, Error.t()}
  def get(%Config{} = config, customer_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}"

    Client.get(config, :payments, url)
    |> map_response(&Customer.from_map/1)
  end

  @doc """
  Retrieve a customer profile by your own `merchantCustomerId`.
  """
  @spec get_by_merchant_customer_id(Config.t(), String.t(), keyword()) ::
          {:ok, Customer.t()} | {:error, Error.t()}
  def get_by_merchant_customer_id(%Config{} = config, merchant_customer_id, _opts \\ []) do
    url =
      "#{Config.payments_url(config)}/customers?merchantCustomerId=#{URI.encode(merchant_customer_id)}"

    Client.get(config, :payments, url)
    |> map_response(&Customer.from_map/1)
  end

  @doc """
  Update a customer profile.

  Only the fields provided in `params` are updated.
  """
  @spec update(Config.t(), String.t(), map(), keyword()) ::
          {:ok, Customer.t()} | {:error, Error.t()}
  def update(%Config{} = config, customer_id, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}"
    body = ParamEncoder.encode(params)

    Client.put(config, :payments, url, body)
    |> map_response(&Customer.from_map/1)
  end

  @doc """
  Delete a customer profile.
  """
  @spec delete(Config.t(), String.t(), keyword()) :: {:ok, map()} | {:error, Error.t()}
  def delete(%Config{} = config, customer_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}"
    Client.delete(config, :payments, url)
  end

  @doc """
  Create a multi-use payment handle for a saved customer.

  This converts a single-use token (SUT) returned from an initial payment
  into a multi-use token (MUT) attached to the customer profile.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:payment_handle_token_from` (required) — The SUT from the original payment.
    * `:customer_id` (required) — The customer's Paysafe ID.
  """
  @spec create_payment_handle(Config.t(), String.t(), map(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def create_payment_handle(%Config{} = config, customer_id, params, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}/paymenthandles"
    body = ParamEncoder.encode(params)

    Client.post(config, :payments, url, body)
  end

  @doc """
  List all payment handles (saved cards/instruments) for a customer.
  """
  @spec list_payment_handles(Config.t(), String.t(), keyword()) ::
          {:ok, [map()]} | {:error, Error.t()}
  def list_payment_handles(%Config{} = config, customer_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}/paymenthandles"

    Client.get(config, :payments, url)
    |> map_list_response("paymentHandles")
  end

  @doc """
  Delete a specific payment handle (saved instrument) for a customer.
  """
  @spec delete_payment_handle(Config.t(), String.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def delete_payment_handle(%Config{} = config, customer_id, handle_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}/paymenthandles/#{handle_id}"
    Client.delete(config, :payments, url)
  end

  @doc """
  Create a single-use customer token (SUCT).

  Tokenizes the customer's entire saved profile — profile details, saved
  cards, addresses, and bank mandates (ACH, EFT, SEPA, BACS) — into one
  short-lived token valid for 900 seconds. Used by Paysafe.js / Paysafe
  Checkout to display a returning customer's saved instruments, or
  server-side when you need to re-collect a one-time CVV for a saved card.
  """
  @spec create_single_use_customer_token(Config.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def create_single_use_customer_token(%Config{} = config, customer_id, _opts \\ []) do
    url = "#{Config.payments_url(config)}/customers/#{customer_id}/singleusecustomertokens"
    Client.post(config, :payments, url, %{})
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err

  defp map_list_response({:ok, body}, key) when is_map(body) do
    items = body[key] || body["items"] || []
    {:ok, items}
  end

  defp map_list_response({:error, _} = err, _), do: err
end
