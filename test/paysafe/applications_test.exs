defmodule Paysafe.ApplicationsTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.Applications
  alias Paysafe.Types.Application

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 creates a draft application", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/merchant/v1/applications", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["merchantDescriptor"] == "ACME Corp"

      resp = %{"id" => "app-1", "status" => "DRAFT"}
      Plug.Conn.resp(conn, 200, Jason.encode!(resp))
    end)

    assert {:ok, %Application{} = app} =
             Applications.create(config, %{
               merchant_descriptor: "ACME Corp",
               currency_code: "USD"
             })

    assert app.status == :draft
  end

  test "get/3 retrieves an application by ID", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "GET", "/merchant/v1/applications/app-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "app-1", "status" => "IN_REVIEW"}))
    end)

    assert {:ok, app} = Applications.get(config, "app-1")
    assert app.status == :in_review
  end

  test "update/4 updates a draft application via PUT", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "PUT", "/merchant/v1/applications/app-1", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["currencyCode"] == "EUR"

      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "app-1", "status" => "DRAFT"}))
    end)

    assert {:ok, _app} = Applications.update(config, "app-1", %{currency_code: "EUR"})
  end

  test "submit/3 submits the application via PATCH", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "PATCH", "/merchant/v1/applications/app-1", fn conn ->
      Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "app-1", "status" => "SUBMITTED"}))
    end)

    assert {:ok, app} = Applications.submit(config, "app-1")
    assert app.status == :submitted
  end

  test "get_terms_and_conditions/3 retrieves terms", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/merchant/v1/applications/app-1/termsandconditions",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"terms" => "Lorem ipsum..."}))
      end
    )

    assert {:ok, %{"terms" => _}} = Applications.get_terms_and_conditions(config, "app-1")
  end

  test "upload_document/4 uploads a supporting document", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/merchant/v1/applications/app-1/documents", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["documentType"] == "BANK_STATEMENT"

      Plug.Conn.resp(conn, 200, Jason.encode!(%{"status" => "UPLOADED"}))
    end)

    assert {:ok, %{"status" => "UPLOADED"}} =
             Applications.upload_document(config, "app-1", %{
               document_type: "BANK_STATEMENT",
               file_content: "base64==",
               file_name: "statement.pdf"
             })
  end
end
