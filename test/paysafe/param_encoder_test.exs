defmodule Paysafe.ParamEncoderTest do
  use ExUnit.Case, async: true

  alias Paysafe.ParamEncoder

  describe "camelize/1" do
    test "converts snake_case atoms" do
      assert ParamEncoder.camelize(:merchant_ref_num) == "merchantRefNum"
    end

    test "converts snake_case strings" do
      assert ParamEncoder.camelize("card_expiry") == "cardExpiry"
    end

    test "leaves single-word keys unchanged" do
      assert ParamEncoder.camelize(:amount) == "amount"
      assert ParamEncoder.camelize("amount") == "amount"
    end

    test "handles already-camelCase input gracefully" do
      assert ParamEncoder.camelize("cardNum") == "cardNum"
    end

    test "handles multi-underscore keys" do
      assert ParamEncoder.camelize(:three_ds_merchant_url) == "threeDsMerchantUrl"
    end
  end

  describe "camelize_keys/1" do
    test "recursively camelizes nested maps" do
      input = %{
        merchant_ref_num: "x",
        card: %{card_expiry: %{month: 12, year: 2030}}
      }

      assert ParamEncoder.camelize_keys(input) == %{
               "merchantRefNum" => "x",
               "card" => %{"cardExpiry" => %{"month" => 12, "year" => 2030}}
             }
    end

    test "recursively camelizes lists of maps" do
      input = %{addresses: [%{street_name: "Main St"}, %{street_name: "2nd Ave"}]}

      assert ParamEncoder.camelize_keys(input) == %{
               "addresses" => [%{"streetName" => "Main St"}, %{"streetName" => "2nd Ave"}]
             }
    end

    test "leaves scalar values unchanged" do
      assert ParamEncoder.camelize_keys(42) == 42
      assert ParamEncoder.camelize_keys("hello") == "hello"
      assert ParamEncoder.camelize_keys(nil) == nil
    end
  end

  describe "deep_clean/1" do
    test "strips top-level nil values" do
      assert ParamEncoder.deep_clean(%{"a" => 1, "b" => nil}) == %{"a" => 1}
    end

    test "strips nested nil values" do
      input = %{"a" => %{"b" => nil, "c" => 1}}
      assert ParamEncoder.deep_clean(input) == %{"a" => %{"c" => 1}}
    end

    test "preserves false and zero (only strips actual nils)" do
      input = %{"a" => false, "b" => 0, "c" => nil}
      assert ParamEncoder.deep_clean(input) == %{"a" => false, "b" => 0}
    end

    test "cleans nested lists" do
      input = %{"items" => [%{"a" => nil, "b" => 1}]}
      assert ParamEncoder.deep_clean(input) == %{"items" => [%{"b" => 1}]}
    end
  end

  describe "encode/1" do
    test "camelizes and strips nils in one pass" do
      input = %{
        merchant_ref_num: "order-1",
        card: %{cvv: nil, card_num: "4111111111111111"}
      }

      assert ParamEncoder.encode(input) == %{
               "merchantRefNum" => "order-1",
               "card" => %{"cardNum" => "4111111111111111"}
             }
    end
  end

  describe "encode_query/1" do
    test "camelizes keyword list keys for query strings" do
      result = ParamEncoder.encode_query(merchant_ref_num: "abc", limit: 10)
      assert result == "merchantRefNum=abc&limit=10"
    end

    test "rejects nil values" do
      result = ParamEncoder.encode_query(limit: 10, offset: nil)
      assert result == "limit=10"
    end
  end
end
