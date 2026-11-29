// Phoenix and LiveView are loaded as browser globals (window.Phoenix and
// window.LiveView) by the two vendor <script> tags in the root layout.
const csrfToken = document
  .querySelector("meta[name='csrf-token']")
  .getAttribute("content");

const liveSocket = new LiveView.LiveSocket("/live", Phoenix.Socket, {
  params: { _csrf_token: csrfToken },
});

liveSocket.connect();

// Handy in the browser console: liveSocket.enableDebug()
window.liveSocket = liveSocket;
