defmodule Paysafe.WebhooksTest do
  use ExUnit.Case, async: true

  alias Paysafe.Types.WebhookEvent
  alias Paysafe.Webhooks

  @hmac_key "test-hmac-key-12345"

  defp sign(body, key \\ @hmac_key) do
    :crypto.mac(:hmac, :sha256, key, body) |> Base.encode64()
  end

  describe "verify_signature/3" do
    test "succeeds with a correctly computed signature" do
      body = ~s({"eventName":"PAYMENT_COMPLETED"})
      assert :ok = Webhooks.verify_signature(body, sign(body), @hmac_key)
    end

    test "fails with an incorrect signature" do
      body = ~s({"eventName":"PAYMENT_COMPLETED"})
      bad_sig = Base.encode64("not-the-right-signature")

      assert {:error, err} = Webhooks.verify_signature(body, bad_sig, @hmac_key)
      assert err.kind == :webhook_signature_mismatch
    end

    test "fails when the body has been tampered with" do
      original_body = ~s({"eventName":"PAYMENT_COMPLETED","amount":100})
      tampered_body = ~s({"eventName":"PAYMENT_COMPLETED","amount":999999})
      sig = sign(original_body)

      assert {:error, _err} = Webhooks.verify_signature(tampered_body, sig, @hmac_key)
    end

    test "fails when using the wrong hmac key" do
      body = ~s({"eventName":"PAYMENT_COMPLETED"})
      sig = sign(body, "correct-key")

      assert {:error, _err} = Webhooks.verify_signature(body, sig, "wrong-key")
    end
  end

  describe "verify_and_parse/3" do
    test "verifies and decodes a valid payload" do
      body = Jason.encode!(%{"eventName" => "PAYMENT_HANDLE_PAYABLE", "resourceId" => "abc123"})
      sig = sign(body)

      assert {:ok, %WebhookEvent{} = event} = Webhooks.verify_and_parse(body, sig, @hmac_key)
      assert event.event_name == "PAYMENT_HANDLE_PAYABLE"
      assert event.resource_id == "abc123"
    end

    test "returns a signature mismatch error without attempting to decode" do
      body = "not even valid json"
      bad_sig = Base.encode64("wrong")

      assert {:error, err} = Webhooks.verify_and_parse(body, bad_sig, @hmac_key)
      assert err.kind == :webhook_signature_mismatch
    end

    test "returns invalid_params error for non-binary inputs" do
      assert {:error, err} = Webhooks.verify_and_parse(123, "sig", "key")
      assert err.kind == :invalid_params
    end
  end

  describe "parse/1" do
    test "parses a verified body into a WebhookEvent" do
      body = Jason.encode!(%{"eventName" => "REFUND_COMPLETED", "payload" => %{"id" => "r1"}})
      assert {:ok, event} = Webhooks.parse(body)
      assert event.event_name == "REFUND_COMPLETED"
      assert event.payload == %{"id" => "r1"}
    end
  end

  describe "parse_map/1" do
    test "wraps an already-decoded map" do
      assert {:ok, event} = Webhooks.parse_map(%{"eventName" => "SUBSCRIPTION_CANCELLED"})
      assert event.event_name == "SUBSCRIPTION_CANCELLED"
    end
  end

  describe "event_topic/1" do
    test "categorizes payment handle events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "PAYMENT_HANDLE_COMPLETED"})
      assert Webhooks.event_topic(e) == :payment_handle
    end

    test "categorizes payment events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "PAYMENT_COMPLETED"})
      assert Webhooks.event_topic(e) == :payment
    end

    test "categorizes settlement events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "SETTLEMENT_COMPLETED"})
      assert Webhooks.event_topic(e) == :settlement
    end

    test "categorizes refund events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "REFUND_FAILED"})
      assert Webhooks.event_topic(e) == :refund
    end

    test "categorizes payout events" do
      {:ok, e1} = Webhooks.parse_map(%{"eventName" => "STANDALONE_CREDIT_COMPLETED"})
      {:ok, e2} = Webhooks.parse_map(%{"eventName" => "ORIGINAL_CREDIT_COMPLETED"})
      assert Webhooks.event_topic(e1) == :payout
      assert Webhooks.event_topic(e2) == :payout
    end

    test "categorizes subscription events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "SUBSCRIPTION_PAYMENT_RETRY"})
      assert Webhooks.event_topic(e) == :subscription
    end

    test "categorizes account updater events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "ACCOUNT_UPDATER_BATCH_COMPLETED"})
      assert Webhooks.event_topic(e) == :account_updater
    end

    test "returns :unknown for unrecognised event names" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "SOMETHING_WEIRD"})
      assert Webhooks.event_topic(e) == :unknown
    end

    test "returns :unknown when event_name is nil" do
      {:ok, e} = Webhooks.parse_map(%{})
      assert Webhooks.event_topic(e) == :unknown
    end
  end

  describe "payment_handle_status/1" do
    test "maps all known payment handle event names" do
      mapping = %{
        "PAYMENT_HANDLE_INITIATED" => :initiated,
        "PAYMENT_HANDLE_PROCESSING" => :processing,
        "PAYMENT_HANDLE_PAYABLE" => :payable,
        "PAYMENT_HANDLE_COMPLETED" => :completed,
        "PAYMENT_HANDLE_FAILED" => :failed,
        "PAYMENT_HANDLE_EXPIRED" => :expired,
        "PAYMENT_HANDLE_CANCELLED" => :cancelled
      }

      for {event_name, expected_status} <- mapping do
        {:ok, e} = Webhooks.parse_map(%{"eventName" => event_name})
        assert Webhooks.payment_handle_status(e) == expected_status
      end
    end

    test "returns nil for non-payment-handle events" do
      {:ok, e} = Webhooks.parse_map(%{"eventName" => "PAYMENT_COMPLETED"})
      assert Webhooks.payment_handle_status(e) == nil
    end
  end
end
