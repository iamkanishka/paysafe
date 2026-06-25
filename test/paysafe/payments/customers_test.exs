defmodule Paysafe.Payments.CustomersTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Payments.Customers
  alias Paysafe.Types.Customer

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 creates a customer profile at the flat /customers endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/paymenthub/v1/customers", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["merchantCustomerId"] == "cust-001"
      assert decoded["firstName"] == "Jane"
      assert decoded["accountId"] == "test-account"

      resp = %{"id" => "cust-id-1", "merchantCustomerId" => "cust-001", "firstName" => "Jane"}
      Plug.Conn.resp(conn, 200, Jason.encode!(resp))
    end)

    assert {:ok, %Customer{} = customer} =
             Customers.create(config, %{
               merchant_customer_id: "cust-001",
               first_name: "Jane",
               last_name: "Doe"
             })

    assert customer.id == "cust-id-1"
    assert customer.first_name == "Jane"
  end

  test "get/3 retrieves a customer profile at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "GET", "/paymenthub/v1/customers/cust-id-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "cust-id-1"}))
    end)

    assert {:ok, customer} = Customers.get(config, "cust-id-1")
    assert customer.id == "cust-id-1"
  end

  test "get_by_merchant_customer_id/3 queries by merchantCustomerId", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "GET", "/paymenthub/v1/customers", fn conn ->
      assert conn.query_string =~ "merchantCustomerId=cust-001"

      Plug.Conn.resp(
        conn,
        200,
        Jason.encode!(%{"id" => "cust-id-1", "merchantCustomerId" => "cust-001"})
      )
    end)

    assert {:ok, customer} = Customers.get_by_merchant_customer_id(config, "cust-001")
    assert customer.merchant_customer_id == "cust-001"
  end

  test "update/4 updates customer fields at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "PUT", "/paymenthub/v1/customers/cust-id-1", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["email"] == "jane@example.com"

      Plug.Conn.resp(
        conn,
        200,
        Jason.encode!(%{"id" => "cust-id-1", "email" => "jane@example.com"})
      )
    end)

    assert {:ok, customer} = Customers.update(config, "cust-id-1", %{email: "jane@example.com"})
    assert customer.email == "jane@example.com"
  end

  test "delete/3 deletes a customer profile at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "DELETE", "/paymenthub/v1/customers/cust-id-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{}))
    end)

    assert {:ok, _} = Customers.delete(config, "cust-id-1")
  end

  test "create_payment_handle/4 converts a SUT to a MUT at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/paymenthub/v1/customers/cust-id-1/paymenthandles",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["paymentHandleTokenFrom"] == "SUT-TOKEN"

        resp = %{"paymentHandleToken" => "MUT-TOKEN", "usage" => "MULTI_USE"}
        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %{"paymentHandleToken" => "MUT-TOKEN"}} =
             Customers.create_payment_handle(config, "cust-id-1", %{
               merchant_ref_num: "ref-1",
               payment_handle_token_from: "SUT-TOKEN"
             })
  end

  test "list_payment_handles/3 lists saved instruments at the flat endpoint", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/paymenthub/v1/customers/cust-id-1/paymenthandles",
      fn conn ->
        resp = %{"paymentHandles" => [%{"id" => "ph-1"}, %{"id" => "ph-2"}]}
        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, [%{"id" => "ph-1"}, %{"id" => "ph-2"}]} =
             Customers.list_payment_handles(config, "cust-id-1")
  end

  test "delete_payment_handle/4 removes a saved instrument at the flat endpoint", %{
    bypass: bypass
  } do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "DELETE",
      "/paymenthub/v1/customers/cust-id-1/paymenthandles/ph-1",
      fn conn -> Plug.Conn.resp(conn, 200, Jason.encode!(%{})) end
    )

    assert {:ok, _} = Customers.delete_payment_handle(config, "cust-id-1", "ph-1")
  end

  test "create_single_use_customer_token/3 tokenizes the full saved profile", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/paymenthub/v1/customers/cust-id-1/singleusecustomertokens",
      fn conn ->
        resp = %{
          "singleUseCustomerToken" => "SUCT-abc123",
          "paymentHandles" => [%{"paymentHandleToken" => "PH-saved-card-1"}]
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %{"singleUseCustomerToken" => "SUCT-abc123"}} =
             Customers.create_single_use_customer_token(config, "cust-id-1")
  end
end
