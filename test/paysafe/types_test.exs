defmodule Paysafe.TypesTest do
  use ExUnit.Case, async: true

  alias Paysafe.Types.{
    Customer,
    FxRate,
    Payment,
    PaymentHandle,
    Plan,
    Refund,
    Settlement,
    Subscription,
    WebhookEvent
  }

  describe "PaymentHandle.from_map/1" do
    test "parses a complete PAYABLE single-use handle" do
      map = %{
        "id" => "d68d1241-076c-4a24-b705-b5f0f7c5ab78",
        "merchantRefNum" => "order-001",
        "amount" => 5000,
        "currencyCode" => "USD",
        "status" => "PAYABLE",
        "paymentType" => "CARD",
        "paymentHandleToken" => "SCREhpnppPsIqkxO",
        "action" => "NONE",
        "usage" => "SINGLE_USE",
        "executionMode" => "SYNCHRONOUS",
        "timeToLiveSeconds" => 299,
        "transactionType" => "PAYMENT",
        "links" => [%{"rel" => "self", "href" => "https://x"}]
      }

      handle = PaymentHandle.from_map(map)

      assert handle.id == "d68d1241-076c-4a24-b705-b5f0f7c5ab78"
      assert handle.status == :payable
      assert handle.action == :none
      assert handle.usage == :single_use
      assert handle.execution_mode == :synchronous
      assert handle.transaction_type == :payment
      assert handle.time_to_live_seconds == 299
      assert length(handle.links) == 1
      assert handle.raw == map
    end

    test "parses a REDIRECT handle" do
      map = %{"status" => "INITIATED", "action" => "REDIRECT", "usage" => "MULTI_USE"}
      handle = PaymentHandle.from_map(map)

      assert handle.status == :initiated
      assert handle.action == :redirect
      assert handle.usage == :multi_use
    end

    test "parses all known status values" do
      for {raw, expected} <- %{
            "INITIATED" => :initiated,
            "PAYABLE" => :payable,
            "PROCESSING" => :processing,
            "COMPLETED" => :completed,
            "EXPIRED" => :expired,
            "FAILED" => :failed,
            "CANCELLED" => :cancelled,
            "ERROR" => :error
          } do
        handle = PaymentHandle.from_map(%{"status" => raw})
        assert handle.status == expected
      end
    end

    test "defaults transaction_type to :payment for unknown values" do
      handle = PaymentHandle.from_map(%{"transactionType" => "SOMETHING_NEW"})
      assert handle.transaction_type == :payment
    end

    test "handles missing optional fields gracefully" do
      handle = PaymentHandle.from_map(%{})
      assert handle.links == []
      assert handle.return_links == []
      assert handle.id == nil
    end
  end

  describe "Payment.from_map/1" do
    test "parses a completed payment" do
      map = %{
        "id" => "pay-1",
        "merchantRefNum" => "order-001",
        "amount" => 5000,
        "currencyCode" => "USD",
        "status" => "COMPLETED",
        "settleWithAuth" => true,
        "cardType" => "VI",
        "lastDigits" => "1091"
      }

      payment = Payment.from_map(map)
      assert payment.status == :completed
      assert payment.settle_with_auth == true
      assert payment.last_digits == "1091"
    end

    test "defaults unknown status to :processing" do
      payment = Payment.from_map(%{"status" => "WEIRD"})
      assert payment.status == :processing
    end
  end

  describe "Settlement.from_map/1" do
    test "parses fields" do
      s = Settlement.from_map(%{"id" => "s1", "amount" => 100, "status" => "COMPLETED"})
      assert s.id == "s1"
      assert s.status == :completed
    end
  end

  describe "Refund.from_map/1" do
    test "parses fields including error" do
      r = Refund.from_map(%{"status" => "FAILED", "error" => %{"code" => "3001"}})
      assert r.status == :failed
      assert r.error == %{"code" => "3001"}
    end
  end

  describe "Plan.from_map/1" do
    test "parses billing cycle and status" do
      plan =
        Plan.from_map(%{
          "name" => "Monthly Pro",
          "billingCycle" => "MONTHLY",
          "status" => "ACTIVE"
        })

      assert plan.billing_cycle == :monthly
      assert plan.status == :active
    end

    test "defaults unknown billing cycle to :monthly" do
      plan = Plan.from_map(%{"billingCycle" => "FORTNIGHTLY"})
      assert plan.billing_cycle == :monthly
    end
  end

  describe "Subscription.from_map/1" do
    test "parses status and remaining payments" do
      sub =
        Subscription.from_map(%{
          "status" => "SUSPENDED",
          "numPaymentsRemaining" => 5,
          "nextPaymentDate" => "2026-07-01"
        })

      assert sub.status == :suspended
      assert sub.num_payments_remaining == 5
      assert sub.next_payment_date == "2026-07-01"
    end
  end

  describe "Customer.from_map/1" do
    test "parses profile fields" do
      c =
        Customer.from_map(%{
          "id" => "cust-1",
          "merchantCustomerId" => "mc-1",
          "firstName" => "Jane",
          "cards" => [%{"id" => "card-1"}]
        })

      assert c.first_name == "Jane"
      assert length(c.cards) == 1
    end
  end

  describe "WebhookEvent.from_map/1" do
    test "parses event envelope fields" do
      e =
        WebhookEvent.from_map(%{
          "eventName" => "PAYMENT_COMPLETED",
          "resourceId" => "abc",
          "payload" => %{"foo" => "bar"}
        })

      assert e.event_name == "PAYMENT_COMPLETED"
      assert e.resource_id == "abc"
      assert e.payload == %{"foo" => "bar"}
    end
  end

  describe "FxRate.from_map/1" do
    test "parses rate fields" do
      r =
        FxRate.from_map(%{
          "fromCurrency" => "GBP",
          "toCurrency" => "EUR",
          "rate" => 1.1834,
          "expiry" => "2026-07-01T00:00:00Z"
        })

      assert r.from_currency == "GBP"
      assert r.rate == 1.1834
    end
  end
end
