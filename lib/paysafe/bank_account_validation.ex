defmodule Paysafe.BankAccountValidation do
  @moduledoc """
  Bank Account Validation API.

  Prompts customers to verify bank account ownership via a redirect-based
  open-banking flow before you send payouts to those accounts.

  Available for Canada and United States.

  Base path: `/bankaccountvalidator/v1/accounts/{account_id}/verifications`.

  ## Flow

  1. `create/3` — creates a verification session and returns a redirect link.
  2. Redirect the customer to the link in `links` (`rel: "redirect_bank_validation"`).
     The customer selects their bank and authenticates via online banking.
  3. `get/3` — once the customer completes the flow, look up the verification
     by ID to retrieve the validated bank account details and a single-use
     payment token you can use for payouts.

  There is no synchronous response for step 2 — the customer must complete
  the redirect flow before a lookup will return validated details.

  ## Example

      {:ok, verification} = Paysafe.BankAccountValidation.create(config, %{
        merchant_ref_num: "1323563",
        profile: %{first_name: "John", last_name: "Smith", locale: "en_CA"},
        account_types: ["SAVING", "CHEQUING"],
        currency_codes: ["CAD", "USD"],
        return_links: [%{rel: "default", href: "https://mysite.com/return"}]
      })

      Paysafe.Types.BankVerification.redirect_url(verification)
      #=> "https://api.test.paysafe.com/bankaccountvalidator/v1/redirect?sessionId=..."

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.BankVerification

  @doc """
  Create a bank account verification session.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:profile` (required) — `%{first_name:, last_name:, locale:}`, optionally `middle_name:`.
    * `:account_types` — List of `"SAVING"` and/or `"CHEQUING"`.
    * `:currency_codes` — List of ISO 4217 currency codes to accept.
    * `:return_links` — Where to redirect the customer after completion.
    * `:bankscheme` — e.g. `"ACH"`, `"EFT"`.
  """
  @spec create(Config.t(), map(), keyword()) ::
          {:ok, BankVerification.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.bank_account_validator_url(config)}/accounts/#{account_id}/verifications"
    body = ParamEncoder.encode(params)

    Client.post(config, :bank_account_validation, url, body)
    |> map_response(&BankVerification.from_map/1)
  end

  @doc """
  Look up a bank account verification by ID.

  Returns the validated bank account details and a single-use payment token
  once the customer has completed the redirect flow.
  """
  @spec get(Config.t(), String.t(), keyword()) ::
          {:ok, BankVerification.t()} | {:error, Error.t()}
  def get(%Config{} = config, verification_id, _opts \\ []) do
    url = "#{Config.bank_account_validator_url(config)}/verifications/#{verification_id}"

    Client.get(config, :bank_account_validation, url)
    |> map_response(&BankVerification.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end
