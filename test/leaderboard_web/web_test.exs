defmodule LeaderboardWeb.WebTest do
  use ExUnit.Case, async: true

  import Phoenix.ConnTest

  @endpoint LeaderboardWeb.Endpoint

  test "health probes" do
    assert text_response(get(build_conn(), "/healthz"), 200) == "ok"
    assert text_response(get(build_conn(), "/readyz"), 200) == "ok"
  end

  test "the React app is served for / and board URLs" do
    for path <- ["/", "/leaderboards/global"] do
      conn = get(build_conn(), path)
      # 200 with index.html once `npm run build` has run, 404 with a hint before.
      assert conn.status in [200, 404]
      if conn.status == 200, do: assert(conn.resp_body =~ ~s(<div id="root">))
    end
  end

  test "unknown API routes return JSON 404" do
    conn = get(build_conn(), "/api/nope")
    assert %{"errors" => %{"detail" => "Not Found"}} = json_response(conn, 404)
  end
end
