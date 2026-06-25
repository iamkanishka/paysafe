defmodule Paysafe.Payments.PaymentsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Payments
  alias Paysafe.Types.Payment

  setup do
    {:ok, bypass: Bypass.open()}
  end

  describe "create/3" do
    test "creates a payment at the flat /payments endpoint", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/payments", fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["paymentHandleToken"] == "TOKEN123"
        assert decoded["settleWithAuth"] == true

        resp = %{
          "id" => "pay-1",
          "merchantRefNum" => "order-001",
          "amount" => 5000,
          "currencyCode" => "USD",
          "status" => "COMPLETED",
          "settleWithAuth" => true,
          "cardType" => "VI",
          "lastDigits" => "1091"
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end)

      assert {:ok, %Payment{} = payment} =
               Payments.create(config, %{
                 merchant_ref_num: "order-001",
                 amount: 5000,
                 currency_code: "USD",
                 settle_with_auth: true,
                 payment_handle_token: "TOKEN123"
               })

      assert payment.status == :completed
      assert payment.last_digits == "1091"
    end
  end

  describe "get/3" do
    test "retrieves a payment by ID at the flat endpoint", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/paymenthub/v1/payments/pay-1", fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "pay-1", "status" => "PROCESSING"}))
      end)

      assert {:ok, payment} = Payments.get(config, "pay-1")
      assert payment.status == :processing
    end
  end

  describe "list/2" do
    test "lists payments with camelCased filter query params", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/paymenthub/v1/payments", fn conn ->
        assert conn.query_string =~ "merchantRefNum=order-001"

        resp = %{"payments" => [%{"id" => "pay-1", "status" => "COMPLETED"}]}
        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end)

      assert {:ok, [payment]} = Payments.list(config, merchant_ref_num: "order-001")
      assert payment.id == "pay-1"
    end

    test "returns an empty list when no payments match", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/paymenthub/v1/payments", fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"payments" => []}))
      end)

      assert {:ok, []} = Payments.list(config)
    end
  end

  describe "cancel/3" do
    test "cancels an authorized payment at the flat endpoint", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/payments/pay-1/cancels", fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "pay-1", "status" => "CANCELLED"}))
      end)

      assert {:ok, payment} = Payments.cancel(config, "pay-1")
      assert payment.status == :cancelled
    end
  end
end
