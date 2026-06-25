defmodule Paysafe.InteracVerificationService do
  @moduledoc """
  Interac® Verification Service (VerifiedMe).

  Prompts a customer to perform AML Assist Verification — proving their
  identity via their bank's login credentials through the Interac digital
  identity network — before you onboard them. Available only in Canada.

  Shares the `/bankaccountvalidator/v1` base path with the Bank Account
  Validation API, under the `/verifiedme` sub-path.

  ## Flow

  1. `create/3` — `POST /bankaccountvalidator/v1/verifiedme/accounts/{account_id}/verifications`.
     Returns a redirect link (no synchronous response).
  2. Redirect the customer to the link returned. They select their bank and
     log in with their online banking credentials.
  3. `get/3` — `GET /bankaccountvalidator/v1/verifiedme/verifications/{verificationId}`.
     Once the customer completes the bank-page flow, fetch their verified
     identity information (address fields, trade lines, overall decision).

  ## Example

      {:ok, verification} = Paysafe.InteracVerificationService.create(config, %{
        merchant_ref_num: "1323563",
        account_id: "PMLE100",
        locale: "en_CA",
        return_links: [%{rel: "default", href: "https://mysite.com/return"}]
      })

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.BankVerification

  @doc """
  Create an Interac AML Assist verification session.

  ## Parameters

    * `:merchant_ref_num` (required) — Unique reference.
    * `:account_id` — Your reference/account identifier for this verification
       (distinct from the Paysafe account ID used in the URL path).
    * `:locale` — e.g. `"en_CA"`.
    * `:return_links` — Where to redirect the customer after completion.
    * `:metadata` — Arbitrary key/value pairs (e.g. your internal customer ID).
  """
  @spec create(Config.t(), map(), keyword()) ::
          {:ok, BankVerification.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id

    url =
      "#{Config.bank_account_validator_url(config)}/verifiedme/accounts/#{account_id}/verifications"

    body = ParamEncoder.encode(params)

    Client.post(config, :interac_verification, url, body)
    |> map_response(&BankVerification.from_map/1)
  end

  @doc """
  Fetch the user's verified information once they have completed the
  redirect flow on Interac's bank page.
  """
  @spec get(Config.t(), String.t(), keyword()) ::
          {:ok, BankVerification.t()} | {:error, Error.t()}
  def get(%Config{} = config, verification_id, _opts \\ []) do
    url =
      "#{Config.bank_account_validator_url(config)}/verifiedme/verifications/#{verification_id}"

    Client.get(config, :interac_verification, url)
    |> map_response(&BankVerification.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end
