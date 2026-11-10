// Shared helpers for the factory scripts. No external dependencies: Node 20+ only.
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";
import { fileURLToPath } from "node:url";

export const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
export const DESIGNS = path.join(ROOT, "designs");
export const LEDGER = path.join(ROOT, "ledger");
export const STAGES = ["drafts", "queue", "approved", "published", "rejected"];

export function die(msg, code = 1) {
  console.error("✗ " + msg);
  process.exit(code);
}

// Minimal .env loader (KEY=value lines). Real environment variables win.
export function loadEnv() {
  const file = path.join(ROOT, ".env");
  if (!fs.existsSync(file)) return;
  for (const line of fs.readFileSync(file, "utf8").split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*?)\s*$/);
    if (!m || line.trim().startsWith("#")) continue;
    const val = m[2].replace(/^["']|["']$/g, "");
    if (process.env[m[1]] === undefined) process.env[m[1]] = val;
  }
}

export function loadConfig() {
  const file = path.join(ROOT, "config.json");
  const fallback = path.join(ROOT, "config.example.json");
  const use = fs.existsSync(file) ? file : fallback;
  if (use === fallback) console.warn("! config.json not found, using config.example.json");
  return JSON.parse(fs.readFileSync(use, "utf8"));
}

// Tiny argv parser: --key value, --flag, and positional args.
export function parseArgs(argv = process.argv.slice(2)) {
  const out = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a.startsWith("--")) {
      const key = a.slice(2);
      const next = argv[i + 1];
      if (next === undefined || next.startsWith("--")) out[key] = true;
      else { out[key] = next; i++; }
    } else out._.push(a);
  }
  return out;
}

export function slug(s) {
  return String(s).toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 40) || "design";
}

export function newId(title) {
  const d = new Date().toISOString().slice(0, 10).replace(/-/g, "");
  return `${d}-${slug(title)}-${crypto.randomBytes(2).toString("hex")}`;
}

export function stageDir(stage) {
  const dir = path.join(DESIGNS, stage);
  fs.mkdirSync(dir, { recursive: true });
  return dir;
}

export function listStage(stage) {
  const dir = stageDir(stage);
  return fs.readdirSync(dir, { withFileTypes: true })
    .filter((e) => e.isDirectory())
    .map((e) => readDesign(path.join(dir, e.name)))
    .filter(Boolean);
}

export function readDesign(dir) {
  const file = path.join(dir, "design.json");
  if (!fs.existsSync(file)) return null;
  const d = JSON.parse(fs.readFileSync(file, "utf8"));
  d._dir = dir;
  d._stage = path.basename(path.dirname(dir));
  return d;
}

export function writeDesign(d) {
  const { _dir, _stage, ...data } = d; // eslint-disable-line no-unused-vars
  fs.writeFileSync(path.join(_dir, "design.json"), JSON.stringify(data, null, 2) + "\n");
}

export function findDesign(id) {
  for (const stage of STAGES) {
    const dir = path.join(DESIGNS, stage, id);
    if (fs.existsSync(path.join(dir, "design.json"))) return readDesign(dir);
  }
  return null;
}

export function moveDesign(d, toStage) {
  const dest = path.join(stageDir(toStage), path.basename(d._dir));
  fs.renameSync(d._dir, dest);
  d._dir = dest;
  d._stage = toStage;
  return d;
}

// ---- Ledger (plain CSV files the owner can open in Excel/Sheets) ----

const LEDGER_HEADERS = {
  "costs.csv": ["date", "dept", "category", "usd", "design", "note"],
  "sales.csv": ["date", "dept", "design", "order", "revenue_usd", "production_usd", "fees_usd", "note"],
};

function csvEscape(v) {
  const s = v === undefined || v === null ? "" : String(v);
  return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

export function appendLedger(name, row) {
  fs.mkdirSync(LEDGER, { recursive: true });
  const file = path.join(LEDGER, name);
  const headers = LEDGER_HEADERS[name];
  if (!fs.existsSync(file)) fs.writeFileSync(file, headers.join(",") + "\n");
  fs.appendFileSync(file, headers.map((h) => csvEscape(row[h])).join(",") + "\n");
}

export function readLedger(name) {
  const file = path.join(LEDGER, name);
  if (!fs.existsSync(file)) return [];
  const rows = parseCsv(fs.readFileSync(file, "utf8"));
  const [head, ...rest] = rows;
  return rest.filter((r) => r.length > 1 || r[0]).map((r) => Object.fromEntries(head.map((h, i) => [h, r[i] ?? ""])));
}

function parseCsv(text) {
  const rows = [];
  let row = [], field = "", q = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    if (q) {
      if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
      else if (c === '"') q = false;
      else field += c;
    } else if (c === '"') q = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n") { row.push(field.replace(/\r$/, "")); rows.push(row); row = []; field = ""; }
    else field += c;
  }
  if (field || row.length) { row.push(field); rows.push(row); }
  return rows;
}

export function monthSpend(dept, month = new Date().toISOString().slice(0, 7)) {
  return readLedger("costs.csv")
    .filter((r) => r.dept === dept && r.date.startsWith(month) && r.category.startsWith("ai_"))
    .reduce((s, r) => s + Number(r.usd || 0), 0);
}

// ---- PNG header reader (size + whether it has transparency) ----
export function pngInfo(file) {
  const buf = fs.readFileSync(file);
  if (buf.length < 33 || buf.readUInt32BE(0) !== 0x89504e47) return null;
  const width = buf.readUInt32BE(16), height = buf.readUInt32BE(20), colorType = buf[25];
  const hasAlpha = colorType === 4 || colorType === 6 || buf.includes(Buffer.from("tRNS"));
  return { width, height, hasAlpha };
}
