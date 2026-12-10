import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

// The React app lives in web/ and builds to priv/static, which the Phoenix
// endpoint serves in production. In development `vite` serves it on :5173
// and proxies the API and the Phoenix socket to `mix phx.server` on :4000.
export default defineConfig({
  root: "web",
  plugins: [react()],
  build: { outDir: "../priv/static", emptyOutDir: true },
  server: {
    proxy: {
      "/api": "http://localhost:4000",
      "/socket": { target: "ws://localhost:4000", ws: true },
    },
  },
});
