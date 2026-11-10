#!/usr/bin/env node
// The owner's approval step. Only this script moves designs into "approved".
// Usage:
//   node scripts/approve.mjs                       list everything waiting for approval
//   node scripts/approve.mjs yes <id> [<id>...]    approve (or "yes --all")
//   node scripts/approve.mjs no <id> [--reason "not funny"]
import path from "node:path";
import { parseArgs, die, findDesign, listStage, writeDesign, moveDesign } from "./lib.mjs";

const a = parseArgs();
const [cmd, ...ids] = a._;

if (!cmd) {
  const q = listStage("queue");
  if (!q.length) { console.log("Queue is empty. Nothing waiting for approval."); process.exit(0); }
  console.log(`${q.length} design(s) waiting for approval:\n`);
  for (const d of q) {
    console.log(`• ${d.id}  [${d.dept}]`);
    console.log(`    ${d.title}`);
    if (d.printText) console.log(`    Print text: "${d.printText}"`);
    console.log(`    Art: ${path.join(d._dir, "art.png")}`);
    for (const w of d.check?.warnings || []) console.log(`    ! ${w}`);
  }
  console.log("\nApprove: node scripts/approve.mjs yes <id> ...   Reject: node scripts/approve.mjs no <id> --reason \"...\"");
  process.exit(0);
}

if (!["yes", "no"].includes(cmd)) die('first word must be "yes" or "no"');
const targets = a.all && cmd === "yes" ? listStage("queue") : ids.map((id) => findDesign(id) || die(`design not found: ${id}`));
if (!targets.length) die("no design ids given");

for (const d of targets) {
  if (d._stage !== "queue") { console.log(`- skip ${d.id}: it's in "${d._stage}", not the queue`); continue; }
  if (cmd === "yes" && !d.check?.passed) { console.log(`- skip ${d.id}: it hasn't passed check.mjs`); continue; }
  d.history.push({ at: new Date().toISOString(), event: cmd === "yes" ? "approved" : "rejected", reason: a.reason || undefined });
  if (cmd === "no") d.rejectReason = a.reason || "";
  writeDesign(d);
  moveDesign(d, cmd === "yes" ? "approved" : "rejected");
  console.log(`${cmd === "yes" ? "✓ approved" : "✗ rejected"}: ${d.id}`);
}
