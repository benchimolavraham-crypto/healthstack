#!/usr/bin/env node
// Automatic safety + listing check. A passing draft moves to the approval queue.
// Usage: node scripts/check.mjs <design-id>     (or --all to check every draft)
// This catches the obvious problems only. A person/agent still has to LOOK at the art.
import fs from "node:fs";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { ROOT, parseArgs, die, findDesign, listStage, writeDesign, moveDesign, pngInfo } from "./lib.mjs";

export function loadBlocklist() {
  return fs.readFileSync(path.join(ROOT, "rules", "blocklist.txt"), "utf8")
    .split(/\r?\n/).map((l) => l.trim().toLowerCase()).filter((l) => l && !l.startsWith("#"));
}

export function checkDesign(d, blocklist = loadBlocklist()) {
  const problems = [], warnings = [];
  const haystack = [d.title, d.description, d.printText, d.imagePrompt, ...(d.tags || [])].join(" \n ").toLowerCase();
  for (const term of blocklist) {
    const re = new RegExp(`(^|[^a-z0-9])${term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}([^a-z0-9]|$)`, "i");
    if (re.test(haystack)) problems.push(`blocked term: "${term}" (see rules/CONTENT_RULES.md)`);
  }
  if (!d.title || d.title.length > 140) problems.push(`title must be 1–140 characters (is ${d.title?.length || 0})`);
  if ((d.tags || []).length > 13) problems.push(`Etsy allows 13 tags max (has ${d.tags.length})`);
  for (const t of d.tags || []) if (t.length > 20) problems.push(`tag over 20 characters: "${t}"`);
  if ((d.tags || []).length < 5) warnings.push("fewer than 5 tags: listings get found by tags, aim for 13");
  if (d.printText && d.printText.split(/\s+/).length > 6) warnings.push("print text over 6 words: AI images often garble long text, check spelling carefully");

  const art = path.join(d._dir, "art.png");
  if (!fs.existsSync(art)) problems.push("no artwork yet (run generate-image.mjs)");
  else {
    const info = pngInfo(art);
    if (!info) problems.push("art.png is not a valid PNG");
    else {
      if (!info.hasAlpha) problems.push("artwork has no transparent background");
      if (info.width < 3600) warnings.push(`artwork is ${info.width}×${info.height}px; Printify recommends ~4500×5400 for full-size tees. Upscale before publishing for sharp prints.`);
    }
  }
  return { passed: problems.length === 0, problems, warnings, at: new Date().toISOString() };
}

// Run as a script (not when imported by publish.mjs)
if (process.argv[1] && import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href) {
  const a = parseArgs();
  const targets = a.all ? listStage("drafts") : [findDesign(a._[0] || die("usage: check.mjs <design-id> | --all")) || die(`design not found: ${a._[0]}`)];
  const blocklist = loadBlocklist();
  let failed = 0;
  for (const d of targets) {
    const r = checkDesign(d, blocklist);
    d.check = r;
    d.history.push({ at: r.at, event: r.passed ? "check_passed" : "check_failed" });
    writeDesign(d);
    console.log(`${r.passed ? "✓" : "✗"} ${d.id}: ${d.title}`);
    for (const p of r.problems) console.log(`    ✗ ${p}`);
    for (const w of r.warnings) console.log(`    ! ${w}`);
    if (r.passed && d._stage === "drafts") {
      moveDesign(d, "queue");
      console.log("    → moved to approval queue");
    }
    if (!r.passed) failed++;
  }
  process.exit(failed ? 1 : 0);
}
