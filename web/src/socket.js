// Small client for the server's WebSocket protocol (see server/realtime.js).
// Reconnects with backoff and re-joins every topic after a reconnect.

export class Socket {
  constructor(url) {
    this.url = url;
    this.ref = 0;
    this.ws = null;
    this.pending = new Map(); // ref -> {resolve, reject}
    this.topics = new Map(); // topic -> {payload, onJoin, onJoinError, onEvent}
    this.statusListeners = new Set();
    this.connected = false;
    this.attempts = 0;
    this.closed = false;
  }

  connect() {
    this.closed = false;
    const ws = (this.ws = new WebSocket(this.url));

    // Handlers ignore sockets that were replaced (e.g. by a quick
    // disconnect/connect, as React's StrictMode does in development).
    ws.onopen = () => {
      if (this.ws !== ws) return;
      this.attempts = 0;
      this.setConnected(true);
      for (const topic of this.topics.keys()) this.sendJoin(topic);
    };

    ws.onmessage = ({ data }) => {
      if (this.ws !== ws) return;
      const msg = JSON.parse(data);
      if (msg.event === "reply") {
        const waiter = this.pending.get(msg.ref);
        this.pending.delete(msg.ref);
        if (!waiter) return;
        if (msg.status === "ok") waiter.resolve(msg.response);
        else waiter.reject(new Error(msg.response?.reason ?? "request failed"));
      } else {
        this.topics.get(msg.topic)?.onEvent(msg.event, msg.payload);
      }
    };

    ws.onclose = () => {
      if (this.ws !== ws) return;
      this.setConnected(false);
      this.rejectPending();
      if (this.closed) return;
      const delay = Math.min(500 * 2 ** this.attempts++, 10_000);
      this.retryTimer = setTimeout(() => this.connect(), delay);
    };
  }

  disconnect() {
    this.closed = true;
    clearTimeout(this.retryTimer);
    this.ws?.close();
    this.ws = null;
    this.setConnected(false);
    this.rejectPending();
  }

  rejectPending() {
    for (const { reject } of this.pending.values()) reject(new Error("disconnected"));
    this.pending.clear();
  }

  onStatus(fn) {
    this.statusListeners.add(fn);
    fn(this.connected);
    return () => this.statusListeners.delete(fn);
  }

  setConnected(value) {
    this.connected = value;
    for (const fn of this.statusListeners) fn(value);
  }

  push(topic, event, payload = {}) {
    if (!this.connected) return Promise.reject(new Error("not connected"));
    const ref = ++this.ref;
    this.ws.send(JSON.stringify({ ref, topic, event, payload }));
    return new Promise((resolve, reject) => this.pending.set(ref, { resolve, reject }));
  }

  // Joins `topic` now (if connected) and after every reconnect. Returns a
  // function that leaves it.
  join(topic, payload, { onJoin, onJoinError, onEvent }) {
    this.topics.set(topic, { payload, onJoin, onJoinError, onEvent });
    if (this.connected) this.sendJoin(topic);
    return () => {
      this.topics.delete(topic);
      if (this.connected) this.push(topic, "leave").catch(() => {});
    };
  }

  sendJoin(topic) {
    const entry = this.topics.get(topic);
    this.push(topic, "join", entry.payload).then(
      (response) => this.topics.get(topic) === entry && entry.onJoin(response),
      (err) => this.topics.get(topic) === entry && entry.onJoinError(err),
    );
  }
}

export function socketUrl(path = "/socket") {
  const scheme = window.location.protocol === "https:" ? "wss" : "ws";
  return `${scheme}://${window.location.host}${path}`;
}
