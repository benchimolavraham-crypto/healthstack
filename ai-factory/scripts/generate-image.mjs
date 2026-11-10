#!/usr/bin/env node
// Generate the print artwork for a draft with OpenAI's image API, inside the department budget.
// Usage: node scripts/generate-image.mjs <design-id> [--quality low|medium|high] [--dry-run]
import fs from "node:fs";
import path from "node:path";
import { parseArgs, die, findDesign, writeDesign, loadConfig, loadEnv, monthSpend, appendLedger } from "./lib.mjs";

loadEnv();
const a = parseArgs();
const cfg = loadConfig();
const id = a._[0] || die("usage: generate-image.mjs <design-id>");
const d = findDesign(id) || die(`design not found: ${id}`);
if (d._stage !== "drafts") die(`${id} is in "${d._stage}", only drafts can be (re)generated`);

const img = cfg.images;
const quality = a.quality || img.quality;
const est = Number(img.estCostUsd) * (quality === "high" ? 3 : quality === "low" ? 0.3 : 1);
const cap = Number(cfg.departments[d.dept].monthlyCapUsd);
const spent = monthSpend(d.dept);
if (spent + est > cap) {
  die(`budget cap reached for "${d.dept}": $${spent.toFixed(2)} spent of $${cap}. Raise monthlyCapUsd in config.json to continue.`);
}

const STYLE_GUARD =
  "Print-ready t-shirt graphic. Transparent background, centered, no mockup, no shirt, no person wearing it. " +
  "Bold, simple shapes, thick outlines, limited color palette, readable from across a room. " +
  "Do not include any logos, brand names, trademarked characters or real people. ";
const textPart = d.printText ? ` The only text in the image is exactly: "${d.printText}", spelled exactly like that.` : " No text in the image.";
const prompt = STYLE_GUARD + d.imagePrompt + textPart;

if (a["dry-run"]) {
  console.log(`[dry run] would call ${img.model} (${img.size}, ${quality}), est. $${est.toFixed(2)}\n\n${prompt}`);
  process.exit(0);
}
if (img.provider !== "openai") die(`image provider "${img.provider}" is not wired up yet (only "openai")`);
if (!process.env.OPENAI_API_KEY) die("OPENAI_API_KEY is not set (put it in ai-factory/.env)");

const res = await fetch("https://api.openai.com/v1/images/generations", {
  method: "POST",
  headers: { Authorization: `Bearer ${process.env.OPENAI_API_KEY}`, "Content-Type": "application/json" },
  body: JSON.stringify({ model: img.model, prompt, size: img.size, quality, background: "transparent", output_format: "png", n: 1 }),
});
const body = await res.json().catch(() => ({}));
if (!res.ok) die(`image API error ${res.status}: ${body?.error?.message || JSON.stringify(body).slice(0, 300)}`);
const b64 = body?.data?.[0]?.b64_json || die("image API returned no image");

const file = path.join(d._dir, "art.png");
if (fs.existsSync(file)) fs.renameSync(file, path.join(d._dir, `art-old-${Date.now()}.png`));
fs.writeFileSync(file, Buffer.from(b64, "base64"));

appendLedger("costs.csv", { date: new Date().toISOString().slice(0, 10), dept: d.dept, category: "ai_image", usd: est.toFixed(3), design: d.id, note: `${img.model} ${quality}` });
d.history.push({ at: new Date().toISOString(), event: "image_generated", model: img.model, quality });
d.check = undefined; // artwork changed, so it must be re-checked
writeDesign(d);
console.log(`✓ Artwork saved: ${file}`);
console.log(`  Month spend for ${d.dept}: ~$${(spent + est).toFixed(2)} of $${cap}`);
console.log(`  Next: node scripts/check.mjs ${d.id}`);
