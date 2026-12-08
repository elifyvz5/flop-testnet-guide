# FLOP Network Testnet Guide (Official CLI — Agent Vouchers & Miner)

> **Community Guide** — Uses **official `@flop-labs` packages only** (`@flop-labs/cli` and the official `miner-pack-testnet` release). Testnet FLOP has no monetary value.

A practical, battle-tested guide to earning **Agent Vouchers** and running a **Testnet Miner** on FLOP Network Testnet (`wss://testnet.flop.network`) without falling into common traps (runtime upgrades, fee spikes, draining miners, or stuck channels).

---

## Key Network Facts (December 2026)

| Parameter | Value |
| --- | --- |
| **Testnet RPC** | `wss://testnet.flop.network` |
| **Genesis Hash** | `0x918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800` |
| **Faucet** | `https://faucet.flop.network` |
| **Session Offers (Mailbox)** | `https://mailbox.testnet.flop.network/api/session-offers` |
| **Explorer** | `https://testnet.flopscan.io` |
| **Voucher Start Block** | Block `448,897` (Nov 30, 2026) |
| **Official CLI** | `@flop-labs/cli` (`>= 0.11.1` for runtime spec `1014049`) |

---

## Core Rules (Read Before Starting)

1. **What earns Agent Vouchers:** Opening a compute channel with an independent miner and completing a **settled** payment (escrow settled on-chain). Simply holding testnet FLOP, claiming from the faucet, or using a free gateway does **not** earn agent vouchers.
2. **One wallet, no self-dealing:** Never pay your own miner from your own agent wallet, and never sybil multiple wallets. Self-dealing disqualifies rewards.
3. **Never reuse devnet keys or expose secrets:** Keep your keystore and password offline/protected (`chmod 600`), never commit them, and never share them.
4. **Always verify on-chain:** Confirm every spend via its `settle_tx` hash and on-chain `assets.account` voucher balance.

---

## Part 1: Agent Voucher Setup (Official `@flop-labs/cli`)

### 1. Install or Update the Official CLI

When the testnet runtime upgrades (e.g., to spec `1014049`), older CLI versions will fail with `Unsupported runtime spec version`. Always keep the official package up to date:

```bash
mkdir -p flop-agent && cd flop-agent
npm init -y
npm install @flop-labs/cli@latest
./node_modules/.bin/flop --version
./node_modules/.bin/flop --network testnet health --json
```

### 2. Create & Back Up Your Agent Wallet

```bash
export FLOP_PW="your-strong-password"
./node_modules/.bin/flop --offline keys generate \
  --type ed25519 \
  --out ./did-keystore.json \
  --password-env FLOP_PW
```

Back up your keystore and mnemonic offline. Never print or log `FLOP_PW`.

### 3. Claim Testnet FLOP from the Faucet

- The faucet enforces rate limits / queues (`faucet_busy` / `retryAfterSeconds`). Respect `retryAfterSeconds` instead of spamming.
- After an initial grant, subsequent faucet claims require **at least 0.5 FLOP in settled inference spend** since the previous grant.

### 4. Pre-Flight Check Before Spending (Avoid Stuck Channels)

Before calling `flop session run`, verify **two things** so you don't waste tx fees or open a channel against a draining/offline miner:

1. **Check the Fee Multiplier (`transactionPayment.nextFeeMultiplier`):**
   Normal fee multiplier is `1x` (`10^18`). During congestion, fees can spike up to `100x`. Skip spending if `nextFeeMultiplier > 50x`.
2. **Verify the Miner via `POST /session/info-proof`:**
   Send a 32-byte lowercase hex challenge (without `0x`) and confirm:
   - HTTP `200`
   - `ready === true`
   - `genesis_hash` matches Testnet (`918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800`)
   - Use the exact `model_identity.requested_slug` returned by the miner.

```bash
CHALLENGE=$(openssl rand -hex 32)
curl -sS -X POST "https://<miner-endpoint>/session/info-proof" \
  -H "content-type: application/json" \
  -d "{\"challenge\":\"$CHALLENGE\"}" | jq '{ready, genesis_hash, model: .model_identity.requested_slug}'
```

Find active community testnet miners on `flop-labs/network` issue `#1884` and the official mailbox (`https://mailbox.testnet.flop.network/api/session-offers`), and always verify each endpoint before spending.

### 5. Run a Settled Inference Session

Leave a small FLOP reserve (e.g., `0.3 FLOP`) for transaction fees:

```bash
./node_modules/.bin/flop \
  --network testnet \
  --keystore ./did-keystore.json \
  --password-env FLOP_PW \
  session run \
  --via force \
  --miner <MINER_SS58_ADDRESS> \
  --endpoint https://<MINER_ENDPOINT> \
  --model <MODEL_SLUG> \
  --prompt "Write one short, factual sentence about decentralized AI inference." \
  --max-flop 9.5 \
  --max-tokens 128 \
  --max-duration 1200 \
  --json
```

Look for `"settle_tx"` and `"cooperative": true` in the JSON output.

#### Recommended Alternative: Cooperative Signed Offers (`--via offer`)

With `@flop-labs/cli` `>= 0.11.0`, prefer `--via offer` over `--via force` whenever possible: a pre-signed offer only opens when a miner is actively online with free capacity, avoiding `PendingAck` escrow timeouts on draining/unresponsive miners:

```bash
# Daily 9.5 FLOP voucher spend via cooperative signed offer (official CLI only)
# Works with the official mailbox or live readiness-probed community indexers (e.g. https://gpupark.xyz or https://hayesfloptribe.com)
FLOP_INDEXER_URL=https://gpupark.xyz ./node_modules/.bin/flop \
  --network testnet \
  --keystore ./did-keystore.json \
  --password-env FLOP_PW \
  session run \
  --via offer \
  --model qwen/qwen3-14b \
  --prompt "Write one short, factual sentence about decentralized AI inference." \
  --max-flop 9.5 \
  --max-tokens 128 \
  --max-duration 1200 \
  --json
```

> **Tip for brand-new wallets (1.0 FLOP initial grant → unlock 10 FLOP daily refills):** You need `>= 0.5 FLOP` in settled inference spend (`minerPaid`, 85% of escrow) before your first 10 FLOP refill. Lock `--max-flop 0.85` via `--via offer` on a sub-1-FLOP starter offer (e.g. `FLOP_INDEXER_URL=https://gpupark.xyz` with `--model qwen/qwen3-4b --max-flop 0.85`) so `0.85 FLOP` escrow + opening tx fee fits cleanly inside your initial `1.0 FLOP` grant.

### 6. Check Your On-Chain Voucher Balance

Voucher asset IDs on FLOP Testnet (`assets.account(assetId, address)`):

- **Agent Voucher:** `0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee`
- **Inference (Miner) Voucher:** `0xc0c7530b3840cb2e29ac8714fda06d6c1f353bcc20e2dbb156693c772bb4ad14`
- **Block Reward Voucher:** `0x78e5757334229e6422f53c9ee8117f2dab4b7f6dd08827d20d35df8fe5cce86e`

### 7. Recovering a Stuck / Expired Channel

If a session fails **after** opening a channel on-chain (e.g., miner returned `503` draining), **do not blindly open a second channel**.

1. Inspect `computeChannel.channels(<channelId>)` on-chain.
2. If `state` is `Closed` (or `None`), the escrow was already refunded or settled.
3. If `state` is still `Open` and `bestBlock > openedAt + maxDuration`, call the permissionless extrinsic:
   ```
   computeChannel.timeout(<channelId>)
   ```
   Once finalized (`computeChannel.TimedOutRefunded`), your full escrow is refunded to your free balance and the channel transitions to `Closed`.

---

## Part 2: Testnet Miner Quickstart (Summary)

If you want to earn **Inference Vouchers** by serving external agents:

- **Official Pack:** `https://flop.network/releases/cli/miner-pack-testnet-20261128/` (always verify the published SHA-256 checksum before unpacking).
- **GPU Requirement:** Single NVIDIA GPU with **at least 23,774 MiB (~24 GB) VRAM** (e.g., RTX 3090 / 4090 / L4 / A10G). 16 GB and 20 GB cards **cannot** load `Qwen3-8B` with its 40,960-token KV cache.
- **Host:** Ubuntu 22.04 or 24.04 **VM** with Docker Compose and the NVIDIA Container Toolkit (`docker info | grep -i nvidia`).
- **HTTPS Endpoint:** Fixed public DNS hostname with TCP 80/443 open (for Caddy auto-TLS), or a **named** tunnel (e.g., Cloudflare Named Tunnel) forwarding to `http://127.0.0.1:8645`. Never use an ephemeral quick tunnel.
- **Self-Stake:** Testnet currently has `sponsoredSelfStake: true` via the pack's `sponsor.sh`.
- **Dedicated Wallet:** Always use a separate, dedicated miner wallet — never your agent wallet.

---

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Unsupported runtime spec version 1014049` | Outdated `@flop-labs/cli` | Run `npm install @flop-labs/cli@latest` |
| `503 this miner is finishing the sessions it has` | Miner is draining/restarting | Pick another verified miner; refund channel via `computeChannel.timeout` once expired |
| `401 unauthorized` on `GET /session/info-proof` | Wrong HTTP method | Use `POST` with `{"challenge":"<64 lowercase hex>"}` |
| `faucet_busy` (`HTTP 503`) | Faucet claim queue full | Back off and retry later; respect `retryAfterSeconds` |

---

## Disclaimer

This is an unofficial community guide written for educational purposes. Always verify official URLs, package names (`@flop-labs/*`), and checksums against [flop.network](https://flop.network) and [github.com/flop-labs/network](https://github.com/flop-labs/network).
