defmodule Paysafe.Scheduler.Plans do
  @moduledoc """
  Plan operations for the Paysafe Payment Scheduler API.

  A Plan defines the billing parameters for a recurring subscription:
  amount, billing cycle, trial period, retry logic, and add-ons.

  ## Example

      Paysafe.Scheduler.Plans.create(config, %{
        name: "Monthly Pro",
        amount: 1999,
        currency_code: "USD",
        interval: "MONTHLY",
        num_payments: 12,
        payment_method_details: %{
          payment_type: "CARD",
          payment_handle_token: "SCREhpnppPsIqkxO"
        }
      })

  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Plan

  @doc """
  Create a billing plan.

  ## Parameters

    * `:name` (required) — Plan name.
    * `:amount` (required) — Per-cycle amount in minor units.
    * `:currency_code` (required) — ISO 4217 currency code.
    * `:interval` (required) — One of `"DAILY"`, `"WEEKLY"`, `"BI_WEEKLY"`,
       `"MONTHLY"`, `"QUARTERLY"`, `"SEMI_ANNUALLY"`, `"ANNUALLY"`.
    * `:num_payments` — Total number of billing cycles (`nil` for unlimited).
    * `:start_date` — ISO 8601 start date. Defaults to today.
    * `:trial_amount` — Amount for the trial period in minor units.
    * `:trial_period` — Trial duration in `interval` units.
    * `:max_failed_payments` — Max consecutive failures before suspension.
    * `:retry_payment_amount` — Alternate amount to retry after failure.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, Plan.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/plans"
    body = ParamEncoder.encode(params)

    Client.post(config, :scheduler, url, body)
    |> map_response(&Plan.from_map/1)
  end

  @doc """
  Retrieve a plan by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, Plan.t()} | {:error, Error.t()}
  def get(%Config{} = config, plan_id, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/plans/#{plan_id}"

    Client.get(config, :scheduler, url)
    |> map_response(&Plan.from_map/1)
  end

  @doc """
  List all plans.
  """
  @spec list(Config.t(), keyword()) :: {:ok, [Plan.t()]} | {:error, Error.t()}
  def list(%Config{} = config, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/plans"

    Client.get(config, :scheduler, url)
    |> map_list_response(&Plan.from_map/1)
  end

  @doc """
  Update a plan's mutable fields.

  ## Notes

  - Keep amount increases below 20% to comply with card scheme guidelines.
  - Discontinuing a plan prevents new subscriptions but does not affect existing ones.
  """
  @spec update(Config.t(), String.t(), map(), keyword()) :: {:ok, Plan.t()} | {:error, Error.t()}
  def update(%Config{} = config, plan_id, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/plans/#{plan_id}"
    body = ParamEncoder.encode(params)

    Client.patch(config, :scheduler, url, body)
    |> map_response(&Plan.from_map/1)
  end

  @doc """
  Delete (discontinue) a plan.
  """
  @spec delete(Config.t(), String.t(), keyword()) :: {:ok, map()} | {:error, Error.t()}
  def delete(%Config{} = config, plan_id, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/plans/#{plan_id}"
    Client.delete(config, :scheduler, url)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err

  defp map_list_response({:ok, body}, mapper) when is_map(body) do
    items = body["plans"] || body["items"] || []
    {:ok, Enum.map(items, mapper)}
  end

  defp map_list_response({:ok, list}, mapper) when is_list(list) do
    {:ok, Enum.map(list, mapper)}
  end

  defp map_list_response({:error, _} = err, _), do: err
end

defmodule Paysafe.Scheduler.Subscriptions do
  @moduledoc """
  Subscription operations for the Paysafe Payment Scheduler API.

  A Subscription binds a customer (via multi-use token) to a Plan, creating
  the recurring billing schedule.

  ## Flow

  1. Customer makes first payment → you get a single-use token (SUT).
  2. Convert SUT to multi-use token (MUT) via `Paysafe.Payments.Customers.create_payment_handle/4`.
  3. Create a subscription using the MUT and a plan ID.
  4. Paysafe handles all subsequent billing cycles automatically.

  ## Subscription lifecycle

      FUTURE → ACTIVE → SUSPENDED → ACTIVE (re-activated)
                       ↘ CANCELLED
                       ↘ EXPIRED
                       ↘ COMPLETED (all cycles done)
  """

  alias Paysafe.{Client, Config, Error, ParamEncoder}
  alias Paysafe.Types.Subscription

  @doc """
  Create a subscription.

  ## Parameters

    * `:plan_id` (required) — ID of the billing plan.
    * `:merchant_customer_id` (required) — Your customer identifier.
    * `:payment_handle_token` (required) — Multi-use token for recurring billing.
    * `:merchant_ref_num` (required) — Unique subscription reference.
    * `:amount` — Override the plan amount for this subscriber.
    * `:start_date` — ISO 8601 date. Defaults to today.
    * `:num_payments` — Override the plan's total payment count.
    * `:trial_amount` — Override the plan's trial amount.
    * `:initial_amount` — Charge a one-time setup fee on the first cycle.
  """
  @spec create(Config.t(), map(), keyword()) :: {:ok, Subscription.t()} | {:error, Error.t()}
  def create(%Config{} = config, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id
    url = "#{Config.scheduler_url(config)}/accounts/#{account_id}/subscriptions"
    body = ParamEncoder.encode(params)

    Client.post(config, :scheduler, url, body)
    |> map_response(&Subscription.from_map/1)
  end

  @doc """
  Retrieve a subscription by ID.
  """
  @spec get(Config.t(), String.t(), keyword()) :: {:ok, Subscription.t()} | {:error, Error.t()}
  def get(%Config{} = config, subscription_id, opts \\ []) do
    account_id = opts[:account_id] || config.account_id

    url =
      "#{Config.scheduler_url(config)}/accounts/#{account_id}/subscriptions/#{subscription_id}"

    Client.get(config, :scheduler, url)
    |> map_response(&Subscription.from_map/1)
  end

  @doc """
  List subscriptions with optional filtering.

  ## Options

    * `:plan_id` — Filter by plan.
    * `:status` — Filter by subscription status.
    * `:merchant_customer_id` — Filter by customer.
    * `:limit` / `:offset` — Pagination.
  """
  @spec list(Config.t(), keyword()) :: {:ok, [Subscription.t()]} | {:error, Error.t()}
  def list(%Config{} = config, opts \\ []) do
    account_id = opts[:account_id] || config.account_id

    query =
      opts
      |> Keyword.take([:plan_id, :status, :merchant_customer_id, :limit, :offset])
      |> ParamEncoder.encode_query()

    url =
      "#{Config.scheduler_url(config)}/accounts/#{account_id}/subscriptions" <>
        if(query != "", do: "?#{query}", else: "")

    Client.get(config, :scheduler, url)
    |> map_list_response(&Subscription.from_map/1)
  end

  @doc """
  Update a subscription.

  ## Common updates

    * Add extra cycles: pass `num_cycles` to extend billing.
    * Apply a discount: pass `discount_amount` and `discount_num_payments`.
    * Suspend: pass `status: "SUSPENDED"`.
    * Cancel: use `cancel/3` instead.

  ## Notes

  - Keep amount increases below 20% per card scheme guidelines.
  - When re-activating a suspended subscription, the last failed payment is retried.
  """
  @spec update(Config.t(), String.t(), map(), keyword()) ::
          {:ok, Subscription.t()} | {:error, Error.t()}
  def update(%Config{} = config, subscription_id, params, opts \\ []) do
    account_id = opts[:account_id] || config.account_id

    url =
      "#{Config.scheduler_url(config)}/accounts/#{account_id}/subscriptions/#{subscription_id}"

    body = ParamEncoder.encode(params)

    Client.patch(config, :scheduler, url, body)
    |> map_response(&Subscription.from_map/1)
  end

  @doc """
  Cancel a subscription immediately.
  """
  @spec cancel(Config.t(), String.t(), keyword()) ::
          {:ok, Subscription.t()} | {:error, Error.t()}
  def cancel(%Config{} = config, subscription_id, opts \\ []) do
    update(config, subscription_id, %{status: "CANCELLED"}, opts)
  end

  @doc """
  Suspend a subscription (pauses billing; can be re-activated).
  """
  @spec suspend(Config.t(), String.t(), keyword()) ::
          {:ok, Subscription.t()} | {:error, Error.t()}
  def suspend(%Config{} = config, subscription_id, opts \\ []) do
    update(config, subscription_id, %{status: "SUSPENDED"}, opts)
  end

  @doc """
  Re-activate a suspended subscription.
  The last failed payment will be retried; subsequent cycles resume on their
  original schedule.
  """
  @spec reactivate(Config.t(), String.t(), keyword()) ::
          {:ok, Subscription.t()} | {:error, Error.t()}
  def reactivate(%Config{} = config, subscription_id, opts \\ []) do
    update(config, subscription_id, %{status: "ACTIVE"}, opts)
  end

  defp map_response({:ok, body}, mapper), do: {:ok, mapper.(body)}
  defp map_response({:error, _} = err, _), do: err

  defp map_list_response({:ok, body}, mapper) when is_map(body) do
    items = body["subscriptions"] || body["items"] || []
    {:ok, Enum.map(items, mapper)}
  end

  defp map_list_response({:ok, list}, mapper) when is_list(list) do
    {:ok, Enum.map(list, mapper)}
  end

  defp map_list_response({:error, _} = err, _), do: err
end
