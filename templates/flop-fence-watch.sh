#!/usr/bin/env bash
# Zero-Restart FLOP Testnet Miner Signer-Fence Watcher
# Reconciles pending signer fences via the worker's official loopback API
# without restarting the worker container or deleting audit-evidence files.
#
# Quick install on your miner VM:
#   sudo cp templates/flop-fence-watch.sh /usr/local/bin/flop-fence-watch
#   sudo chmod 755 /usr/local/bin/flop-fence-watch
#
# /etc/systemd/system/flop-fence-watch.service:
#   [Unit]
#   Description=FLOP Miner Signer-Fence Watcher (Zero-Restart Reconcile)
#   After=docker.service
#   [Service]
#   Type=oneshot
#   ExecStart=/usr/local/bin/flop-fence-watch
#
# /etc/systemd/system/flop-fence-watch.timer:
#   [Unit]
#   Description=Run FLOP Miner Signer-Fence Watcher every 2 minutes
#   [Timer]
#   OnBootSec=1min
#   OnUnitActiveSec=2min
#   Unit=flop-fence-watch.service
#   [Install]
#   WantedBy=timers.target
#
# Enable:
#   sudo systemctl daemon-reload && sudo systemctl enable --now flop-fence-watch.timer

set -euo pipefail

exec 9>/run/flop-fence-watch.lock
if ! flock -n 9; then
  printf '{"ok":true,"skipped":"locked"}\n'
  exit 0
fi

WORKER_CONTAINER="${WORKER_CONTAINER:-flop-miner-01-worker-1}"
WORKER_PORT="${WORKER_PORT:-8645}"
LOG_FILE="${LOG_FILE:-/var/log/flop-fence-reconcile.log}"

if ! docker inspect -f '{{.State.Running}}' "$WORKER_CONTAINER" 2>/dev/null | grep -qx 'true'; then
  printf '{"ok":false,"reason":"worker_not_running"}\n'
  exit 0
fi

OUT="$(docker exec -e WORKER_PORT="$WORKER_PORT" "$WORKER_CONTAINER" node -e '
const http = require("http");
const tok = process.env.SESSION_AUTH_TOKEN || "";
const port = Number(process.env.WORKER_PORT || 8645);

function req(method, bodyObj, timeoutMs) {
  return new Promise((resolve, reject) => {
    const payload = bodyObj ? JSON.stringify(bodyObj) : null;
    const headers = { Authorization: "Bearer " + tok };
    if (payload) {
      headers["Content-Type"] = "application/json";
      headers["Content-Length"] = Buffer.byteLength(payload);
    }
    const r = http.request({
      host: "127.0.0.1",
      port,
      path: "/internal/signer-fence",
      method,
      headers,
      timeout: timeoutMs
    }, res => {
      let b = "";
      res.on("data", c => b += c);
      res.on("end", () => {
        let parsed = b;
        try { parsed = JSON.parse(b); } catch {}
        resolve({ status: res.statusCode, data: parsed });
      });
    });
    r.on("timeout", () => r.destroy(new Error("timeout")));
    r.on("error", reject);
    if (payload) r.write(payload);
    r.end();
  });
}

(async () => {
  const g0 = await req("GET", null, 15000);
  if (g0.status !== 200 || !g0.data || typeof g0.data !== "object") {
    console.log(JSON.stringify({ ok: false, reason: "get_failed", status: g0.status, error: g0.data && g0.data.error ? g0.data.error : String(g0.data) }));
    return;
  }
  if (!g0.data.fenced || !g0.data.fenceSha256) {
    console.log(JSON.stringify({ ok: true, fenced: false, reconciled: 0, pending: Array.isArray(g0.data.pending) ? g0.data.pending.length : 0 }));
    return;
  }

  const results = [];
  let reconciled = 0;
  let cur = g0.data;
  for (let i = 0; i < 5; i++) {
    if (!cur.fenced || !cur.fenceSha256) break;
    const sha = cur.fenceSha256;
    const p = await req("POST", { expectedFenceSha256: sha, mode: "reconcile" }, 90000);
    const resObj = p.data && p.data.resolution ? p.data.resolution : null;
    const rec = {
      sha256: sha,
      status: p.status,
      ok: p.status === 200 && Boolean(p.data && p.data.ok),
      outcome: resObj && resObj.outcome ? resObj.outcome : null,
      error: p.status !== 200 ? String((p.data && p.data.error) || p.data || "http_" + p.status) : null
    };
    results.push(rec);
    if (rec.ok) reconciled++;
    if (p.status !== 200) break;
    const gNext = await req("GET", null, 15000);
    if (gNext.status !== 200 || !gNext.data || typeof gNext.data !== "object") {
      results.push({ sha256: null, status: gNext.status, ok: false, outcome: null, error: "post_reconcile_get_failed" });
      break;
    }
    cur = gNext.data;
  }

  const gFinal = await req("GET", null, 15000).catch(() => null);
  const finalData = gFinal && gFinal.status === 200 && gFinal.data ? gFinal.data : cur;
  console.log(JSON.stringify({
    ok: !finalData.fenced && results.every(x => x.ok),
    fenced: Boolean(finalData.fenced),
    reconciled,
    pending: Array.isArray(finalData.pending) ? finalData.pending.length : 0,
    results
  }));
})().catch(e => {
  console.log(JSON.stringify({ ok: false, reason: "exception", error: String(e && e.message || e) }));
});
' 2>&1 || true)"

OUT_SINGLE="$(printf '%s' "$OUT" | tail -n1 | tr -d '\r\n')"
if [[ -z "$OUT_SINGLE" ]]; then
  OUT_SINGLE='{"ok":false,"reason":"empty_output"}'
fi

if printf '%s' "$OUT_SINGLE" | grep -qE '"reconciled":[1-9]|"ok":false'; then
  TS="$(date +%s)"
  UTC_ISO="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  touch "$LOG_FILE"
  chmod 600 "$LOG_FILE"
  printf '{"ts":%s,"utc":"%s","result":%s}\n' "$TS" "$UTC_ISO" "$OUT_SINGLE" >> "$LOG_FILE"
fi

printf '%s\n' "$OUT_SINGLE"
