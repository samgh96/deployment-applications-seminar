defmodule LeaderboardWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :leaderboard

  # Phoenix Channels; the React app connects with the `phoenix` npm client.
  socket "/socket", LeaderboardWeb.UserSocket,
    websocket: true,
    longpoll: false

  # The built React app (npm run build → priv/static): hashed bundles under
  # /assets. index.html itself is served by LeaderboardWeb.PageController.
  plug Plug.Static,
    at: "/",
    from: :leaderboard,
    gzip: false,
    only: ~w(assets favicon.ico robots.txt)

  if code_reloading? do
    plug Phoenix.CodeReloader
  end

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.Head
  plug LeaderboardWeb.Router
end
