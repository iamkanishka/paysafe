defmodule Paysafe.Applications do
  @moduledoc """
  Applications (Merchant Onboarding) API for platform partners.

  Enables platform partners to programmatically onboard sub-merchants.
  Available for Canada and United States.

  Base path: `/merchant/v1/applications`.

  ## Workflow

  1. `create/3` — `POST /merchant/v1/applications`. Creates a draft application.
     From this point the application can still be edited.
  2. `update/4` (optional) — `PUT /merchant/v1/applications/{appId}`. Update any
     field before submission.
  3. `upload_document/4` (optional) — attach supporting documents.
  4. `get_terms_and_conditions/3` — `GET /merchant/v1/applications/{appId}/termsandconditions`.
     Retrieve the terms the merchant must accept.
  5. `submit/3` — `PATCH /merchant/v1/applications/{appId}`. Sends the
     application to Paysafe for review. **The application can no longer be
     modified via the API after this call.**

  Subscribe to webhooks for application status updates rather than polling.

  ## Example

      {:ok, app} = Paysafe.Applications.create(config, %{
        merchant_descriptor: "ACME Corp",
        currency_code: "USD",
        contact: %{first_name: "Jane", last_name: "Doe", email: "jane@acme.com"}
      })

      {:ok, terms} = Paysafe.Applications.get_terms_and_conditions(config, app.id)

      {:ok, submitted} = Paysafe.Applications.submit(config, app.id)
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Application

  @doc """
  Create a draft merchant application.

  See the Paysafe Applications API reference for the full parameter list,
  which varies by country and business type.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, Application.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications"
    body = ParamEncoder.encode(params)

    Client.post(config, :applications, url, body)
    |> map_response(&Application.from_map/1)
  end

  @doc """
  Retrieve an application by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, Application.t()} | {:error, Error.t()}
  def get(%Config{} = config, application_id, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications/#{application_id}"

    Client.get(config, :applications, url)
    |> map_response(&Application.from_map/1)
  end

  @doc """
  Update a draft application. Only possible before `submit/3` is called.
  """
  @spec update(Config.t(), String.t(), map(), keyword()) ::
          {:ok, Application.t()} | {:error, Error.t()}
  def update(%Config{} = config, application_id, params, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications/#{application_id}"
    body = ParamEncoder.encode(params)

    Client.put(config, :applications, url, body)
    |> map_response(&Application.from_map/1)
  end

  @doc """
  Submit the application to Paysafe for review.

  After this call succeeds, the application can no longer be modified via
  the API.
  """
  @spec submit(Config.t(), String.t(), keyword()) ::
          {:ok, Application.t()} | {:error, Error.t()}
  def submit(%Config{} = config, application_id, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications/#{application_id}"

    Client.patch(config, :applications, url, %{})
    |> map_response(&Application.from_map/1)
  end

  @doc """
  Retrieve the terms and conditions the merchant must accept before
  processing can begin.
  """
  @spec get_terms_and_conditions(Config.t(), String.t(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def get_terms_and_conditions(%Config{} = config, application_id, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications/#{application_id}/termsandconditions"
    Client.get(config, :applications, url)
  end

  @doc """
  Upload a supporting document for an application.

  ## Parameters

    * `:document_type` — e.g. `"BANK_STATEMENT"`, `"GOVERNMENT_ID"`.
    * `:file_content` — Base64-encoded file content.
    * `:file_name` — Original file name.

  Documents can be uploaded before or after submission (e.g. when requested
  by a credit underwriter during review).
  """
  @spec upload_document(Config.t(), String.t(), map(), keyword()) ::
          {:ok, map()} | {:error, Error.t()}
  def upload_document(%Config{} = config, application_id, params, _opts \\ []) do
    url = "#{Config.applications_url(config)}/applications/#{application_id}/documents"
    body = ParamEncoder.encode(params)
    Client.post(config, :applications, url, body)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err
end
