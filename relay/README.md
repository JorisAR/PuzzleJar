# PuzzleJar relay (optional backup)

The game talks to free public MQTT brokers by default. They are best-effort: any of them can disappear.
This is a relay you own, so there is always one that works. It only forwards sealed blobs; it can't read them.

## Cloudflare (free, nothing to maintain)

```
cd relay
npx wrangler deploy
```

Copy the `wss://puzzlejar-relay.<you>.workers.dev/ws` address it prints into `net/relays.gd` (`OWN`), then
run `tools\release.ps1`. Every device then uses it next to the public brokers.

## Anywhere with Node

```
cd relay && npm i ws && node relay.mjs        # ws://localhost:8787/ws
```

Put it behind TLS (web builds need `wss://`).

Protocol: JSON text frames. Client: `{op:"sub",t:[topics]}`, `{op:"unsub",t:[...]}`,
`{op:"pub",t:topic,d:base64,r:0|1}` (`r:1` keeps it for later subscribers, empty `d` clears), `{op:"ping"}`.
Relay: `{t:topic,d:base64}`.
