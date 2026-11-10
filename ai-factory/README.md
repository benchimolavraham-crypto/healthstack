# AI Factory

A small "company" of AI agents that comes up with print-on-demand products (shirts first),
makes the artwork, checks it, and, after the owner approves, publishes it through Printify to
Etsy and other shops. Printify prints and ships every order.

This folder is the framework: the written rules every agent follows, the org chart, and the
small scripts that do the mechanical work (image generation, safety check, publishing,
scoreboard). It is built to run inside StarNet, but every script also runs on its own from a
terminal.

## How it works (plain English)

```
 Scout ──► Maker ──► Checker ──► Department Lead ──► Boss review ──► YOU approve ──► Publisher ──► Etsy / Printify
   ▲                                                                                              │
   └────────────────────────────── Analyst (what sold, what didn't) ◄─────────────────────────────┘
```

1. **Scouts** look for topical moments and niches people are already searching for.
2. **Makers** turn each idea into a design brief, then generate the artwork.
3. **The Checker** (cheap and fast) rejects anything with trademarked names, characters or
   logos, real people, or broken artwork.
4. **The Department Lead** picks the best of the batch and writes the title, tags and description.
5. **The Boss** does the final quality read on everything that is about to go public.
6. **You** approve or reject in batches, from your phone. Nothing goes public without this step.
7. **The Publisher script** pushes approved designs to Printify, and Printify publishes to Etsy.
8. **The Analyst** updates the scoreboard weekly, and the Boss shifts effort toward what sells.

## What's in here

| Path | What it is |
|---|---|
| `ORG_CHART.md` | Who does what, which AI model each role uses, and what it costs |
| `boss/BOSS.md` | Instructions for the head agent (the only one you talk to) |
| `departments/shirts/PLAYBOOK.md` | Department 1: funny original shirts |
| `departments/gifts/PLAYBOOK.md` | Department 2: personalized gifts |
| `rules/CONTENT_RULES.md` | What we will and won't publish, and why |
| `rules/blocklist.txt` | Trademarked names the safety check rejects automatically |
| `scripts/` | The tools: `new-design`, `generate-image`, `check`, `approve`, `publish`, `scoreboard`, `printify-catalog` |
| `SETUP.md` | Step-by-step checklist: accounts, keys, server |
| `config.example.json` | Prices, products and budget caps (copy to `config.json`) |

## The design queue

Every design is one folder that moves through stages:

```
designs/
  ideas/       Scout output: one-line concepts
  drafts/      Being made (artwork generated, not yet checked)
  queue/       Made + checked, waiting for your approval
  approved/    You said yes; the Publisher picks these up
  published/   Live; includes the Printify product ID
  rejected/    You said no (kept so the agents learn what you don't like)
```

Each design folder holds `design.json` (title, tags, description, prompt, product) and
`art.png` (the print file).

## Safety rails built into the scripts

- **The Publisher won't run without your approval.** It only reads `designs/approved/`, and
  only you (through `approve`) move things there.
- **Dry run by default.** `publish` prints what it would do unless you pass `--live`.
- **The safety check runs twice**, once when a design enters the queue and again right before
  publishing. A blocklist hit stops it.
- **Budget caps.** Each department has a monthly cap in `config.json`. The scripts refuse to
  generate images past the cap.
- **AI disclosure and production partner** are added to every listing automatically.

## Quick start

See `SETUP.md`. The short version:

```bash
cd ai-factory
cp config.example.json config.json         # set your prices and caps
cp .env.example .env                        # paste your keys (never commit this file)
node scripts/new-design.mjs --dept shirts --title "..." --prompt "..."
node scripts/generate-image.mjs <design-id>
node scripts/check.mjs <design-id>
node scripts/approve.mjs                    # review the queue
node scripts/publish.mjs                    # dry run
node scripts/publish.mjs --live             # actually publish
node scripts/scoreboard.mjs                 # money in vs. money out
```
