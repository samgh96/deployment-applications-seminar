// Live view of one leaderboard. It joins the board's WebSocket topic, so
// changes made through the JSON API, the socket, or this page show up for
// every open browser immediately.

import { useCallback, useEffect, useRef, useState } from "react";
import { Socket, socketUrl } from "./socket.js";

const LIMIT = 25;

function boardFromPath(pathname) {
  const match = pathname.match(/^\/leaderboards\/([^/]+)\/?$/);
  return match ? decodeURIComponent(match[1]) : "global";
}

const playerUrl = (board, player) =>
  `/api/leaderboards/${encodeURIComponent(board)}/players/${encodeURIComponent(player)}`;

export default function App() {
  const [board, setBoard] = useState(() => boardFromPath(window.location.pathname));
  const [socket] = useState(() => new Socket(socketUrl()));
  const [connected, setConnected] = useState(false);

  const [leaderboard, setLeaderboard] = useState(null);
  const [error, setError] = useState(null);
  // The most recently changed player and a counter that changes its row's
  // key on every update, so React remounts it and the flash replays.
  const [flash, setFlash] = useState({ player: null, version: 0 });

  const [form, setForm] = useState({ player: "", points: "10" });
  const [formError, setFormError] = useState(null);
  const [submitting, setSubmitting] = useState(false);

  const topic = `leaderboard:${board}`;
  // Only the newest get_top reply may update the list.
  const reloadSeq = useRef(0);

  useEffect(() => {
    socket.connect();
    const unsubscribe = socket.onStatus(setConnected);
    return () => {
      unsubscribe();
      socket.disconnect();
    };
  }, [socket]);

  // Back/forward buttons.
  useEffect(() => {
    const onPop = () => setBoard(boardFromPath(window.location.pathname));
    window.addEventListener("popstate", onPop);
    return () => window.removeEventListener("popstate", onPop);
  }, []);

  useEffect(() => {
    document.title = `${board} · Leaderboard`;
  }, [board]);

  useEffect(() => {
    setLeaderboard(null);
    setError(null);
    setFlash({ player: null, version: 0 });

    const reload = (changedPlayer) => {
      const seq = ++reloadSeq.current;
      socket.push(topic, "get_top", { limit: LIMIT }).then(
        (lb) => {
          if (seq !== reloadSeq.current) return;
          setLeaderboard(lb);
          setError(null);
          setFlash((f) => ({ player: changedPlayer ?? null, version: f.version + 1 }));
        },
        (err) => seq === reloadSeq.current && setError(err.message),
      );
    };

    return socket.join(topic, { limit: LIMIT }, {
      onJoin: (lb) => {
        reloadSeq.current++;
        setLeaderboard(lb);
        setError(null);
      },
      onJoinError: (err) => {
        if (err.message === "disconnected") return;
        setLeaderboard(null);
        setError(err.message);
      },
      onEvent: (_type, payload) => reload(payload.player),
    });
  }, [socket, topic]);

  const switchBoard = useCallback((e) => {
    e.preventDefault();
    const next = new FormData(e.currentTarget).get("board").trim();
    if (!next) return;
    window.history.pushState(null, "", `/leaderboards/${encodeURIComponent(next)}`);
    setBoard(next);
  }, []);

  async function addScore(e) {
    e.preventDefault();
    setSubmitting(true);
    try {
      // No need to reload here: the broadcast comes back as an event.
      await socket.push(topic, "add_score", {
        player: form.player.trim(),
        points: form.points.trim(),
      });
      setFormError(null);
    } catch (err) {
      setFormError(err.message);
    } finally {
      setSubmitting(false);
    }
  }

  async function removePlayer(player) {
    if (!window.confirm(`Remove ${player}?`)) return;
    await fetch(playerUrl(board, player), { method: "DELETE" }).catch(() => {});
  }

  const entries = leaderboard?.entries ?? [];

  return (
    <main className={connected ? "wrap" : "wrap offline"}>
      <header className="top">
        <div>
          <p className="eyebrow">
            <span className="live-dot"></span> Live leaderboard
          </p>
          <h1>{board}</h1>
        </div>
        <form onSubmit={switchBoard} className="switch" key={board}>
          <input name="board" defaultValue={board} aria-label="Board name" autoComplete="off" />
          <button type="submit">Open</button>
        </form>
      </header>

      {error && <p className="error">{error}</p>}

      {leaderboard && (
        <section className="card">
          <p className="meta">
            {leaderboard.total_players} {leaderboard.total_players === 1 ? "player" : "players"}
            {leaderboard.total_players > entries.length && <span> · showing top {entries.length}</span>}
          </p>

          {entries.length === 0 ? (
            <p className="empty">
              No scores yet. Add one below, or POST to /api/leaderboards/{board}/scores.
            </p>
          ) : (
            <ol className="rows">
              {entries.map((entry) => {
                const flashed = entry.player === flash.player;
                const classes = [
                  "row",
                  entry.rank <= 3 && `podium-${entry.rank}`,
                  flashed && "flash",
                ].filter(Boolean);
                return (
                  <li
                    key={flashed ? `${entry.player}-${flash.version}` : entry.player}
                    className={classes.join(" ")}
                  >
                    <span className="rank">{entry.rank}</span>
                    <span className="player">{entry.player}</span>
                    <span className="score">{entry.score}</span>
                    <button
                      type="button"
                      className="remove"
                      onClick={() => removePlayer(entry.player)}
                      aria-label={`Remove ${entry.player}`}
                    >
                      ×
                    </button>
                  </li>
                );
              })}
            </ol>
          )}
        </section>
      )}

      {leaderboard && (
        <section className="card">
          <h2>Add points</h2>
          <form onSubmit={addScore} className="add">
            <input
              name="player"
              value={form.player}
              onChange={(e) => setForm({ ...form, player: e.target.value })}
              placeholder="Player"
              aria-label="Player"
              autoComplete="off"
              required
            />
            <input
              name="points"
              type="number"
              value={form.points}
              onChange={(e) => setForm({ ...form, points: e.target.value })}
              aria-label="Points"
              required
            />
            <button type="submit" disabled={submitting}>
              Add
            </button>
          </form>
          {formError && <p className="error">{formError}</p>}
          <p className="hint">
            Open this page in two tabs, or run scripts/api_test.sh with KEEP=1, to watch updates arrive.
          </p>
        </section>
      )}
    </main>
  );
}
