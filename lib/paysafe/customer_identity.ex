defmodule Paysafe.CustomerIdentity do
  @moduledoc """
  Customer Identity (KYC) API.

  Perform AML/KYC identity verification checks on customers with a single
  API request. Available globally (CA, EU/UK, US).

  Base path: `/customeridentification/v1/identityprofiles`. Note this is a
  **flat resource** — it is not nested under `/accounts/{account_id}` like
  most other Payments API resources.

  ## Example

      {:ok, profile} = Paysafe.CustomerIdentity.verify(config, %{
        merchant_ref_num: "KYC_1520461749",
        profile: %{
          first_name: "John",
          last_name: "Smith",
          email: "john.smith@myemail.com",
          current_address: %{
            street: "100 Queen Street West",
            street2: "Unit 201",
            city: "Toronto",
            state: "ON",
            country: "CA",
            zip: "M5H 2N2",
            months_at_address: "20",
            phone: "647-788-3901"
          },
          date_of_birth: %{day: "25", month: "12", year: "1980"}
        },
        customer_ip: "1.1.1.1",
        vendor_check: "EID_COMPARE"
      })

      profile.decision  #=> :success | :error | :fail | :outsort

  `:success` means the customer passed. `:error` means a downstream provider
  issue occurred — use `rerun/3` with the returned `id` to retry. `:fail`
  means the customer failed the check outright. `:outsort` means the result
  was inconclusive and you should manually verify via documents.
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.IdentityProfile

  @doc """
  Submit an identity verification request.

  ## Parameters

    * `:merchant_ref_num` (required) — Your unique reference number.
    * `:profile` (required) — Map with `first_name`, `last_name`, `email`,
       `current_address`, `date_of_birth`, and other identity fields.
    * `:card` — Optional card details, when checking identity alongside a
       card payment.
    * `:customer_ip` — Customer's IP address.
    * `:vendor_check` or `:workflow_id` — Determines which downstream KYC
       provider(s) process the request. Paysafe will advise which to use.
  """
  @spec verify(Config.t(), map(), keyword()) :: {:ok, IdentityProfile.t()} | {:error, Error.t()}
  def verify(%Config{} = config, params, _opts \\ []) do
    url = "#{Config.customer_identification_url(config)}/identityprofiles"
    body = ParamEncoder.encode(params)

    Client.post(config, :customer_identity, url, body)
    |> map_response(&IdentityProfile.from_map/1)
  end

  @doc """
  Retrieve a previously submitted identity profile by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) ::
          {:ok, IdentityProfile.t()} | {:error, Error.t()}
  def get(%Config{} = config, profile_id, _opts \\ []) do
    url = "#{Config.customer_identification_url(config)}/identityprofiles/#{profile_id}"

    Client.get(config, :customer_identity, url)
    |> map_response(&IdentityProfile.from_map/1)
  end

  @doc """
  Rerun a failed identity check.

  Only rerun a check whose `decision` was `:error` — this indicates the
  request could not be completed for a transient reason (e.g. a downstream
  provider timeout). **Do not** rerun a check whose `decision` was `:fail`;
  resubmitting will return the same `:fail` decision again.
  """
  @spec rerun(Config.t(), String.t(), keyword()) ::
          {:ok, IdentityProfile.t()} | {:error, Error.t()}
  def rerun(%Config{} = config, profile_id, _opts \\ []) do
    url =
      "#{Config.customer_identification_url(config)}/identityprofiles/#{profile_id}/rerunfailedchecks"

    Client.post(config, :customer_identity, url, %{})
    |> map_response(&IdentityProfile.from_map/1)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end
