defmodule Paysafe.Payments.PaymentHandlesTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.PaymentHandles
  alias Paysafe.Types.PaymentHandle

  setup do
    {:ok, bypass: Bypass.open()}
  end

  describe "create/3" do
    test "creates a card payment handle at the flat endpoint with accountId in the body", %{
      bypass: bypass
    } do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/paymenthandles", fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)

        assert decoded["merchantRefNum"] == "order-001"
        assert decoded["amount"] == 5000
        assert decoded["accountId"] == "test-account"
        assert decoded["card"]["cardExpiry"]["month"] == 12
        assert decoded["card"]["cardNum"] == "4111111111111111"
        # cvv was nil in the input and must be stripped, not sent as null
        refute Map.has_key?(decoded["card"], "cvv")

        resp = %{
          "id" => "handle-1",
          "merchantRefNum" => "order-001",
          "amount" => 5000,
          "currencyCode" => "USD",
          "status" => "PAYABLE",
          "paymentType" => "CARD",
          "paymentHandleToken" => "TOKEN123",
          "action" => "NONE",
          "usage" => "SINGLE_USE",
          "executionMode" => "SYNCHRONOUS",
          "timeToLiveSeconds" => 299,
          "transactionType" => "PAYMENT"
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end)

      assert {:ok, %PaymentHandle{} = handle} =
               PaymentHandles.create(config, %{
                 merchant_ref_num: "order-001",
                 amount: 5000,
                 currency_code: "USD",
                 payment_type: "CARD",
                 transaction_type: "PAYMENT",
                 card: %{
                   card_expiry: %{month: 12, year: 2030},
                   card_num: "4111111111111111",
                   cvv: nil
                 }
               })

      assert handle.payment_handle_token == "TOKEN123"
      assert handle.status == :payable
      assert handle.action == :none
      assert handle.time_to_live_seconds == 299
    end

    test "uses opts[:account_id] override instead of config default, still in the body", %{
      bypass: bypass
    } do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/paymenthandles", fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["accountId"] == "override-account"

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"status" => "PAYABLE"}))
      end)

      assert {:ok, _handle} =
               PaymentHandles.create(
                 config,
                 %{merchant_ref_num: "x", amount: 100, currency_code: "USD"},
                 account_id: "override-account"
               )
    end

    test "omits accountId entirely when neither config nor opts provide one", %{bypass: bypass} do
      config = %{bypass_config(bypass) | account_id: nil}

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/paymenthandles", fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        refute Map.has_key?(decoded, "accountId")

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"status" => "PAYABLE"}))
      end)

      assert {:ok, _handle} =
               PaymentHandles.create(config, %{
                 merchant_ref_num: "x",
                 amount: 100,
                 currency_code: "USD"
               })
    end

    test "surfaces a card-decline API error", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/paymenthub/v1/paymenthandles", fn conn ->
        body = Jason.encode!(%{"error" => %{"code" => "3022", "message" => "Insufficient funds"}})
        Plug.Conn.resp(conn, 402, body)
      end)

      assert {:error, err} =
               PaymentHandles.create(config, %{
                 merchant_ref_num: "order-002",
                 amount: 999_999_999,
                 currency_code: "USD"
               })

      assert err.code == "3022"
    end
  end

  describe "get/3" do
    test "retrieves a payment handle by ID at the flat endpoint", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/paymenthub/v1/paymenthandles/handle-1", fn conn ->
        resp = %{"id" => "handle-1", "status" => "COMPLETED", "usage" => "SINGLE_USE"}
        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end)

      assert {:ok, handle} = PaymentHandles.get(config, "handle-1")
      assert handle.status == :completed
    end
  end
end
