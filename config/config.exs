import Config

# These are placeholder defaults intended for local development convenience
# only. As a library, Paysafe does not require any application-level config —
# consumers typically build a %Paysafe.Config{} explicitly via
# Paysafe.Config.new!/1 and pass it to every call. Config.from_env!/1 is
# provided for consumers who prefer environment-driven configuration in their
# own apps; never commit real credentials here.
config :paysafe,
  username: System.get_env("PAYSAFE_USERNAME"),
  password: System.get_env("PAYSAFE_PASSWORD"),
  environment: :test,
  account_id: System.get_env("PAYSAFE_ACCOUNT_ID")
