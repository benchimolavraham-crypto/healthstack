#!/usr/bin/env node
// Publish APPROVED designs to Printify, which pushes them to the connected Etsy shop.
// Dry run by default: it shows what it would do and changes nothing.
// Usage:
//   node scripts/publish.mjs              dry run for everything in designs/approved/
//   node scripts/publish.mjs --live       really publish
//   node scripts/publish.mjs --live --limit 5
import fs from "node:fs";
import path from "node:path";
import { parseArgs, die, listStage, writeDesign, moveDesign, loadConfig, loadEnv, appendLedger } from "./lib.mjs";
import { checkDesign, loadBlocklist } from "./check.mjs";
import { printify } from "./printify-api.mjs";

loadEnv();
const a = parseArgs();
const cfg = loadConfig();
const live = Boolean(a.live);
const limit = a.limit ? Number(a.limit) : Infinity;
const p = cfg.printify;

const approved = listStage("approved").slice(0, limit);
if (!approved.length) { console.log("Nothing approved yet. Run: node scripts/approve.mjs"); process.exit(0); }

const missing = ["shopId", "blueprintId", "printProviderId"].filter((k) => !p[k]);
if (live && missing.length) die(`config.json printify.${missing.join(", printify.")} not set. Use scripts/printify-catalog.mjs to find them.`);

function buildDescription(d) {
  return [d.description, cfg.descriptionFooter, cfg.aiDisclosure].filter(Boolean).join("\n\n");
}

let variants = null;
async function getVariants() {
  if (variants) return variants;
  const r = await printify("GET", `/catalog/blueprints/${p.blueprintId}/print_providers/${p.printProviderId}/variants.json`);
  variants = r.variants
    .filter((v) => p.colors.includes(v.options?.color) && p.sizes.includes(v.options?.size))
    .map((v) => ({ id: v.id, price: p.bigSizes.includes(v.options.size) ? p.bigSizePriceCents : p.priceCents, is_enabled: true }));
  if (!variants.length) die("no Printify variants match the colors/sizes in config.json. Check with printify-catalog.mjs variants");
  if (variants.length > 100) die(`${variants.length} variants selected; Printify allows 100 per product. Pick fewer colors/sizes.`);
  return variants;
}

const blocklist = loadBlocklist();
console.log(`${live ? "LIVE" : "DRY RUN"}: ${approved.length} approved design(s)\n`);

for (const d of approved) {
  // Safety check again, right before going public.
  const check = checkDesign(d, blocklist);
  if (!check.passed) {
    console.log(`✗ ${d.id}: failed the pre-publish check, skipping`);
    for (const pr of check.problems) console.log(`    ✗ ${pr}`);
    continue;
  }
  const description = buildDescription(d);
  console.log(`• ${d.id}\n    Title: ${d.title}\n    Tags:  ${d.tags.join(", ")}`);
  for (const w of check.warnings) console.log(`    ! ${w}`);

  if (!live) {
    console.log(`    Would upload art.png, create a product (blueprint ${p.blueprintId ?? "?"}, provider ${p.printProviderId ?? "?"},`);
    console.log(`    colors ${p.colors.join("/")}, sizes ${p.sizes.join("/")}, $${(p.priceCents / 100).toFixed(2)}), then publish to shop ${p.shopId ?? "?"}.`);
    console.log(`    Description ends with the AI disclosure: "${cfg.aiDisclosure.slice(0, 60)}…"\n`);
    continue;
  }

  try {
    d.printify = d.printify || {};
    if (!d.printify.productId) {
      const art = fs.readFileSync(path.join(d._dir, "art.png")).toString("base64");
      const upload = await printify("POST", "/uploads/images.json", { file_name: `${d.id}.png`, contents: art });
      const v = await getVariants();
      const product = await printify("POST", `/shops/${p.shopId}/products.json`, {
        title: d.title,
        description,
        tags: d.tags,
        blueprint_id: p.blueprintId,
        print_provider_id: p.printProviderId,
        variants: v,
        print_areas: [{
          variant_ids: v.map((x) => x.id),
          placeholders: [{ position: "front", images: [{ id: upload.id, ...p.placement }] }],
        }],
      });
      d.printify = { imageId: upload.id, productId: product.id };
      d.history.push({ at: new Date().toISOString(), event: "printify_product_created", productId: product.id });
      writeDesign(d); // saved right away so a retry never creates a duplicate product
    }
    await printify("POST", `/shops/${p.shopId}/products/${d.printify.productId}/publish.json`, {
      title: true, description: true, images: true, variants: true, tags: true, keyFeatures: true, shipping_template: true,
    });
    d.history.push({ at: new Date().toISOString(), event: "published" });
    d.publishedAt = new Date().toISOString();
    writeDesign(d);
    moveDesign(d, "published");
    appendLedger("costs.csv", { date: d.publishedAt.slice(0, 10), dept: d.dept, category: "listing_fee", usd: cfg.etsyListingFeeUsd, design: d.id, note: "Etsy listing fee" });
    console.log(`    ✓ published (Printify product ${d.printify.productId})\n`);
  } catch (err) {
    d.history.push({ at: new Date().toISOString(), event: "publish_error", error: String(err.message).slice(0, 300) });
    writeDesign(d);
    console.log(`    ✗ ${err.message}\n`);
  }
}

if (live) {
  console.log("Reminder: in Etsy, make sure Printify is set as the production partner on these listings,");
  console.log("and set the processing time and shipping profile. Check one listing by eye after the first run.");
} else {
  console.log("Nothing was changed. Add --live to publish for real.");
}
