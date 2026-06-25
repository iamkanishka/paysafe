defmodule Paysafe.ConfigTest do
  use ExUnit.Case, async: true

  alias Paysafe.Config

  describe "new!/1" do
    test "builds a config struct with required fields" do
      config = Config.new!(username: "user1", password: "pass1")
      assert config.username == "user1"
      assert config.password == "pass1"
      assert config.environment == :test
    end

    test "applies defaults" do
      config = Config.new!(username: "u", password: "p")
      assert config.timeout == 30_000
      assert config.recv_timeout == 30_000
      assert config.max_retries == 3
      assert config.retry_delay == 500
      assert config.rate_limit == {1_000, 100}
      assert config.telemetry_prefix == [:paysafe]
      assert config.account_id == nil
    end

    test "accepts a map" do
      config = Config.new!(%{username: "u", password: "p"})
      assert config.username == "u"
    end

    test "raises on missing required fields" do
      assert_raise NimbleOptions.ValidationError, fn ->
        Config.new!(password: "p")
      end
    end

    test "raises on invalid environment" do
      assert_raise NimbleOptions.ValidationError, fn ->
        Config.new!(username: "u", password: "p", environment: :staging)
      end
    end

    test "accepts production environment" do
      config = Config.new!(username: "u", password: "p", environment: :production)
      assert config.environment == :production
    end
  end

  describe "URL builders" do
    setup do
      {:ok, config: Config.new!(username: "u", password: "p", environment: :test)}
    end

    test "base_url/1 for test", %{config: config} do
      assert Config.base_url(config) == "https://api.test.paysafe.com"
    end

    test "base_url/1 for production" do
      config = Config.new!(username: "u", password: "p", environment: :production)
      assert Config.base_url(config) == "https://api.paysafe.com"
    end

    test "payments_url/1", %{config: config} do
      assert Config.payments_url(config) == "https://api.test.paysafe.com/paymenthub/v1"
    end

    test "scheduler_url/1", %{config: config} do
      assert Config.scheduler_url(config) == "https://api.test.paysafe.com/subscriptionsplans/v1"
    end

    test "applications_url/1", %{config: config} do
      assert Config.applications_url(config) ==
               "https://api.test.paysafe.com/merchant/v1"
    end

    test "customer_vault_url/1", %{config: config} do
      assert Config.customer_vault_url(config) ==
               "https://api.test.paysafe.com/customervault/v1"
    end

    test "fx_rates_url/1", %{config: config} do
      assert Config.fx_rates_url(config) == "https://api.test.paysafe.com/fxrates/v1"
    end

    test "bank_account_validator_url/1", %{config: config} do
      assert Config.bank_account_validator_url(config) ==
               "https://api.test.paysafe.com/bankaccountvalidator/v1"
    end

    test "customer_identification_url/1", %{config: config} do
      assert Config.customer_identification_url(config) ==
               "https://api.test.paysafe.com/customeridentification/v1"
    end
  end

  describe "auth_header/1" do
    test "computes correct Base64 Basic Auth header" do
      config = Config.new!(username: "alice", password: "secret")
      expected = "Basic " <> Base.encode64("alice:secret")
      assert Config.auth_header(config) == expected
    end
  end

  describe "from_env!/1" do
    test "merges application env with overrides" do
      Application.put_env(:paysafe, :username, "env-user")
      Application.put_env(:paysafe, :password, "env-pass")

      config = Config.from_env!(account_id: "override-acct")

      assert config.username == "env-user"
      assert config.account_id == "override-acct"
    after
      Application.delete_env(:paysafe, :username)
      Application.delete_env(:paysafe, :password)
    end
  end
end
