import Config

if config_env() != :test and System.get_env("BOLOGNESA_METRICS_ENABLED") == "true" do
  metrics_token = System.get_env("BOLOGNESA_METRICS_TOKEN", "")

  if byte_size(metrics_token) < 32 do
    raise "BOLOGNESA_METRICS_TOKEN must contain at least 32 bytes when metrics are enabled"
  end

  config :bolognesa, Bolognesa.Infrastructure.Observability.PromEx, disabled: false
  config :bolognesa, :metrics_token, metrics_token
end

config :bolognesa, :tmdb_read_token, System.get_env("TMDB_READ_TOKEN")

if config_env() != :test do
  schedule = System.get_env("BOLOGNESA_LIBRARY_SCAN_SCHEDULE", "0 3 * * *")

  case Bolognesa.Libraries.Infrastructure.Jobs.ScanSchedule.parse(schedule) do
    # The top-level `:cron` key adds Oban's cron plugin without replacing `:plugins`.
    {:ok, cron} ->
      config :bolognesa, Oban, cron: cron

    {:error, reason} ->
      raise "BOLOGNESA_LIBRARY_SCAN_SCHEDULE must be a cron expression or empty: #{reason}"
  end
end

default_library_roots =
  if config_env() == :prod,
    do: "/media/movies",
    else: Path.join(System.tmp_dir!(), "bolognesa-library-dev")

library_roots =
  System.get_env("BOLOGNESA_LIBRARY_ROOTS", default_library_roots)
  |> String.split(":", trim: true)

if config_env() != :test do
  config :bolognesa, :library_roots, library_roots
end

if config_env() != :test do
  config :bolognesa,
         :transcode_root,
         System.get_env(
           "BOLOGNESA_TRANSCODE_ROOT",
           if(config_env() == :prod,
             do: "/transcode",
             else: Path.join(System.tmp_dir!(), "bolognesa-transcode")
           )
         )
end

if config_env() != :test do
  transcode_threads =
    case Integer.parse(System.get_env("BOLOGNESA_TRANSCODE_THREADS", "2")) do
      {threads, ""} when threads in 0..16 ->
        threads

      _ ->
        raise "BOLOGNESA_TRANSCODE_THREADS must be an integer from 0 (automatic) to 16"
    end

  config :bolognesa, :transcode_threads, transcode_threads

  transcode_max_sessions =
    case Integer.parse(System.get_env("BOLOGNESA_TRANSCODE_MAX_SESSIONS", "1")) do
      {sessions, ""} when sessions in 1..8 ->
        sessions

      _ ->
        raise "BOLOGNESA_TRANSCODE_MAX_SESSIONS must be an integer from 1 to 8"
    end

  config :bolognesa, :transcode_max_sessions, transcode_max_sessions
end

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/bolognesa start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :bolognesa, BolognesaWeb.Endpoint, server: true
end

config :bolognesa, BolognesaWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :bolognesa, BolognesaWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/bolognesa_web/router\.ex$"E,
        ~r"lib/bolognesa_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :bolognesa, Bolognesa.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"
  lan_http? = System.get_env("BOLOGNESA_LAN_HTTP") == "true"
  check_origin = BolognesaWeb.EndpointOriginPolicy.from_env(System.get_env("PHX_CHECK_ORIGIN"))
  public_scheme = if lan_http?, do: "http", else: "https"

  public_port =
    String.to_integer(System.get_env("PUBLIC_PORT") || if(lan_http?, do: "4000", else: "443"))

  http_options =
    if lan_http? do
      bind_ip =
        case :inet.parse_ipv4_address(String.to_charlist(System.get_env("BIND_IP", "0.0.0.0"))) do
          {:ok, address} -> address
          {:error, reason} -> raise "invalid BIND_IP: #{inspect(reason)}"
        end

      [port: String.to_integer(System.get_env("PORT", "4000")), ip: bind_ip]
    else
      [
        port: String.to_integer(System.get_env("PORT", "4000")),
        ip: {0, 0, 0, 0, 0, 0, 0, 0}
      ]
    end

  config :bolognesa, BolognesaWeb.Endpoint,
    url: [host: host, port: public_port, scheme: public_scheme],
    http: http_options,
    secret_key_base: secret_key_base,
    check_origin: check_origin
end
