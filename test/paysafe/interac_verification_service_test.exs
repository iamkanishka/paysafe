defmodule Paysafe.InteracVerificationServiceTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.InteracVerificationService
  alias Paysafe.Types.BankVerification

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "create/3 posts to the /verifiedme sub-path under the shared base", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/bankaccountvalidator/v1/verifiedme/accounts/test-account/verifications",
      fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        decoded = Jason.decode!(raw_body)
        assert decoded["merchantRefNum"] == "1323563"

        resp = %{
          "id" => "verif-1",
          "sessionId" => "session-abc",
          "status" => "INITIATED",
          "links" => [
            %{
              "rel" => "redirect_bank_validation",
              "href" => "https://example.com/redirect?sessionId=session-abc"
            }
          ]
        }

        Plug.Conn.resp(conn, 200, Jason.encode!(resp))
      end
    )

    assert {:ok, %BankVerification{} = verification} =
             InteracVerificationService.create(config, %{
               merchant_ref_num: "1323563",
               locale: "en_CA",
               return_links: [%{rel: "default", href: "https://mysite.com/return"}]
             })

    assert verification.status == :initiated

    assert BankVerification.redirect_url(verification) ==
             "https://example.com/redirect?sessionId=session-abc"
  end

  test "get/3 fetches verified identity info from the /verifiedme sub-path", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/bankaccountvalidator/v1/verifiedme/verifications/verif-1",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "verif-1", "status" => "COMPLETED"}))
      end
    )

    assert {:ok, verification} = InteracVerificationService.get(config, "verif-1")
    assert verification.status == :completed
  end
end
