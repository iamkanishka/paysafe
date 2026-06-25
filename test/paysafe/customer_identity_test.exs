defmodule Paysafe.CustomerIdentityTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1]

  alias Paysafe.CustomerIdentity
  alias Paysafe.Types.IdentityProfile

  setup do
    {:ok, bypass: Bypass.open()}
  end

  test "verify/3 submits a KYC check to the flat /identityprofiles resource", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/customeridentification/v1/identityprofiles", fn conn ->
      {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
      decoded = Jason.decode!(raw_body)
      assert decoded["merchantRefNum"] == "KYC_1520461749"
      assert decoded["profile"]["firstName"] == "John"

      resp = %{
        "id" => "86dcb68d-cbd0-4878-8da7-ffc0e6554513",
        "decision" => "SUCCESS",
        "merchantRefNum" => "KYC_1520461749"
      }

      Plug.Conn.resp(conn, 200, Jason.encode!(resp))
    end)

    assert {:ok, %IdentityProfile{} = profile} =
             CustomerIdentity.verify(config, %{
               merchant_ref_num: "KYC_1520461749",
               profile: %{
                 first_name: "John",
                 last_name: "Smith",
                 email: "john.smith@myemail.com"
               },
               customer_ip: "1.1.1.1",
               vendor_check: "EID_COMPARE"
             })

    assert profile.decision == :success
  end

  test "get/3 retrieves a profile without an account_id in the path", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "GET",
      "/customeridentification/v1/identityprofiles/profile-1",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "profile-1", "decision" => "OUTSORT"}))
      end
    )

    assert {:ok, profile} = CustomerIdentity.get(config, "profile-1")
    assert profile.decision == :outsort
  end

  test "rerun/3 reruns a failed check", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(
      bypass,
      "POST",
      "/customeridentification/v1/identityprofiles/profile-1/rerunfailedchecks",
      fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "profile-1", "decision" => "SUCCESS"}))
      end
    )

    assert {:ok, profile} = CustomerIdentity.rerun(config, "profile-1")
    assert profile.decision == :success
  end

  test "parses all four documented decision values", %{bypass: bypass} do
    config = bypass_config(bypass)

    for decision <- ["SUCCESS", "ERROR", "FAIL", "OUTSORT"] do
      Bypass.expect_once(bypass, "POST", "/customeridentification/v1/identityprofiles", fn conn ->
        Plug.Conn.resp(
          conn,
          200,
          Jason.encode!(%{"id" => "p-#{decision}", "decision" => decision})
        )
      end)

      assert {:ok, profile} =
               CustomerIdentity.verify(config, %{
                 merchant_ref_num: "ref-#{decision}",
                 profile: %{}
               })

      assert profile.decision == String.downcase(decision) |> String.to_atom()
    end
  end

  test "parses providerResponses from a full real-shaped response", %{bypass: bypass} do
    config = bypass_config(bypass)

    Bypass.expect_once(bypass, "POST", "/customeridentification/v1/identityprofiles", fn conn ->
      resp = %{
        "id" => "86dcb68d-cbd0-4878-8da7-ffc0e6554513",
        "decision" => "SUCCESS",
        "merchantRefNum" => "KYC_1520461749",
        "providerResponses" => %{
          "eidCompare" => %{
            "id" => "0f1266b9-ce28-4df2-bc3f-d4b746cc1ced",
            "status" => "SUCCESS",
            "response" => %{"assessmentComplete" => %{"decision" => "Y", "score" => 25}}
          }
        }
      }

      Plug.Conn.resp(conn, 200, Jason.encode!(resp))
    end)

    assert {:ok, profile} =
             CustomerIdentity.verify(config, %{merchant_ref_num: "KYC_1520461749", profile: %{}})

    assert profile.provider_responses["eidCompare"]["response"]["assessmentComplete"]["score"] ==
             25
  end
end
