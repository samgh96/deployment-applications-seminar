defmodule LeaderboardWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :leaderboard

  # Cookie session used by the browser pipeline and the LiveView socket.
  @session_options [
    store: :cookie,
    key: "_leaderboard_key",
    signing_salt: "q8Zt3LmP",
    same_site: "Lax"
  ]

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: @session_options]],
    longpoll: [connect_info: [session: @session_options]]

  socket "/socket", LeaderboardWeb.UserSocket,
    websocket: true,
    longpoll: false

  # Our own CSS/JS from priv/static/assets.
  plug Plug.Static,
    at: "/",
    from: :leaderboard,
    gzip: false,
    only: ~w(assets favicon.ico robots.txt)

  # The prebuilt browser bundles that ship inside the phoenix and
  # phoenix_live_view packages, so no esbuild/npm step is needed.
  plug Plug.Static,
    at: "/vendor/phoenix",
    from: {:phoenix, "priv/static"},
    gzip: false,
    only: ~w(phoenix.min.js)

  plug Plug.Static,
    at: "/vendor/live_view",
    from: {:phoenix_live_view, "priv/static"},
    gzip: false,
    only: ~w(phoenix_live_view.min.js)

  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug Plug.Session, @session_options
  plug LeaderboardWeb.Router
end
