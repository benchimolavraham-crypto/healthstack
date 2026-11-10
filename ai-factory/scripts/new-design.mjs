#!/usr/bin/env node
// Create a new design draft.
// Usage:
//   node scripts/new-design.mjs --dept shirts --title "Night Shift Nurse Shirt, Funny Coffee Nurse Tee" \
//     --prompt "bold retro sticker of a sleepy owl in scrubs holding a giant coffee..." \
//     --tags "nurse shirt,night shift,icu nurse gift" [--text "Powered by Coffee"] [--order 123456]
import fs from "node:fs";
import path from "node:path";
import { parseArgs, die, newId, stageDir, writeDesign, loadConfig } from "./lib.mjs";

const a = parseArgs();
const cfg = loadConfig();
if (!a.dept || !cfg.departments[a.dept]) die(`--dept must be one of: ${Object.keys(cfg.departments).join(", ")}`);
if (!a.title || a.title === true) die("--title is required");
if (!a.prompt || a.prompt === true) die("--prompt (the image prompt) is required");

const id = newId(a.title);
const dir = path.join(stageDir("drafts"), id);
fs.mkdirSync(dir, { recursive: true });

const design = {
  id,
  dept: a.dept,
  title: String(a.title).trim(),
  tags: a.tags ? String(a.tags).split(",").map((t) => t.trim()).filter(Boolean) : [],
  description: a.description ? String(a.description) : "",
  printText: a.text ? String(a.text) : "",
  imagePrompt: String(a.prompt),
  order: a.order ? String(a.order) : null,
  createdAt: new Date().toISOString(),
  history: [{ at: new Date().toISOString(), event: "created" }],
};
writeDesign({ ...design, _dir: dir });
console.log(`✓ Draft created: ${id}`);
console.log(`  Next: node scripts/generate-image.mjs ${id}`);
