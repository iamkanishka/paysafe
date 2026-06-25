defmodule Paysafe.ClientTest do
  use ExUnit.Case, async: true

  import Paysafe.TestSupport, only: [bypass_config: 1, bypass_config: 2]

  alias Paysafe.Client

  setup do
    bypass = Bypass.open()
    {:ok, bypass: bypass}
  end

  describe "get/4" do
    test "sends Basic Auth header and returns decoded body", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/v1/resource", fn conn ->
        assert {"authorization", auth} = List.keyfind(conn.req_headers, "authorization", 0)
        assert auth == Paysafe.Config.auth_header(config)

        conn
        |> Plug.Conn.put_resp_header("content-type", "application/json")
        |> Plug.Conn.resp(200, Jason.encode!(%{"status" => "ok"}))
      end)

      assert {:ok, %{"status" => "ok"}} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/resource")
    end

    test "maps a 4xx error response", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "GET", "/v1/bad", fn conn ->
        body = Jason.encode!(%{"error" => %{"code" => "3011", "message" => "Invalid token"}})
        Plug.Conn.resp(conn, 400, body)
      end)

      assert {:error, err} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/bad")

      assert err.kind == :api_error
      assert err.code == "3011"
      assert err.retryable? == false
    end
  end

  describe "post/5" do
    test "sends JSON-encoded body with correct content-type", %{bypass: bypass} do
      config = bypass_config(bypass)

      Bypass.expect_once(bypass, "POST", "/v1/create", fn conn ->
        {:ok, raw_body, conn} = Plug.Conn.read_body(conn)
        assert Jason.decode!(raw_body) == %{"merchantRefNum" => "abc"}

        assert {"content-type", "application/json"} =
                 List.keyfind(conn.req_headers, "content-type", 0)

        Plug.Conn.resp(conn, 200, Jason.encode!(%{"id" => "created-1"}))
      end)

      assert {:ok, %{"id" => "created-1"}} =
               Client.post(config, :payments, "http://localhost:#{bypass.port}/v1/create", %{
                 "merchantRefNum" => "abc"
               })
    end
  end

  describe "retry behaviour" do
    test "retries on a 500 and succeeds on the next attempt", %{bypass: bypass} do
      config = bypass_config(bypass, max_retries: 3)
      test_pid = self()

      Bypass.expect(bypass, "GET", "/v1/flaky", fn conn ->
        send(test_pid, :request_received)

        case Process.get(:flaky_attempt, 0) do
          0 ->
            Process.put(:flaky_attempt, 1)
            body = Jason.encode!(%{"error" => %{"code" => "5000", "message" => "boom"}})
            Plug.Conn.resp(conn, 500, body)

          _ ->
            Plug.Conn.resp(conn, 200, Jason.encode!(%{"ok" => true}))
        end
      end)

      assert {:ok, %{"ok" => true}} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/flaky")

      assert_received :request_received
      assert_received :request_received
    end

    test "does not retry on a non-retryable 4xx error", %{bypass: bypass} do
      config = bypass_config(bypass, max_retries: 3)
      test_pid = self()

      Bypass.expect_once(bypass, "GET", "/v1/permanent-fail", fn conn ->
        send(test_pid, :hit)
        body = Jason.encode!(%{"error" => %{"code" => "3007", "message" => "Invalid amount"}})
        Plug.Conn.resp(conn, 400, body)
      end)

      assert {:error, err} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/permanent-fail")

      assert err.retryable? == false
      assert_received :hit
      # Bypass.expect_once/4 itself asserts the endpoint is hit exactly once;
      # any further request would raise inside Bypass during the test.
    end

    test "gives up after max_retries and returns the last error", %{bypass: bypass} do
      config = bypass_config(bypass, max_retries: 1)
      test_pid = self()

      Bypass.expect(bypass, "GET", "/v1/always-down", fn conn ->
        send(test_pid, :attempt)
        body = Jason.encode!(%{"error" => %{"code" => "5000", "message" => "down"}})
        Plug.Conn.resp(conn, 500, body)
      end)

      assert {:error, err} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/always-down")

      assert err.code == "5000"
      # initial attempt + 1 retry = 2 total attempts
      assert_received :attempt
      assert_received :attempt
      refute_received :attempt
    end
  end

  describe "rate limiting" do
    test "rejects requests beyond the configured limit", %{bypass: bypass} do
      config = bypass_config(bypass, rate_limit: {1_000, 1})

      Bypass.expect(bypass, "GET", "/v1/limited", fn conn ->
        Plug.Conn.resp(conn, 200, Jason.encode!(%{"ok" => true}))
      end)

      assert {:ok, _} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/limited")

      assert {:error, err} =
               Client.get(config, :payments, "http://localhost:#{bypass.port}/v1/limited")

      assert err.kind == :rate_limited
    end
  end
end
