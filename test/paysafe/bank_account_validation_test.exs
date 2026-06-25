defmodule Paysafe.BankAccountValidationTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.BankAccountValidation
  alias Paysafe.Types.BankVerification

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 creates a redirect-based verification session", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/bankaccountvalidator/v1/accounts/test-account/verifications",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["accountTypes"] == ["SAVING", "CHEQUING"]

        resp = %{
          "id" => "6a275b7c-6f11-4ed1-ae77-21071724574a",
          "sessionId" => "Mjg2MDhmYTEtYTVjZi00MDg5",
          "status" => "INITIATED",
          "merchantRefNum" => "1323563",
          "accountTypes" => ["SAVING", "CHEQUING"],
          "currencyCodes" => ["CAD", "USD"],
          "links" => [
            %{
              "rel" => "redirect_bank_validation",
              "href" =>
                "https://api.test.paysafe.com/bankaccountvalidator/v1/redirect?sessionId=Mjg2MDhmYTEtYTVjZi00MDg5"
            }
          ]
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %BankVerification{} = verification} =
             BankAccountValidation.create(config, %{
               merchant_ref_num: "1323563",
               profile: %{first_name: "John", last_name: "Smith", locale: "en_CA"},
               account_types: ["SAVING", "CHEQUING"],
               currency_codes: ["CAD", "USD"],
               return_links: [%{rel: "default", href: "https://mysite.com/return"}]
             })

    assert verification.status == :initiated

    assert BankVerification.redirect_url(verification) ==
             "https://api.test.paysafe.com/bankaccountvalidator/v1/redirect?sessionId=Mjg2MDhmYTEtYTVjZi00MDg5"
  end

  test "get/3 looks up a verification without nesting under /accounts", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/bankaccountvalidator/v1/verifications/verification-1",
      fn conn ->
        Plug.Conn.resp(
          conn,
          200,
          Jason.encode!(%{"id" => "verification-1", "status" => "COMPLETED"})
        )
      end
    )

    assert {:ok, verification} = BankAccountValidation.get(config, "verification-1")
    assert verification.status == :completed
  end

  test "parses the exact verified real response shape, including lowercase bankscheme", %{
    bypass: bypass
  } do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/bankaccountvalidator/v1/accounts/test-account/verifications",
      fn conn ->
        resp = %{
          "merchantRefNum" => "1323563",
          "profile" => %{
            "firstName" => "John",
            "middleName" => "James",
            "lastName" => "Smith",
            "locale" => "en_CA"
          },
          "accountTypes" => ["SAVING", "CHEQUING"],
          "currencyCodes" => ["CAD", "USD"],
          "returnLinks" => [%{"rel" => "default", "href" => "https://mysite.com/return"}],
          "bankscheme" => "ACH",
          "id" => "6a275b7c-6f11-4ed1-ae77-21071724574a",
          "sessionId" => "MjM5NWRlMTQtNDE4Yy0xMWU5LWIyMTAtZDY2M2JkODczZDkz",
          "status" => "INITIATED",
          "links" => [
            %{
              "rel" => "redirect_bank_validation",
              "href" =>
                "https://api.paysafe.com/bankaccountvalidator/v1/redirect?sessionId=MjM5NWRlMTQtNDE4Yy0xMWU5LWIyMTAtZDY2M2JkODczZDkz"
            }
          ]
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, verification} =
             BankAccountValidation.create(config, %{
               merchant_ref_num: "1323563",
               profile: %{
                 first_name: "John",
                 middle_name: "James",
                 last_name: "Smith",
                 locale: "en_CA"
               },
               account_types: ["SAVING", "CHEQUING"],
               currency_codes: ["CAD", "USD"],
               return_links: [%{rel: "default", href: "https://mysite.com/return"}],
               bankscheme: "ACH"
             })

    assert verification.id == "6a275b7c-6f11-4ed1-ae77-21071724574a"
    assert verification.session_id == "MjM5NWRlMTQtNDE4Yy0xMWU5LWIyMTAtZDY2M2JkODczZDkz"
    assert verification.bank_scheme == "ACH"
    assert verification.status == :initiated

    assert BankVerification.redirect_url(verification) ==
             "https://api.paysafe.com/bankaccountvalidator/v1/redirect?sessionId=MjM5NWRlMTQtNDE4Yy0xMWU5LWIyMTAtZDY2M2JkODczZDkz"
  end
end
