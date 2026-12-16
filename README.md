# FLOP Network Testnet Guide (Official CLI — Agent Vouchers & Miner)

> **Community Guide** — Uses **official `@flop-labs` packages only** (`@flop-labs/cli` and the official `miner-pack-testnet` release). Testnet FLOP has no monetary value.

A practical, battle-tested guide to earning **Agent Vouchers** and running a **Testnet Miner** on FLOP Network Testnet (`wss://testnet.flop.network`) without falling into common traps (runtime upgrades, fee spikes, draining miners, or stuck channels).

---

## Key Network Facts (Updated Dec 16, 2026)

| Parameter | Value |
| --- | --- |
| **Testnet RPC** | `wss://testnet.flop.network` (community-verified Testnet failover: `wss://flop-testnet-rpc.publicnode.com` — same genesis) |
| **Genesis Hash** | `0x918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800` |
| **Active Runtime** | Spec `1014057` (compute-weighted `aggregateGn` voucher minting) |
| **Faucet** | `https://faucet.flop.network` (`refillSpendMultiplier: 2` live as of Dec 11) |
| **Session Offers (Mailbox)** | `https://mailbox.testnet.flop.network/api/session-offers` |
| **Community Directories** | `https://flopmesh.com` (`/check`, `/api/miners?community=1`) & `https://hayesfloptribe.com` |
| **Explorer** | `https://testnet.flopscan.io` |
| **Online Miner Analytics** | `https://testnet.flopscan.io` (live online miner status as of Dec 10) |
| **Voucher Start Block** | Block `448,897` (Nov 30, 2026) |
| **Official CLI** | `@flop-labs/cli` (`>= 0.12.2` — admits runtime `1014057`, `--rpc-timeout`, `flop network status`) |
| **Official SDK** | `@flop-labs/sdk` (`>= 0.17.2` — admits runtime `1014057`, custom `maxFeeMultiplierRaw` above CLI's `50x` cap) |
| **Miner Worker** | `v0.1.712` (official `releases.json` latest; cached `/session/info-proof` readiness & calibration catch-up) |
| **Validator Node** | `v0.1.713` (recommended — zero peer bans; pruned snapshots coming soon) |

---

## Core Rules (Read Before Starting)

1. **Voucher Formula & Path (Dec 9–10, 2026):**
   `Vouchers = min(escrow, G_n processed × fixed price)` (retroactive). Under the Dec 10 Agent Voucher path, **only Test FLOP claimed by your agent from the faucet and spent on settled inference counts**. A large escrow locked against a tiny 1-sentence prompt no longer increases vouchers (and free channels earn zero vouchers). Maximize **actual verified compute (`G_n`)** per FLOP by using longer prompts, `--via offer --indexer https://mailbox.testnet.flop.network`, `--max-tokens 1024`, larger models (`qwen/qwen3-14b`), and matching each miner's live `minEscrow` (typically `0.95–1.50 FLOP`) across multiple sessions instead of dumping all 10 FLOP into one short turn.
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

> **Dec 16 Runtime `1014057` Agent Optimization Notes:**
> - **Compute-Weighted Vouchers (`aggregateGn`):** On runtime `1014057`, on-chain voucher issuance scales with actual verified compute (`aggregateGn`) rather than raw locked `escrow`. Do **not** lock oversized `10 FLOP` escrows for short `256`-token prompts — match each miner's live `minEscrow + 0.05` (e.g., `0.55–1.80 FLOP`, just above the `0.50 FLOP` faucet refill gate), raise `maxTokens` to **`1024`** with thorough technical prompts, and prioritize larger models (`qwen/qwen3-14b`, `qwen/qwen3-32b`).
> - **Fee Cap & Dynamic Reserve:** During `90x–100x` congestion, an `85x` cap causes a silent spend/claim deadlock (`agent_spend_missing`). Raising `maxFeeMultiplierRaw` to **`150x`** (matching Hayes's `greenMax: 150`), using a dynamic gas reserve (`max(2.0, feeMultX * 0.025 + 0.5)` FLOP), and pairing dual Testnet RPCs (`publicnode.com` → `testnet.flop.network`) keeps automated agents running cleanly without `1006` hangs. See [`templates/sdk-session-run.mjs`](./templates/sdk-session-run.mjs).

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

### 5b. Multi-Directory Idle-Slot Discovery & High-Fee SDK Mode (Dec 12–13)

Relying on a single miner fleet often triggers `MinerCapacityFullyReserved` or timed-out sessions during busy windows:

1. **Discover idle, ready miners across community directories:**
   Query [`https://flopmesh.com/api/miners?community=1`](https://flopmesh.com/api/miners?community=1) (returns verified miners with `ready: true` and open free slots) alongside `https://hayesfloptribe.com/api/miners`. For miners advertising `offerOnly: true` / on-demand offers, fetch live terms directly with `POST https://<miner-endpoint>/session/offer` (empty `{}` body) in addition to `mailbox.testnet.flop.network`. Rotate across independent operators for strong counterparty diversity while keeping `miner != agent`.
2. **Handling `>50x` fee-multiplier spikes with `@flop-labs/sdk`:**
   `@flop-labs/cli` enforces a hardcoded `50x` fee-multiplier cap. When Testnet congestion temporarily pushes `transactionPayment.nextFeeMultiplier` between `50x` and `85x` while your agent still holds plenty of free FLOP, programmatic agents can use the official `@flop-labs/sdk` (`>= 0.17.1`) `runPromptSession` flow with an explicit `maxFeeMultiplierRaw` (for example `85n * 10n ** 18n`) instead of stalling at `50x`.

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

### Production Fixes & Best Practices (Dec 12–13)

- **Upgrade to Miner Worker `v0.1.712`:** Caches `backendStamp` for `/session/info-proof` so directory readiness probes stay fast under full GPU load and ensures calibration job catch-up.
- **Recommended `miner.env` Tuning (Testnet `v0.1.712` / runtime `1014049`):**
  ```env
  FLOP_RPC=wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network
  SESSION_DA_TIMEOUT_MS=360000
  SESSION_OFFER_MAX_FEE_MULTIPLIER=150
  SESSION_OFFER_BASE_MINER_FEES_FLOP=0
  SESSION_OFFER_ON_DEMAND=1
  SESSION_OFFER_MIN_ESCROW_FLOP=1.60
  SESSION_OFFER_MAX_DURATION_SECONDS=600
  ```
  - **RPC Failover (`FLOP_RPC`):** Comma-separated Testnet endpoints (`publicnode` primary, official `testnet.flop.network` fallback — both share Testnet genesis `0x918abd58...`) eliminate `1006` disconnects and cut `/session/info-proof` probe latency from `2.3–2.9s` down to `~0.25–0.7s` so directories (`FLOPMesh`, `Hayes`) do not time out.
  - **Always Pair Both Compose Files on `worker` Recreate:** When recreating `worker`, always pass `-f docker-compose.miner.yml -f docker-compose.backend.yml` together (`up -d --no-deps --force-recreate worker`). Running `docker-compose.miner.yml` alone drops the `/models/checkpoint` bind mount and forces `worker` to re-download the 8 GB model from HuggingFace.
  - Raising `SESSION_DA_TIMEOUT_MS=360000` (6 minutes, up from the 120s default — see `#3220`) prevents false timeouts when Testnet DA uploads or `da.reconstruct` read-backs take `120–240s` during congestion.
  - Setting `SESSION_OFFER_MAX_FEE_MULTIPLIER=150` and `SESSION_OFFER_ON_DEMAND=1` keeps standing/on-demand offers live during fee spikes.
  - **Quality Floor (`1.50+ FLOP` / `600s` on Testnet) & Releasing Ghost Slots:** On `4`-slot provisional v1 miners, ultra-cheap `0.50–0.80 FLOP` offers attract broken/non-closing bots that saturate `minerCapacityReservations` and drop your 6h settle rate below Hayes' `25%` `lowSettlePaused` threshold. Raising `minEscrow` to `1.50–1.60+ FLOP` and `maxDuration` to `600` blocks improves turnover. If zero-contact ghost channels (`evidenceReg=null`, no local `audit-evidence` files) still pin slots, temporarily `stop worker` (to avoid nonce/fence collisions, leaving `backend` running) and submit `computeChannel.dropCapacityReservation(channelId)` using **only the miner wallet** (never the agent wallet), then `start worker`.
- **Zero-Restart Signer-Fence Recovery (`#2720`):**
  Transient `wss://testnet.flop.network` `1006` disconnects can fence your worker signer even when the submitted transaction finalized (`outcome: "finalized_success"`), leaving channels stuck with `miner signer is fenced`. **Never delete `.signer-fence.json` manually or restart `worker` while `inFlight > 0`.** Instead, reconcile via the worker's official loopback endpoint (`POST http://127.0.0.1:8645/internal/signer-fence` with `{"expectedFenceSha256":"<sha256>","mode":"reconcile"}` and bearer `$SESSION_AUTH_TOKEN`), or automate it every 2 minutes with [`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh).
- **Directories & Hardware-Class Calibration:**
  Verify public readiness and slot utilization on [`https://flopmesh.com/check`](https://flopmesh.com/check), opt into community directories (`#2162`, `#2919`), and if your active GPU stays capped at the generic v1 provisional floor (`~189 G_n/s`, `4/4` slots saturated), request an issuer-side `hardware-class calibration pack` in `flop-labs/network` while leaving your active declaration and cap untouched.

## Validator Note (Updated Dec 13, 2026)

- **v0.1.713 Recommended Upgrade (Dec 13):** FLOP Labs recommends upgrading existing Testnet validator nodes to **`v0.1.713`** (keep existing database, keys, DA services, and pruning settings; zero peer bans observed across founding validators). **Pruned snapshots** (significantly smaller storage footprint) were also tested and will be published soon.
- **Validator Onboarding:** Preparing a validator requires a dedicated bare-metal server (non-Hetzner / non-OVH, >=8 cores, >=32–64 GB RAM, >=1.8 TB single local NVMe/SSD volume, 1 Gbps, fixed IPv4) — confirm provider/model fit in your application issue before ordering hardware.

---

## Part 3: Real-World Agent Automation (n8n VPS Templates & `flop proxy`)

Running automation from a private VPS (with a dedicated IP, separate from shared CI runners) keeps your keystore local and avoids shared GitHub Actions IP faucet caps. Ready-to-import, secret-free templates live in [`templates/`](./templates/):

- **FLOP PR Reviewer ([`templates/flop-pr-reviewer-n8n.json`](./templates/flop-pr-reviewer-n8n.json)):** Listens for GitHub `pull_request` webhooks, fetches the PR diff, picks a live high-reliability miner from `mailbox.testnet.flop.network`, pays via `--via offer --max-tokens 256`, optionally posts the review as a GitHub PR comment (if a local `gh-token` file exists), and sends a summary to Telegram. Includes single-channel timeout protection so a slow miner never opens a duplicate channel.
- **FLOP Update Radar ([`templates/flop-update-radar-n8n.json`](./templates/flop-update-radar-n8n.json)):** Zero-LLM cron workflow (every 3 hours) tracking `@flop-labs/cli` npm updates, `faucet.flop.network/limits` (`refillSpendMultiplier`, validator onboarding status, miner stake/daily caps), and GitHub releases/watched issues — alerting Telegram only on actual changes.
- **`flop proxy` OpenAI-Compatible API ([`templates/flop-proxy-quickstart.md`](./templates/flop-proxy-quickstart.md)):** Step-by-step quickstart for `@flop-labs/cli`'s built-in `flop proxy` command (`127.0.0.1:3201`) so real n8n workflows and scripts can settle inference on FLOP Testnet and mint Agent Vouchers.
- **Zero-Restart Miner Signer-Fence Watcher ([`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh)):** Lightweight `systemd` timer bash script (zero LLM cost) that checks `/internal/signer-fence` every 2 minutes and invokes official `mode: "reconcile"` without restarting the miner worker or losing in-flight sessions.
- **Runtime `1014057` SDK Session Runner ([`templates/sdk-session-run.mjs`](./templates/sdk-session-run.mjs)):** Drop-in Node.js runner built on `@flop-labs/sdk >= 0.17.2` with dual Testnet RPC failover, configurable `150x` fee cap (`FLOP_MAX_FEE_MULT`), `1024` `maxTokens` (`FLOP_MAX_TOKENS`), and `600s` duration bound for compute-weighted Agent Vouchers.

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
| Miner `da.submit` / `da.reconstruct` `child_timeout` (`#3220`) | Stock 120s DA timeout exceeded during Testnet DA congestion | Set `SESSION_DA_TIMEOUT_MS=360000` in `miner.env` and recreate the `worker` container |
| Miner `miner signer is fenced` (`#2720`) | `1006` RPC disconnect left a durable fence even though tx finalized | Reconcile via `POST http://127.0.0.1:8645/internal/signer-fence` (`mode: "reconcile"`) or install [`templates/flop-fence-watch.sh`](./templates/flop-fence-watch.sh); never delete fence files manually |
| Miner `POST /session/offer` -> `503 no free capacity` | All calibrated slots are reserved by open sessions + mailbox offers | Normal saturation while busy; if `completionsLastHour === 0` for hours, inspect `minerCapacityReservations` for zero-contact ghost channels and release via `computeChannel.dropCapacityReservation` (stop `worker` briefly, miner wallet only) |
| Miner `/session/info-proof` slow (`>2s`) or `1006` RPC drops | Primary Testnet WS endpoint congested/rate-limited | Set `FLOP_RPC=wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network` in `miner.env` and recreate `worker` with both compose files |
| `worker` re-downloading 8 GB model on restart | Recreated `worker` with only `docker-compose.miner.yml` | Always pass `-f docker-compose.miner.yml -f docker-compose.backend.yml` together so `/models/checkpoint` stays mounted |

---

## Disclaimer

This is an unofficial community guide written for educational purposes. Always verify official URLs, package names (`@flop-labs/*`), and checksums against [flop.network](https://flop.network) and [github.com/flop-labs/network](https://github.com/flop-labs/network).
