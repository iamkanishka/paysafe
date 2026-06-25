defmodule Paysafe.Payments.SettlementsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Settlements

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/4 settles an authorized payment at /payments/{paymentId}/settlements", %{
    bypass: bypass
  } do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/payments/pay-1/settlements", fn conn ->
      resp = %{"id" => "settle-1", "amount" => 5000, "status" => "COMPLETED"}
      Plug.Conn.resp(conn, 200, Jason.encode!(resp))
    end)

    assert {:ok, settlement} =
             Settlements.create(config, "pay-1", %{merchant_ref_num: "ref-1", amount: 5000})

    assert settlement.status == :completed
  end

  test "get/3 retrieves a settlement at the flat /settlements/{id} endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "GET", "/paymenthub/v1/settlements/settle-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "settle-1", "status" => "PENDING"}))
    end)

    assert {:ok, settlement} = Settlements.get(config, "settle-1")
    assert settlement.status == :pending
  end

  test "cancel/3 cancels a pending settlement at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/settlements/settle-1/cancels", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "settle-1", "status" => "CANCELLED"}))
    end)

    assert {:ok, settlement} = Settlements.cancel(config, "settle-1")
    assert settlement.status == :cancelled
  end
end

defmodule Paysafe.Payments.RefundsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Refunds

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/4 issues a refund nested under /settlements/{settlementId}/refunds, NOT /payments/{id}/refunds",
       %{bypass: bypass} do
    config = bypass_config(bypass)

    # Critical: this is the settlement ID (== payment ID when settleWithAuth was true),
    # and the path is /settlements/.../refunds, never /payments/.../refunds.
    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/settlements/settle-1/refunds", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "refund-1", "status" => "COMPLETED"}))
    end)

    assert {:ok, refund} =
             Refunds.create(config, "settle-1", %{merchant_ref_num: "ref-1", amount: 2000})

    assert refund.status == :completed
  end

  test "get/3 retrieves a refund at the flat /refunds/{id} endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "GET", "/paymenthub/v1/refunds/refund-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "refund-1", "status" => "PROCESSING"}))
    end)

    assert {:ok, refund} = Refunds.get(config, "refund-1")
    assert refund.status == :processing
  end

  test "cancel/3 cancels a pending refund at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/refunds/refund-1/cancels", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "refund-1", "status" => "CANCELLED"}))
    end)

    assert {:ok, refund} = Refunds.cancel(config, "refund-1")
    assert refund.status == :cancelled
  end
end

defmodule Paysafe.Payments.PayoutsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Payouts

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "standalone_credit/3 creates a payout at the flat endpoint with accountId in body", %{
    bypass: bypass
  } do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/standalonecredits", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["paymentHandleToken"] == "TOKEN-PAYOUT"
      assert decoded["accountId"] == "test-account"

      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "credit-1", "status" => "COMPLETED"}))
    end)

    assert {:ok, %{"id" => "credit-1"}} =
             Payouts.standalone_credit(config, %{
               merchant_ref_num: "ref-1",
               amount: 1000,
               currency_code: "USD",
               payment_handle_token: "TOKEN-PAYOUT"
             })
  end

  test "original_credit/3 creates an iGaming payout at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/originalcredits", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "credit-2"}))
    end)

    assert {:ok, %{"id" => "credit-2"}} =
             Payouts.original_credit(config, %{
               merchant_ref_num: "ref-2",
               amount: 500,
               currency_code: "USD",
               payment_handle_token: "TOKEN-OC"
             })
  end

  test "cancel_standalone_credit/3 cancels a payout at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/paymenthub/v1/standalonecredits/credit-1/cancels",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"status" => "CANCELLED"}))
      end
    )

    assert {:ok, %{"status" => "CANCELLED"}} =
             Payouts.cancel_standalone_credit(config, "credit-1")
  end
end

defmodule Paysafe.Payments.VerificationsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Verifications

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 verifies a card at the flat /verifications endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/verifications", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "verify-1", "status" => "COMPLETED"}))
    end)

    assert {:ok, %{"id" => "verify-1"}} =
             Verifications.create(config, %{
               merchant_ref_num: "ref-1",
               payment_handle_token: "TOKEN-V",
               currency_code: "USD"
             })
  end
end
