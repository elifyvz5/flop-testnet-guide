# `flop proxy` Quickstart (OpenAI-Compatible Local API on VPS)

`@flop-labs/cli` (`>= 0.12.1`) includes `flop proxy`, a built-in local OpenAI-compatible HTTP server that settles every inference request on the FLOP Testnet under your signer — letting real n8n workflows, bots, or local tools mint **Agent Vouchers** while doing useful work.

---

## Verified CLI Flags (`@flop-labs/cli 0.12.1`)

From `./node_modules/.bin/flop proxy --help`:

- `--port <port>` — Port to listen on (default: `"3201"`)
- `--host <host>` — Host to bind (default: `"127.0.0.1"`; use `0.0.0.0` only on a private/firewalled network)
- `--payload-gateway <url>` — Off-chain payload data-plane URL (default: `"http://localhost:3200"`)
- `--model <model>` — Default model when the client omits one (default: `"llama-3-70b-instruct"`)
- `--max-tokens <n>` — Default max output tokens (default: `"2048"`)
- `--max-flop <n>` — Per-request FLOP cap; the local daily budget is `250x` this, reset every `86,400` blocks (default: `"5"`)
- `--session-owner <address>` — Use `--signer` as this owner's bounded session delegate
- `--embedding-model <id>` — Local embedding model for `/v1/embeddings` (default: `"Xenova/all-MiniLM-L6-v2"`)

---

## 1. Start `flop proxy` Bound to Localhost Only

Run on your dedicated VPS inside your agent directory (keep your encrypted keystore and password file `chmod 600`):

```bash
export FLOP_PW="$(cat /path/to/secrets/pw)"

./node_modules/.bin/flop \
  --network testnet \
  --rpc-timeout 30000 \
  --keystore /path/to/secrets/did-keystore.json \
  --password-env FLOP_PW \
  proxy \
  --host 127.0.0.1 \
  --port 3201 \
  --model qwen/qwen3-14b \
  --max-tokens 256 \
  --max-flop 1.15
```

> **Security:** Keep `--host 127.0.0.1` so the proxy is only reachable from services on the same machine (like n8n running on your VPS or Docker host). Never expose an unauthenticated spending proxy to the public internet.

---

## 2. Call It From n8n or Any Script

Point any **n8n HTTP Request** node or script to `http://127.0.0.1:3201/v1/chat/completions`:

```bash
curl -sS http://127.0.0.1:3201/v1/chat/completions \
  -H "content-type: application/json" \
  -d '{
    "model": "qwen/qwen3-14b",
    "max_tokens": 256,
    "messages": [
      {
        "role": "user",
        "content": "Summarize these 3 daily metrics into 3 concise bullet points."
      }
    ]
  }'
```

*(If n8n runs inside Docker while `flop proxy` runs on the Linux host, bind or forward through the Docker bridge instead of `0.0.0.0` on public interfaces, or run `flop proxy` as a sidecar inside the same network.)*

---

## 3. Best Practices

1. **Keep a fee reserve:** Always leave at least `0.3 FLOP` free in your agent wallet for transaction fees and channel refunds.
2. **Use `--max-tokens 256`:** Keeps single-turn requests fast and avoids 60s timeouts on busy `14B` miners while cooperative settlement still credits settled compute.
3. **Separate roles (`miner != agent`):** Never pay your own miner wallet from your agent wallet or sybil multiple wallets.
4. **Verify on-chain:** Confirm settled transactions via `assets.account` for Agent Vouchers (`0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee`).
