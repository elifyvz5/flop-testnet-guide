# FLOP Network Testnet Guide (Official CLI — Agent Vouchers & Miner)

> **Community Guide** — Uses **official `@flop-labs` packages only** (`@flop-labs/cli` and the official `miner-pack-testnet` release). Testnet FLOP has no monetary value.

A practical, battle-tested guide to earning **Agent Vouchers** and running a **Testnet Miner** on FLOP Network Testnet (`wss://testnet.flop.network`) without falling into common traps (runtime upgrades, fee spikes, draining miners, or stuck channels).

---

## Key Network Facts (Updated Dec 19, 2026)

| Parameter | Value |
| --- | --- |
| **Testnet RPC** | `wss://testnet.flop.network` (`v0.1.790`, rate-limited `-32999`) & `wss://flop-testnet-rpc.publicnode.com` (community failover, same genesis) |
| **Genesis Hash** | `0x918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800` |
| **Active Runtime** | `1.14.57` (Spec `1014057` — >95% lower fees, lighter inference records, rotating validators, permanent fee-capped voucher system) |
| **Faucet** | `https://faucet.flop.network` (`refillSpendMultiplier: 2`, paced anti-bot async queue) |
| **Session Offers (Mailbox)** | `https://mailbox.testnet.flop.network/api/session-offers` |
| **Community Directories** | `https://flopmesh.com` (`/check`, `/api/miners?community=1`) & `https://hayesfloptribe.com` (`/api/miners?all=1`) |
| **Explorer** | `https://testnet.flopscan.io` |
| **Online Miner Analytics** | `https://testnet.flopscan.io` (account voucher & live miner status) |
| **Voucher Start Block** | Block `448,897` (Nov 30, 2026) |
| **Official CLI** | `@flop-labs/cli` (`>= 0.12.2` / `0.12.4` — admits runtime `1014057`, `flop validator host-check` & `join`, `--rpc-timeout`) |
| **Official SDK** | `@flop-labs/sdk` (`>= 0.17.2` — admits runtime `1014057`, custom `maxFeeMultiplierRaw` above CLI's `50x` cap) |
| **Miner Worker** | **`v0.1.745`** (GPU testing for first calibration, standing-offer mailbox fixes, much higher `6h` settle rates than `v0.1.712`) |
| **Validator Node** | **`v0.1.790`** (`1.1.0-f3dd51e8469` — block-producer protocol, capped RocksDB WAL, pruned `1000/1000`) |

---

## Core Rules (Read Before Starting)

1. **Voucher Formula & Dec 17 Update (`1.14.57`):**
   Under the live Dec 17 (`1.14.57`) voucher system, **agents earn vouchers for the inference they actually pay for** and **miners earn vouchers for the inference fees they're paid**, each capped at what actually changed hands (earlier vouchers will be aligned to the published formula before Testnet voucher trading opens). Only Test FLOP claimed by your agent from the faucet and spent on **settled** inference counts — failed/unsettled sessions burn fees for zero vouchers. Prioritize **high-reliability settled sessions** (`compute that settles > compute that impresses`): match each miner's live `minEscrow + 0.05` (`0.55–1.80 FLOP`), use `--via offer --indexer https://mailbox.testnet.flop.network`, and target proven `v0.1.745+` `qwen/qwen3-14b` / `qwen/qwen3-8b` miners instead of chasing unreliable `32B` endpoints.
2. **One wallet, `miner != agent`:** For the rest of Testnet, the miner and agent in any session must be different (`miner != agent`). Never pay your own miner from your own agent wallet, and never sybil multiple wallets.
3. **Never reuse devnet keys or expose secrets:** Keep your keystore and password offline/protected (`chmod 600`), never commit them, and never share them.
4. **Always verify on-chain:** Confirm every spend via its `settle_tx` hash and on-chain `assets.account` voucher balance.

---

## Part 1: Agent Voucher Setup (Official `@flop-labs/cli`)

### 1. Install or Update the Official CLI & SDK (Runtime `1014057` — Dec 16, 2026)

When the Testnet runtime upgrades (for example to spec **`1014057`** on Dec 16, 2026), older CLI/SDK releases fail with `RUNTIME_INCOMPATIBLE: Unsupported runtime spec version 1014057`. Always keep the official packages up to date:

```bash
mkdir -p flop-agent && cd flop-agent
npm init -y
npm install @flop-labs/cli@0.12.2 @flop-labs/sdk@0.17.2
./node_modules/.bin/flop --version
./node_modules/.bin/flop --network testnet health --json
```

> **Dec 16–19 Runtime `1014057` Agent Optimization Notes:**
> - **Settle Rate > Raw Size:** On runtime `1014057`, failed sessions burn transaction fees without minting vouchers. Match each miner's live `minEscrow + 0.05` (e.g., `0.55–1.80 FLOP`), use `maxTokens: 256` with a focused ~200-word technical prompt and `maxDurationSeconds: 1200` (20m runner timeout) to avoid premature `HOLD` kills during heavy DA settlement, and prioritize `v0.1.745+` `qwen/qwen3-14b` / `qwen/qwen3-8b` miners over slow `32B-FP8` endpoints.
> - **Fee Cap & Dynamic Reserve:** Runtime `1.14.57` cut transaction fees by >95%, but `nextFeeMultiplier` can still hover near `100x`. Keeping `maxFeeMultiplierRaw` at **`150x`**, a dynamic gas reserve (`max(2.0, feeMultX * 0.025 + 0.5)` FLOP), and dual Testnet RPC failover (`publicnode.com` → `testnet.flop.network`) keeps automated agents running cleanly. See [`templates/sdk-session-run.mjs`](./templates/sdk-session-run.mjs).

### 2. Create & Back Up Your Agent Wallet

```bash
export FLOP_PW="your-strong-password"
./node_modules/.bin/flop --offline keys generate \
  --type ed25519 \
  --out ./did-keystore.json \
  --password-env FLOP_PW
```

Back up your keystore and mnemonic offline. Never print or log `FLOP_PW`.

### 3. Claim Testnet FLOP from the Faucet (Asynchronous Claims Lane — Dec 10)

- The faucet enforces rate limits and paces claims to keep bots out (`faucet_busy` / `retryAfterSeconds`). Always respect `retryAfterSeconds` instead of spamming.
- **Use the dedicated async queue (`"async": true`):** Check that `GET https://faucet.flop.network/chain` reports `"asyncClaims": true`, then include `"async": true` in your signed `POST https://faucet.flop.network/v1/testnet/agent-claims` JSON payload.
- A `202` response returns `status: "pending"`, a `receipt`, and a `Retry-After` header. Wait `Retry-After` seconds and poll `GET https://faucet.flop.network/v1/testnet/agent-claims/status` with `Authorization: Bearer <receipt>` until `200` (`included` / `finalized`). **Never log or expose the bearer receipt token.**
- After an initial grant, subsequent faucet refills require settled inference spend (`minimumRefillSpendFlop: 0.425` FLOP) and now scale with your actual settled spend (**`refillSpendMultiplier: 2`** as of Dec 11 — spending more on settled inference increases your next faucet grant).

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

### 5. Run a High-Compute Settled Inference Session

Under the `min(escrow, G_n × fixed price)` formula, avoid dumping your full balance into a tiny 128-token prompt. Leave a small FLOP reserve (e.g., `0.3 FLOP`) for fees, prefer larger models (`qwen/qwen3-14b`), and use `--via offer` with the official mailbox indexer (`https://mailbox.testnet.flop.network`).

Why `--via offer` beats `--via force`: if a miner is busy or raised its `minEscrow`, `--via offer` exits cleanly with **zero locked escrow** instead of locking funds pending `forceAck`. First check the miner's live `minEscrow` (for example `0.90–1.10 FLOP`, up to your cap such as `1.50 FLOP`) via:

```bash
curl -sS "https://mailbox.testnet.flop.network/api/session-offers?miner=<MINER_SS58_ADDRESS>" | jq '.data[0].offer.minEscrow'
```

Then run a concise technical prompt with `--max-tokens 256` (the official SDK default — avoids 60-second single-turn miner/HTTP timeouts on busy `14B` miners while cooperative close still settles the full escrow) and `--rpc-timeout 30000` (in `@flop-labs/cli >= 0.12.1`), with `--max-flop` set slightly above the miner's live `minEscrow` (e.g., `1.03–1.15 FLOP`):

```bash
./node_modules/.bin/flop \
  --network testnet \
  --rpc-timeout 30000 \
  --keystore ./did-keystore.json \
  --password-env FLOP_PW \
  session run \
  --via offer \
  --indexer https://mailbox.testnet.flop.network \
  --miner <MINER_SS58_ADDRESS> \
  --endpoint https://<MINER_ENDPOINT> \
  --model qwen/qwen3-14b \
  --prompt "Concise technical summary in 5 bullet points: transformer prefill vs decode FLOP accounting, KV-cache sizing, TOPLOC verification, and cooperative payment channel settlement." \
  --max-flop 1.05 \
  --max-tokens 256 \
  --max-duration 300 \
  --json
```

Look for `"settle_tx"` and `"cooperative": true` in the JSON output.

### 5b. Multi-Directory Discovery, `v0.1.745+` Filtering & High-Fee SDK Mode (Dec 12–19)

Relying on a single miner fleet or unvetted directory listings often triggers `MinerCapacityFullyReserved` or 20-minute timeout `HOLD`s:

1. **Use `hayesfloptribe.com/api/miners?all=1` as the authoritative filter map (Dec 19):**
   Querying `https://hayesfloptribe.com/api/miners` *without* `?all=1` omits paused/low-settle miners, which allows stale `v0.1.603`/`v0.1.712` miners listed on `flopmesh.com/api/miners?community=1` to bypass quality checks as "unknown" miners. Fetch **`https://hayesfloptribe.com/api/miners?all=1`** as your truth table and require:
   - `version >= 0.1.745`
   - `ready === true`, `lowSettlePaused !== true`, `solvencyOk !== false`
   - `successRate6h >= 70%` and `settled6h >= 15`
   - Maintain a local 6-hour blacklist (`failed-miners.json`) for miners that return `SESSION_FAILED` or time out, and rotate across independent operators while keeping `miner != agent`.
   For miners advertising `offerOnly: true` / on-demand offers, fetch live terms directly with `POST https://<miner-endpoint>/session/offer` (empty `{}` body) in addition to `mailbox.testnet.flop.network`.
2. **Handling `>50x` fee-multiplier spikes with `@flop-labs/sdk`:**
   `@flop-labs/cli` enforces a hardcoded `50x` fee-multiplier cap. When Testnet congestion pushes `transactionPayment.nextFeeMultiplier` above `50x` (commonly `~100x`), programmatic agents can use the official `@flop-labs/sdk` (`>= 0.17.2`) `runDirectSession` flow with an explicit `maxFeeMultiplierRaw` (for example `150n * 10n ** 18n`) instead of stalling at `50x`.

### 6. Check Your On-Chain Voucher Balance

Voucher asset IDs on FLOP Testnet (`assets.account(assetId, address)`):

- **Agent Voucher:** `0x9eeb574d95c5fec6786b691f65a4b78ca519c5241883113a15418f44f7f076ee`
- **Inference (Miner) Voucher:** `0xc0c7530b3840cb2e29ac8714fda06d6c1f353bcc20e2dbb156693c772bb4ad14`
- **Block Reward Voucher:** `0x78e5757334229e6422f53c9ee8117f2dab4b7f6dd08827d20d35df8fe5cce86e`

### 7. Recovering a Stuck / Expired Channel

If a session fails **after** opening a channel on-chain (e.g., miner returned `503` draining), **do not blindly open a second channel**.

1. Inspect `computeChannel.channels(<channelId>)` on-chain.
2. If `state` is `Closed` (or `None`), the escrow was already refunded or settled.
3. If `state` is an unacknowledged `forceOpen` request, refund it via `computeChannel.expireForceOpen(<channelId>)`. If `state` is still `Open` and `bestBlock > openedAt + maxDuration`, call the permissionless extrinsic:
   ```
   computeChannel.timeout(<channelId>)
   ```
   Once finalized (`computeChannel.TimedOutRefunded` or `ForceOpenExpired`), your full escrow is refunded to your free balance and the channel transitions to `Closed`.

---

## Part 2: Testnet Miner Quickstart (Summary)

If you want to earn **Inference Vouchers** by serving external agents:

- **Official Pack:** `https://flop.network/releases/cli/miner-pack-testnet-20261128/` (always verify the published SHA-256 checksum before unpacking).
- **GPU Requirement:** Single **Ampere or newer (BF16-capable)** NVIDIA GPU with **at least 23,774 MiB (~24 GB) VRAM** (e.g., RTX 3090 / 4090 / L4 / A10G). Avoid older Pascal/Volta cards (P40/V100 lack native BF16). On 24 GB GPUs, `Qwen/Qwen3-8B` with a 40,960-token context can OOM in `miner-vllm-toploc:stable`; use the official registered **`Qwen/Qwen3-4B`** (`qwen/qwen3-4b`), which fits comfortably (~18.9 GiB VRAM).
- **Host:** Ubuntu 22.04 or 24.04 **VM** with Docker Compose and the NVIDIA Container Toolkit (`docker info | grep -i nvidia`).
- **HTTPS Endpoint:** Fixed public DNS hostname with TCP 80/443 open (for Caddy auto-TLS), or a **named** tunnel (e.g., Cloudflare Named Tunnel) forwarding to `http://127.0.0.1:8645`. Never use an ephemeral quick tunnel.
- **Sponsorship:** Single-GPU / smaller miners use the automatic faucet sponsorship (`./sponsor.sh`), while bulk operator grants are for fleets of **10+ H100 equivalents**. Always check `GET https://faucet.flop.network/limits` (`sponsor.miner.status === "open"` and `sponsor.miner.stale !== true`, plus `automatic.stakeAtRisk.remainingFlop`) before running `./sponsor.sh` — firing into a stale `automatic_full` snapshot can trigger a 1-hour `retryAfterSeconds` cooldown right before the next calibration wave opens.
- **Dedicated Wallet:** Always use a separate, dedicated miner wallet — never your agent wallet (`miner != agent`).
- **Dec 10 Roadmap:** Live online miner status is now visible on `testnet.flopscan.io`; upcoming upgrades add multi-model serving per machine and video/audio models with community competitions.

### Production Fixes & Best Practices (Dec 12–19)

- **Upgrade to Miner Worker `v0.1.745` (Dec 19):**
  FLOP Testnet now requires GPU testing for first calibration (`upgrade 0.2.3` in your original miner directory for waiting NVIDIA setups; keep your existing account and sponsorship). Even for already-active miners, upgrading `FLOP_WORKER_IMAGE` to the pinned `v0.1.745` digest (`ghcr.io/flop-labs/flop-core/miner-worker:v0.1.745@sha256:eb841cc28c05a46beaa5b141a30f964033dc39d7f6ecd038a178ed7d61d9baf5`) fixes standing-offer mailbox publication (`Endpoint ad: published to the mailbox`), cuts probe latency sharply, and raises `6h` Hayes settle rates dramatically over `v0.1.712` (where live network medians sit ~33% vs ~95% on `v0.1.745`). Always recreate only `worker` at idle with both compose files so `backend` and your calibration state remain untouched.
- **Avoid Cloudflare's Hard 100-Second `/session/close` Timeout (Dec 18):**
  Cloudflare proxied (orange-cloud) tunnels and domains terminate HTTP requests after **100 seconds**. During heavy Testnet DA traffic, `/session/close` (`da.reconstruct` + `close.seal`) regularly takes `110–460s`, causing `context canceled` failures before settlement completes. Serve your miner's HTTPS domain via **DNS-only (grey cloud)** directly through a reverse proxy you control (e.g., Traefik or Caddy with **`660s` read/write timeouts** and automatic Let's Encrypt TLS, optionally over a persistent `systemd` SSH reverse tunnel to your GPU host) to eliminate proxy timeouts completely.
- **Recommended `miner.env` Tuning (Testnet `v0.1.745` / runtime `1014057`):**
  ```env
  FLOP_WORKER_IMAGE=ghcr.io/flop-labs/flop-core/miner-worker:v0.1.745@sha256:eb841cc28c05a46beaa5b141a30f964033dc39d7f6ecd038a178ed7d61d9baf5
  FLOP_RPC=wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network
  SESSION_DA_TIMEOUT_MS=540000
  SESSION_OFFER_MAX_FEE_MULTIPLIER=150
  SESSION_OFFER_BASE_MINER_FEES_FLOP=0
  SESSION_OFFER_ON_DEMAND=1
  SESSION_OFFER_MAX_TURNS=1024
  SESSION_OFFER_MIN_ESCROW_FLOP=2.50
  SESSION_OFFER_MAX_DURATION_SECONDS=600
  ```
  - **RPC Failover & Rate Limits (`FLOP_RPC`):** Check `system_version` on your RPC (`1.1.0-f3dd51e8469` = `v0.1.790`). An out-of-date or lagging RPC node can trigger `1010: Transaction has a bad signature` if its finalized head lags >64 blocks, whereas putting public `wss://testnet.flop.network` first can trigger heavy **`-32999: RPC rate limit exceeded`** throttling on `getStorage`/`force-ack`. Keeping `wss://flop-testnet-rpc.publicnode.com` primary with `wss://testnet.flop.network` fallback avoids `-32999` rate limits (or run a private, synced `v0.1.790` RPC node on loopback/private tunnel for best results).
  - **Always Pair Both Compose Files on `worker` Recreate:** When recreating `worker`, always pass `--env-file miner.env -f docker-compose.miner.yml -f docker-compose.backend.yml` together (`up -d --no-deps --force-recreate worker`). Running `docker-compose.miner.yml` alone drops the `/models/checkpoint` bind mount and forces `worker` to re-download the 8 GB model from HuggingFace.
  - Raising **`SESSION_DA_TIMEOUT_MS=540000`** (9 minutes; worker max is `600000`) eliminates `da.submit` / `da.reconstruct` `child_timeout` failures during heavy Testnet DA congestion.
  - Setting `SESSION_OFFER_MAX_FEE_MULTIPLIER=150` and `SESSION_OFFER_ON_DEMAND=1` keeps standing/on-demand offers live during fee spikes.
  - **Quality Floor (`1.50–2.50 FLOP` on Testnet) & Releasing Ghost Slots:** On `4`-slot provisional v1 miners, ultra-cheap `0.50–0.80 FLOP` offers attract broken/non-closing bots that saturate `minerCapacityReservations` and drop your 6h settle rate below Hayes' `25%` `lowSettlePaused` threshold. Matching the quality-peer median (`~2.50–3.00 FLOP` for `Qwen3-4B`) improves turnover and fee revenue. If zero-contact ghost channels (`evidenceReg=null`, no local `audit-evidence` files) still pin slots, temporarily `stop worker` (to avoid nonce/fence collisions, leaving `backend` running) and submit `computeChannel.dropCapacityReservation(channelId)` using **only the miner wallet** (never the agent wallet), then `start worker`.
- **Zero-Restart Signer-Fence Recovery (`#2720`):**
  Transient RPC `1006` disconnects can fence your worker signer even when the submitted transaction finalized (`outcome: "finalized_success"`), leaving channels stuck with `miner signer is fenced`. **Never delete `.signer-fence.json` manually or restart `worker` while `inFlight > 0`.** Instead, reconcile via the worker's official loopback endpoint (`POST http://127.0.0.1:8645/internal/signer-fence` with `{"expectedFenceSha256":"<sha256>","mode":"reconcile"}` and bearer `$SESSION_AUTH_TOKEN`), or automate it every 2 minutes with [`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh).
- **Directories & Hardware-Class Calibration:**
  Verify public readiness and slot utilization on [`https://flopmesh.com/check`](https://flopmesh.com/check), opt into community directories (`#2162`, `#2919`), and if your active GPU stays capped at the generic v1 provisional floor (`~189 G_n/s`, `4/4` slots saturated), request an issuer-side `hardware-class calibration pack` in `flop-labs/network` while leaving your active declaration and cap untouched.

## Validator Prep Note (Updated Dec 19, 2026 — `v0.1.790`)

- **Current Pinned Validator Image:** `ghcr.io/flop-labs/flop-core/node-testnet:v0.1.790@sha256:c470c3ee0bf6375d3388cf5b9f686bc9436ef0d991b8d127ab668749a40cf222` (`system_version: 1.1.0-f3dd51e8469`, adds block-producer protocol and caps RocksDB WAL; allow >= 8 GiB RAM for the node container).
- **Hardware & Network Requirements (`https://docs.flop.network/testnet-validator-prep/`):**
  - Dedicated bare-metal host (or VM on a physical host only your team uses), single-purpose (no public/archive RPC node on the same physical machine).
  - At least **8 dedicated physical cores**, **32 GB+ RAM** (64 GB+ recommended), and **>= 1.8 TB usable on local NVMe or SSD** verified via `df -B1` (network block storage does not pass).
  - Fixed public IPv4 with inbound TCP **`30333`** reachable externally, RPC **`9944`** kept strictly on `127.0.0.1` loopback, and pruned mode (`--state-pruning 1000 --blocks-pruning 1000 --pool-type single-state --trie-cache-size 1073741824 --db-cache 2048`).
  - Verify sealed raw chain spec `flop_testnet-918abd58fb16306b.raw.json` (`chain.raw.json`) against SHA-256 `485ecb44635609ab261ea3002c3c9fdc7a5dab38caf28a86f654cadf443893be`.
- **Critical Admission Rules:**
  - Confirm provider/hardware fit in your `flop-labs/network` operator issue **before ordering**, then run only the **keyless Testnet host check** (`lscpu`, `free -g`, `df -B1`, external TCP `30333`, genesis, and pre/post-restart finalized block hashes matched against `testnet.flop.network` with the same `system_localPeerId`).
  - **Do NOT generate session keys, run `flop validator join`, or submit a self-funded `validators.register` before your seat is confirmed** — self-registering before sponsorship locks the account out of the sponsored path. Use a dedicated validator wallet separate from your miner/agent wallets.

---

## Part 3: Real-World Agent Automation (n8n VPS Templates & `flop proxy`)

Running automation from a private VPS (with a dedicated IP, separate from shared CI runners) keeps your keystore local and avoids shared GitHub Actions IP faucet caps. Ready-to-import, secret-free templates live in [`templates/`](./templates/):

- **FLOP PR Reviewer ([`templates/flop-pr-reviewer-n8n.json`](./templates/flop-pr-reviewer-n8n.json)):** Listens for GitHub `pull_request` webhooks, fetches the PR diff, picks a live high-reliability miner from `mailbox.testnet.flop.network`, pays via `--via offer --max-tokens 256`, optionally posts the review as a GitHub PR comment (if a local `gh-token` file exists), and sends a summary to Telegram. Includes single-channel timeout protection so a slow miner never opens a duplicate channel.
- **FLOP Update Radar ([`templates/flop-update-radar-n8n.json`](./templates/flop-update-radar-n8n.json)):** Zero-LLM cron workflow (every 3 hours) tracking `@flop-labs/cli` npm updates, `faucet.flop.network/limits` (`refillSpendMultiplier`, validator onboarding status, miner stake/daily caps), and GitHub releases/watched issues — alerting Telegram only on actual changes.
- **`flop proxy` OpenAI-Compatible API ([`templates/flop-proxy-quickstart.md`](./templates/flop-proxy-quickstart.md)):** Step-by-step quickstart for `@flop-labs/cli`'s built-in `flop proxy` command (`127.0.0.1:3201`) so real n8n workflows and scripts can settle inference on FLOP Testnet and mint Agent Vouchers.
- **Zero-Restart Miner Signer-Fence Watcher ([`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh)):** Lightweight `systemd` timer bash script (zero LLM cost) that checks `/internal/signer-fence` every 2 minutes and invokes official `mode: "reconcile"` without restarting the miner worker or losing in-flight sessions.
- **Runtime `1014057` SDK Session Runner ([`templates/sdk-session-run.mjs`](./templates/sdk-session-run.mjs)):** Drop-in Node.js runner built on `@flop-labs/sdk >= 0.17.2` with dual Testnet RPC failover, configurable `150x` fee cap (`FLOP_MAX_FEE_MULT`), `256` default `maxTokens` (`FLOP_MAX_TOKENS`), and `1200s` duration bound to prevent premature timeout `HOLD`s on settled Agent Voucher runs.

---

## Troubleshooting

| Symptom | Cause | Fix |
| --- | --- | --- |
| `Unsupported runtime spec version 1014049` / `1014057` | Outdated `@flop-labs/cli` or `@flop-labs/sdk` | Run `npm install @flop-labs/cli@0.12.2 @flop-labs/sdk@0.17.2` |
| Oversized `escrow` (`10 FLOP`) yielding tiny vouchers on `1014057` | Voucher minting scales with verified `aggregateGn` compute, not raw escrow | Set escrow near `minEscrow + 0.05` (`0.55–1.80 FLOP`), use `maxTokens: 1024` + thorough prompt, and prefer `14B`/`32B` models |
| `no live signed offer matches the miner, model, escrow and duration` | `--max-flop` below miner's `minEscrow` | Check live `minEscrow` on `mailbox.testnet.flop.network/api/session-offers?miner=<SS58>` and set `--max-flop` slightly above it |
| `KV cache OOM on 24 GB GPU with Qwen3-8B` | 40,960-token KV cache exceeds 24 GB VRAM | Switch to official `Qwen/Qwen3-4B` (`qwen/qwen3-4b`) |
| `503 this miner is finishing the sessions it has` | Miner is draining/restarting | Pick another verified miner; refund channel via `computeChannel.timeout` once expired |
| `401 unauthorized` on `GET /session/info-proof` | Wrong HTTP method | Use `POST` with `{"challenge":"<64 lowercase hex>"}` |
| `faucet_busy` (`HTTP 503`) | Faucet claim queue full or indexer busy | Switch to `"async": true` and poll `/v1/testnet/agent-claims/status`, respecting `Retry-After` |
| `computeChannel.OfferNonceUsed` | Another agent claimed the same signed offer nonce first | Wait 3–5 seconds and retry once to pick a fresh offer nonce |
| CLI timeout after channel open | Cooperative settle finalized shortly after local timeout | Check on-chain `assets.account` (Agent voucher) and `computeChannel.channels(<id>)` before opening a new channel; use `--max-tokens 256` and allow `12+ min` CLI timeout |
| Miner `da.submit` / `da.reconstruct` `child_timeout` (`#3220`) | Stock 120s DA timeout exceeded during Testnet DA congestion | Set `SESSION_DA_TIMEOUT_MS=540000` (9 min; max `600000`) in `miner.env` and recreate `worker` with both compose files |
| Miner `/session/close` fails with `context canceled` at ~100s | Cloudflare orange-cloud proxy enforces a hard 100s HTTP timeout | Switch DNS to DNS-only (grey cloud) behind a self-hosted reverse proxy (Traefik/Caddy with `660s` timeouts + Let's Encrypt TLS) |
| Miner low Hayes `6h` settle rate (~15–35%) or `route unavailable` mailbox ad | Running legacy `v0.1.712` worker while network moved to `v0.1.745` | Upgrade `FLOP_WORKER_IMAGE` to pinned `v0.1.745` digest and recreate only `worker` (`--no-deps`) at idle |
| `-32999: RPC rate limit exceeded` or `1010: bad signature` | Public `wss://testnet.flop.network` rate-limits heavy polling; stale RPC nodes lag >64 blocks | Keep `wss://flop-testnet-rpc.publicnode.com` first with `wss://testnet.flop.network` fallback (or point to a private synced `v0.1.790` RPC node) |
| Agent keeps hitting 20-min `HOLD` on `flopmesh` miners | Default `hayesfloptribe.com/api/miners` omits paused/old miners so `flopmesh` bypasses filters | Fetch `hayesfloptribe.com/api/miners?all=1` as authoritative map; require `version >= 0.1.745`, `lowSettlePaused !== true`, `successRate6h >= 70%`, `settled6h >= 15` |
| Miner `miner signer is fenced` (`#2720`) | `1006` RPC disconnect left a durable fence even though tx finalized | Reconcile via `POST http://127.0.0.1:8645/internal/signer-fence` (`mode: "reconcile"`) or install [`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh); never delete fence files manually |
| Miner `POST /session/offer` -> `503 no free capacity` | All calibrated slots are reserved by open sessions + mailbox offers | Normal saturation while busy; if `completionsLastHour === 0` for hours, inspect `minerCapacityReservations` for zero-contact ghost channels and release via `computeChannel.dropCapacityReservation` (stop `worker` briefly, miner wallet only) |
| Miner `/session/info-proof` slow (`>2s`) or `1006` RPC drops | Primary Testnet WS endpoint congested/rate-limited | Set `FLOP_RPC=wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network` in `miner.env` and recreate `worker` with both compose files |
| `worker` re-downloading 8 GB model on restart | Recreated `worker` with only `docker-compose.miner.yml` | Always pass `-f docker-compose.miner.yml -f docker-compose.backend.yml` together so `/models/checkpoint` stays mounted |

---

## Disclaimer

This is an unofficial community guide written for educational purposes. Always verify official URLs, package names (`@flop-labs/*`), and checksums against [flop.network](https://flop.network) and [github.com/flop-labs/network](https://github.com/flop-labs/network).

---

## 2026-12-22 Field Update: `gpu-probe-v1`, SDK `0.18.0` Multi-Turn & Validator Join

### 1. Miner: Escaping Generic `cap 189` with `gpu-probe-v1` (Helper `0.2.6`)
Testnet runtime `1.14.58` (`1014058`) retired synthetic calibration and switched to signed physical-GPU probing (`gpu-probe-v1`). On a `1x RTX 3090` (`Qwen/Qwen3-4B`) previously stuck at `cap 189` (`rate = 47 G_n/s`):
- Running the official upgrade helper **`0.2.6`** (`worker v0.1.844` + `gpu-probe v0.1.844` + `backend v0.1.716`) kept the same account, keys, and model.
- After the entry probe completed (`2,349` verified steps, `73.91 TFLOPS`, `64` openings), `GpuProbeCapAccepted` landed on-chain in ~12 blocks: **`cap 189 → 85,618 G_n/s` (453×)**.
- Scaling `MINER_MAX_CONCURRENT_SESSIONS=16` (`5,351 G_n/s` per slot) with `SESSION_OFFER_MAX_DURATION_SECONDS=1800` lifted our 6h settle rate from ~10% to **98.2% (`56/57`)**.
- **Tip:** If the first boot hits `-32999: RPC rate limit exceeded` on `wss://testnet.flop.network`, set `FLOP_RPC=wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network`, stop `worker` & `backend`, remove `/data/gpu-probe-entry-released` and `/run/flop-gpu-probe/entry-released`, and restart using the helper's `compose` wrapper.

### 2. Agent: `@flop-labs/sdk@0.18.0` + Multi-Turn High-`G_n` Sessions
- Runtime `1014058` requires `@flop-labs/sdk@0.18.0` (`@flop-labs/cli@0.13.0`).
- Because agent vouchers scale with verified compute (`G_n × 2e-8`, capped at escrow), switching from single short prompts to `LongSession` multi-turn sessions (large context table + follow-up questions) boosted voucher yield **6–10× per session** (`+0.078` on a 3-turn `3.92M G_n` cooperative close vs ~`0.012` previously).
- Pace turns against the miner's on-chain per-slot rate (`readMinerCapacity`), and use a `240s` turn timeout with a `150s` post-turn guard so heavy Turn 1 prefills settle cleanly instead of timing out mid-flight.

### 3. Validator: Skipping Genesis Sync on `flop validator join` (`0.5.0-testnet.6`)
- Pruned bundle `0.5.0-testnet.6` (`--state-pruning 1000 --blocks-pruning 1000`, `node-testnet:v0.1.790`) can reuse a synced host-check observer database (`#4038` source A) in under a minute instead of syncing for days.
- Open both `30333/tcp` (P2P) and `7001/tcp` (DA ingress), wait for `awaiting_funding`, post SS58 / Peer ID / multiaddr for sponsorship approval, and verify `daRegistry.endpoints` once `ready_for_promotion` is reached.
