// A relay for PuzzleJar you can run anywhere with Node 18+:  npm i ws && node relay.mjs
// It only forwards sealed blobs between people subscribed to the same topic, and remembers the last
// "retained" blob per topic for two days. It cannot read anything it carries.
import { WebSocketServer } from "ws";

const PORT = process.env.PORT || 8787;
const KEEP_MS = 48 * 3600 * 1000;
const MAX_BYTES = 90_000;
const subs = new Map(); // topic -> Set<ws>
const retained = new Map(); // topic -> {d, at}

const wss = new WebSocketServer({ port: PORT, path: "/ws", maxPayload: MAX_BYTES });
wss.on("connection", (ws) => {
  ws.topics = new Set();
  ws.on("message", (raw) => {
    let m;
    try { m = JSON.parse(raw.toString()); } catch { return; }
    if (m.op === "ping") return ws.send('{"op":"pong"}');
    if (m.op === "sub") {
      for (const t of m.t || []) {
        if (typeof t !== "string" || t.length > 200) continue;
        ws.topics.add(t);
        if (!subs.has(t)) subs.set(t, new Set());
        subs.get(t).add(ws);
        const r = retained.get(t);
        if (r && Date.now() - r.at < KEEP_MS) ws.send(JSON.stringify({ t, d: r.d }));
      }
    } else if (m.op === "unsub") {
      for (const t of m.t || []) { ws.topics.delete(t); subs.get(t)?.delete(ws); }
    } else if (m.op === "pub" && typeof m.t === "string" && typeof m.d === "string") {
      if (m.r) { if (m.d === "") retained.delete(m.t); else retained.set(m.t, { d: m.d, at: Date.now() }); }
      if (m.d === "") return;
      const out = JSON.stringify({ t: m.t, d: m.d });
      for (const peer of subs.get(m.t) || []) if (peer !== ws && peer.readyState === 1) peer.send(out);
    }
  });
  ws.on("close", () => { for (const t of ws.topics) subs.get(t)?.delete(ws); });
});
setInterval(() => { const now = Date.now(); for (const [t, r] of retained) if (now - r.at > KEEP_MS) retained.delete(t); }, 3600_000);
console.log(`PuzzleJar relay on ws://localhost:${PORT}/ws`);
