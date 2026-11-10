#!/usr/bin/env node
// The scoreboard: money in vs. money out, per department.
// Usage:
//   node scripts/scoreboard.mjs
//   node scripts/scoreboard.mjs add-cost --dept shirts --category ai_text --usd 12.40 --note "Anthropic, Nov"
//   node scripts/scoreboard.mjs add-sale --dept shirts --design <id> --order 3051 --revenue 29.99 --production 12.10 --fees 3.40
// Categories: ai_text, ai_image, listing_fee, ads, tools, other
// The ledger is plain CSV in ledger/, so you can open it in Excel or Google Sheets.
import { parseArgs, die, loadConfig, readLedger, appendLedger, listStage } from "./lib.mjs";

const a = parseArgs();
const cfg = loadConfig();
const today = new Date().toISOString().slice(0, 10);
const money = (n) => (n < 0 ? "-$" : "$") + Math.abs(n).toFixed(2);

const [cmd] = a._;
if (cmd === "add-cost") {
  if (!a.dept || !a.category || a.usd === undefined) die("need --dept --category --usd");
  appendLedger("costs.csv", { date: a.date || today, dept: a.dept, category: a.category, usd: Number(a.usd), design: a.design || "", note: a.note || "" });
  console.log("✓ cost added"); process.exit(0);
}
if (cmd === "add-sale") {
  if (!a.dept || a.revenue === undefined) die("need --dept --revenue (and ideally --production --fees --design --order)");
  appendLedger("sales.csv", { date: a.date || today, dept: a.dept, design: a.design || "", order: a.order || "", revenue_usd: Number(a.revenue), production_usd: Number(a.production || 0), fees_usd: Number(a.fees || 0), note: a.note || "" });
  console.log("✓ sale added"); process.exit(0);
}
if (cmd) die("commands: (none) | add-cost | add-sale");

const costs = readLedger("costs.csv"), sales = readLedger("sales.csv");
const published = listStage("published");
const sum = (rows, f) => rows.reduce((s, r) => s + Number(r[f] || 0), 0);

console.log(`SCOREBOARD (${today})\n`);
let totalProfit = 0;
for (const [dept, dc] of Object.entries(cfg.departments)) {
  const c = costs.filter((r) => r.dept === dept), s = sales.filter((r) => r.dept === dept);
  const revenue = sum(s, "revenue_usd");
  const production = sum(s, "production_usd"), fees = sum(s, "fees_usd");
  const ai = sum(c.filter((r) => r.category.startsWith("ai_")), "usd");
  const other = sum(c.filter((r) => !r.category.startsWith("ai_")), "usd");
  const profit = revenue - production - fees - ai - other;
  totalProfit += profit;
  const live = published.filter((d) => d.dept === dept).length;
  const day = dc.startDate ? Math.floor((Date.parse(today) - Date.parse(dc.startDate)) / 86400000) : null;

  console.log(`■ ${dept.toUpperCase()}${day !== null ? `   day ${day} of 60` : "   (not started: set startDate in config.json)"}`);
  console.log(`  Listings live: ${live}    Orders: ${s.length}`);
  console.log(`  Revenue ${money(revenue)}  −  Printify ${money(production)}  −  Etsy fees ${money(fees)}`);
  console.log(`  −  AI ${money(ai)}  −  listing fees/ads/other ${money(other)}`);
  console.log(`  = PROFIT ${money(profit)}${live ? `    (AI cost per live listing: ${money(ai / live)})` : ""}`);
  if (day !== null && day >= 60) console.log(`  ⚠ DAY-60 DECISION: ${profit > 0 ? "beating costs, keep going" : "not beating costs: kill rule says shut it off"}`);
  console.log("");
}
console.log(`TOTAL PROFIT: ${money(totalProfit)}`);
console.log("(Doesn't include your time. Track it honestly: if this is 5 hrs/week for $40, say so.)");
