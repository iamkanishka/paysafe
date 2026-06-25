defmodule Paysafe.Scheduler.PlansTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Scheduler.Plans
  alias Paysafe.Types.Plan

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 creates a billing plan", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/subscriptionsplans/v1/accounts/test-account/plans",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["name"] == "Monthly Pro"
        assert decoded["interval"] == "MONTHLY"

        resp = %{
          "id" => "plan-1",
          "name" => "Monthly Pro",
          "amount" => 1999,
          "currencyCode" => "USD",
          "billingCycle" => "MONTHLY",
          "status" => "ACTIVE"
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %Plan{} = plan} =
             Plans.create(config, %{
               name: "Monthly Pro",
               amount: 1999,
               currency_code: "USD",
               interval: "MONTHLY"
             })

    assert plan.status == :active
    assert plan.billing_cycle == :monthly
  end

  test "list/2 returns all plans", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/subscriptionsplans/v1/accounts/test-account/plans",
      fn conn ->
        resp = %{"plans" => [%{"id" => "plan-1"}, %{"id" => "plan-2"}]}
        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, [plan1, plan2]} = Plans.list(config)
    assert plan1.id == "plan-1"
    assert plan2.id == "plan-2"
  end

  test "update/3 patches mutable plan fields", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "PATCH",
      "/subscriptionsplans/v1/accounts/test-account/plans/plan-1",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["amount"] == 2499

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "plan-1", "amount" => 2499}))
      end
    )

    assert {:ok, _plan} = Plans.update(config, "plan-1", %{amount: 2499})
  end

  test "delete/2 discontinues a plan", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "DELETE",
      "/subscriptionsplans/v1/accounts/test-account/plans/plan-1",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{}))
      end
    )

    assert {:ok, _} = Plans.delete(config, "plan-1")
  end
end

defmodule Paysafe.Scheduler.SubscriptionsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Scheduler.Subscriptions
  alias Paysafe.Types.Subscription

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 creates a subscription", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/subscriptionsplans/v1/accounts/test-account/subscriptions",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["planId"] == "plan-1"
        assert decoded["paymentHandleToken"] == "MUT-TOKEN"

        resp = %{
          "id" => "sub-1",
          "planId" => "plan-1",
          "status" => "FUTURE",
          "nextPaymentDate" => "2026-07-01"
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %Subscription{} = sub} =
             Subscriptions.create(config, %{
               plan_id: "plan-1",
               merchant_customer_id: "cust-1",
               payment_handle_token: "MUT-TOKEN",
               merchant_ref_num: "sub-ref-1"
             })

    assert sub.status == :future
    assert sub.next_payment_date == "2026-07-01"
  end

  test "list/2 sends camelCased filter query params", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/subscriptionsplans/v1/accounts/test-account/subscriptions",
      fn conn ->
        assert conn.query_string =~ "planId=plan-1"
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"subscriptions" => []}))
      end
    )

    assert {:ok, []} = Subscriptions.list(config, plan_id: "plan-1")
  end

  test "suspend/3 sets status to SUSPENDED", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "PATCH",
      "/subscriptionsplans/v1/accounts/test-account/subscriptions/sub-1",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        assert Jason.decode!(raw_body) == %{"status" => "SUSPENDED"}

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "sub-1", "status" => "SUSPENDED"}))
      end
    )

    assert {:ok, sub} = Subscriptions.suspend(config, "sub-1")
    assert sub.status == :suspended
  end

  test "reactivate/3 sets status to ACTIVE", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "PATCH",
      "/subscriptionsplans/v1/accounts/test-account/subscriptions/sub-1",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        assert Jason.decode!(raw_body) == %{"status" => "ACTIVE"}

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "sub-1", "status" => "ACTIVE"}))
      end
    )

    assert {:ok, sub} = Subscriptions.reactivate(config, "sub-1")
    assert sub.status == :active
  end

  test "cancel/3 sets status to CANCELLED", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "PATCH",
      "/subscriptionsplans/v1/accounts/test-account/subscriptions/sub-1",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        assert Jason.decode!(raw_body) == %{"status" => "CANCELLED"}

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "sub-1", "status" => "CANCELLED"}))
      end
    )

    assert {:ok, sub} = Subscriptions.cancel(config, "sub-1")
    assert sub.status == :cancelled
  end
end
