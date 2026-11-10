#!/usr/bin/env node
// Look up the IDs config.json needs (shop, product blueprint, print provider).
// Usage:
//   node scripts/printify-catalog.mjs shops                     → your shopId (the connected Etsy shop)
//   node scripts/printify-catalog.mjs search "comfort colors"   → blueprintId candidates
//   node scripts/printify-catalog.mjs providers <blueprintId>   → printProviderId candidates
//   node scripts/printify-catalog.mjs variants <blueprintId> <printProviderId>  → colors & sizes available
import { loadEnv, parseArgs, die } from "./lib.mjs";
import { printify } from "./printify-api.mjs";

loadEnv();
const [cmd, x, y] = parseArgs()._;

if (cmd === "shops") {
  for (const s of await printify("GET", "/shops.json")) console.log(`shopId ${s.id}  "${s.title}"  (${s.sales_channel})`);
} else if (cmd === "search") {
  const q = String(x || "").toLowerCase() || die('usage: search "text"');
  const all = await printify("GET", "/catalog/blueprints.json");
  for (const b of all.filter((b) => `${b.title} ${b.brand} ${b.model}`.toLowerCase().includes(q)).slice(0, 30)) {
    console.log(`blueprintId ${b.id}  ${b.brand} ${b.model}: ${b.title}`);
  }
} else if (cmd === "providers") {
  for (const p of await printify("GET", `/catalog/blueprints/${x || die("blueprintId?")}/print_providers.json`)) {
    console.log(`printProviderId ${p.id}  ${p.title}${p.location ? `  (${p.location.country})` : ""}`);
  }
} else if (cmd === "variants") {
  const r = await printify("GET", `/catalog/blueprints/${x || die("blueprintId?")}/print_providers/${y || die("printProviderId?")}/variants.json`);
  const colors = new Set(), sizes = new Set();
  for (const v of r.variants) { colors.add(v.options?.color); sizes.add(v.options?.size); }
  console.log(`${r.variants.length} variants\nColors: ${[...colors].join(", ")}\nSizes:  ${[...sizes].join(", ")}`);
  const ph = r.variants[0]?.placeholders?.find((p) => p.position === "front");
  if (ph) console.log(`Front print area: ${ph.width}×${ph.height}px (make art at least this size)`);
} else {
  die("commands: shops | search <text> | providers <blueprintId> | variants <blueprintId> <printProviderId>");
}
