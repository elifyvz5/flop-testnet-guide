/**
 * Official @flop-labs/sdk (>= 0.17.2) direct session runner for FLOP Testnet (runtime 1014057).
 *
 * Usage:
 *   export FLOP_KEYSTORE="./did-keystore.json"
 *   export FLOP_PW="your-keystore-password"
 *   export FLOP_MAX_FEE_MULT="150"   # matches Hayes greenMax (150x)
 *   export FLOP_MAX_TOKENS="256"     # reliable cooperative close under DA congestion
 *   export FLOP_MAX_DURATION_SEC="1200"
 *   node sdk-session-run.mjs <MINER_SS58> <MINER_HTTPS_ENDPOINT> <MODEL_SLUG> <ESCROW_FLOP> "<PROMPT>"
 *
 * Security: Never commit or log FLOP_PW or your keystore file.
 */
import fs from "fs";
import { Keyring } from "@polkadot/keyring";
import { cryptoWaitReady } from "@polkadot/util-crypto";
import { FlopClient, runDirectSession } from "@flop-labs/sdk";

const [miner, endpoint, model, escrowStr, prompt] = process.argv.slice(2);
if (!miner || !endpoint || !model || !escrowStr || !prompt) {
  console.error("Usage: node sdk-session-run.mjs <miner> <endpoint> <model> <escrowFlop> <prompt>");
  process.exit(1);
}

const GENESIS_HASH = "0x918abd58fb16306b30ef3886514cfaebffecb4de43e82b6f8ec4795c43cfd800";
const KEYSTORE_PATH = process.env.FLOP_KEYSTORE || "./did-keystore.json";
const RPCS = (process.env.FLOP_RPCS || "wss://flop-testnet-rpc.publicnode.com,wss://testnet.flop.network")
  .split(",")
  .map((u) => u.trim())
  .filter(Boolean);
const MAX_FEE_MULT = BigInt(process.env.FLOP_MAX_FEE_MULT || "150") * (10n ** 18n);
const MAX_TOKENS = Math.max(256, Math.min(2048, Number(process.env.FLOP_MAX_TOKENS || "256") || 256));
const MAX_DURATION_SEC = Math.max(300, Number(process.env.FLOP_MAX_DURATION_SEC || "1200") || 1200);

function toRaw(decStr) {
  const [w, f = ""] = String(decStr).split(".");
  return BigInt(w || "0") * (10n ** 18n) + BigInt((f + "000000000000000000").slice(0, 18));
}

async function connectClient(pair) {
  let lastErr = null;
  for (const url of RPCS) {
    try {
      return await FlopClient.createWithKeypair(url, pair, {
        expectedGenesisHash: GENESIS_HASH,
        timeoutMs: 25000,
      });
    } catch (e) {
      lastErr = e;
    }
  }
  throw lastErr || new Error("RPC unreachable");
}

let client = null;
try {
  await cryptoWaitReady();
  const pw = (process.env.FLOP_PW || "").trim();
  if (!pw) throw new Error("FLOP_PW environment variable is required");
  const ks = JSON.parse(fs.readFileSync(KEYSTORE_PATH, "utf8"));
  const pair = new Keyring().createFromJson(ks);
  pair.decodePkcs8(pw);

  client = await connectClient(pair);
  const result = await runDirectSession({
    api: client.api,
    signer: client.signer,
    miner,
    model,
    prompt,
    maxFlop: toRaw(escrowStr),
    maxTokens: MAX_TOKENS,
    maxDurationSeconds: MAX_DURATION_SEC,
    via: "offer",
    endpoint,
    indexerUrl: "https://mailbox.testnet.flop.network",
    maxFeeMultiplierRaw: MAX_FEE_MULT,
  });

  const chHex = "0x" + Buffer.from(result.channelId).toString("hex");
  const coop = Boolean(result.settlement && "cooperative" in result.settlement && result.settlement.cooperative);
  console.log(JSON.stringify({
    miner: result.miner,
    channel: chHex,
    settle_tx: result.settleTx || null,
    cooperative: coop,
  }));
} catch (err) {
  const msg = String((err && err.message) || err);
  const chMatch = msg.match(/0x[0-9a-fA-F]{64}/);
  const ch =
    err && err.channelId
      ? "0x" + Buffer.from(err.channelId).toString("hex")
      : chMatch
        ? chMatch[0]
        : null;
  console.log(JSON.stringify({
    code: (err && err.code) || "SESSION_FAILED",
    message: msg,
    channel: ch,
    recovery: ch ? "inspect finalized channel" : "no channel reported",
  }));
  process.exitCode = 1;
} finally {
  try {
    if (client && client.api) await client.api.disconnect();
  } catch {}
}
