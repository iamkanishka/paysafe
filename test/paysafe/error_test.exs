defmodule Paysafe.ErrorTest do
  use ExUnit.Case, async: true

  alias Paysafe.Error

  describe "from_response/2" do
    test "parses a standard API error" do
      body = %{
        "error" => %{
          "code" => "3022",
          "message" => "Insufficient funds"
        }
      }

      err = Error.from_response(body, 402)

      assert err.kind == :api_error
      assert err.code == "3022"
      assert err.message == "Insufficient funds"
      assert err.http_status == 402
    end

    test "parses field errors" do
      body = %{
        "error" => %{
          "code" => "5500",
          "message" => "Request validation failed",
          "fieldErrors" => [
            %{"field" => "card.cardExpiry.year", "error" => "Invalid expiry year"}
          ]
        }
      }

      err = Error.from_response(body, 400)

      assert [%{field: "card.cardExpiry.year", error: "Invalid expiry year"}] = err.field_errors
    end

    test "marks known retryable codes as retryable" do
      body = %{"error" => %{"code" => "3028", "message" => "Gateway error"}}
      err = Error.from_response(body, 500)
      assert err.retryable? == true
    end

    test "marks retryable HTTP statuses as retryable even with unknown code" do
      body = %{"error" => %{"code" => "9999", "message" => "Unknown"}}
      err = Error.from_response(body, 503)
      assert err.retryable? == true
    end

    test "marks non-retryable codes as not retryable" do
      body = %{"error" => %{"code" => "3007", "message" => "Invalid amount"}}
      err = Error.from_response(body, 400)
      assert err.retryable? == false
    end

    test "falls back to top-level message when error key absent" do
      body = %{"message" => "Something went wrong"}
      err = Error.from_response(body, 500)
      assert err.message == "Something went wrong"
    end

    test "defaults to unknown message when nothing present" do
      err = Error.from_response(%{}, 500)
      assert err.message == "Unknown API error"
    end
  end

  describe "http_error/1" do
    test "maps timeout reason" do
      err = Error.http_error(%{reason: :timeout})
      assert err.kind == :timeout
      assert err.retryable? == true
    end

    test "maps closed connection reason" do
      err = Error.http_error(%{reason: :closed})
      assert err.kind == :http_error
      assert err.retryable? == true
    end

    test "maps unknown reasons as non-retryable http_error" do
      err = Error.http_error(%{reason: :nxdomain})
      assert err.kind == :http_error
      assert err.retryable? == false
    end
  end

  describe "rate_limited/0" do
    test "builds a retryable rate-limit error" do
      err = Error.rate_limited()
      assert err.kind == :rate_limited
      assert err.retryable? == true
    end
  end

  describe "invalid_params/1" do
    test "accepts a plain string" do
      err = Error.invalid_params("bad input")
      assert err.kind == :invalid_params
      assert err.message == "bad input"
      assert err.retryable? == false
    end

    test "accepts a NimbleOptions.ValidationError" do
      nimble_err = %NimbleOptions.ValidationError{message: "required option :foo not found"}
      err = Error.invalid_params(nimble_err)
      assert err.kind == :invalid_params
      assert err.message =~ "foo"
    end
  end

  describe "webhook_mismatch/0" do
    test "builds a non-retryable signature mismatch error" do
      err = Error.webhook_mismatch()
      assert err.kind == :webhook_signature_mismatch
      assert err.retryable? == false
    end
  end

  describe "String.Chars protocol" do
    test "renders a readable error string" do
      err = %Error{kind: :api_error, code: "3022", message: "Insufficient funds"}
      assert to_string(err) == "Paysafe.Error(api_error) [3022]: Insufficient funds"
    end

    test "omits code segment when code is blank" do
      err = %Error{kind: :timeout, code: nil, message: "Request timed out"}
      assert to_string(err) == "Paysafe.Error(timeout): Request timed out"
    end
  end
end
