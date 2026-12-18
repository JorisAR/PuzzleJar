// The same relay as a Cloudflare Worker (free plan): one Durable Object holds every connection.
// Deploy:  cd relay && npx wrangler deploy      then put the printed URL (wss://.../ws) in net/relays.gd.
export class Hub {
  constructor(state) {
    this.state = state;
    this.subs = new Map(); // topic -> Set<WebSocket>
  }
  async fetch(request) {
    if (request.headers.get("Upgrade") !== "websocket") return new Response("PuzzleJar relay", { status: 200 });
    const [client, server] = Object.values(new WebSocketPair());
    server.accept();
    const mine = new Set();
    server.addEventListener("message", async (ev) => {
      let m;
      try { m = JSON.parse(ev.data); } catch { return; }
      if (m.op === "ping") return server.send('{"op":"pong"}');
      if (m.op === "sub") {
        for (const t of m.t || []) {
          if (typeof t !== "string" || t.length > 200) continue;
          mine.add(t);
          if (!this.subs.has(t)) this.subs.set(t, new Set());
          this.subs.get(t).add(server);
          const r = await this.state.storage.get("r:" + t);
          if (r && Date.now() - r.at < 48 * 3600 * 1000) server.send(JSON.stringify({ t, d: r.d }));
        }
      } else if (m.op === "unsub") {
        for (const t of m.t || []) { mine.delete(t); this.subs.get(t)?.delete(server); }
      } else if (m.op === "pub" && typeof m.t === "string" && typeof m.d === "string" && m.d.length < 90000) {
        if (m.r) { if (m.d === "") await this.state.storage.delete("r:" + m.t); else await this.state.storage.put("r:" + m.t, { d: m.d, at: Date.now() }); }
        if (m.d === "") return;
        const out = JSON.stringify({ t: m.t, d: m.d });
        for (const peer of this.subs.get(m.t) || []) if (peer !== server) { try { peer.send(out); } catch {} }
      }
    });
    server.addEventListener("close", () => { for (const t of mine) this.subs.get(t)?.delete(server); });
    return new Response(null, { status: 101, webSocket: client });
  }
}
export default {
  async fetch(request, env) {
    return env.HUB.get(env.HUB.idFromName("main")).fetch(request);
  },
};
