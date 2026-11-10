# Setup Checklist

Work top to bottom. Check items off as you go. The owner's accounts are the owner's: agents
never create accounts or enter payment details.

## Part 1: Accounts (owner, about 1 hour)

- [ ] **Etsy seller account.** Shop name = the brand name. Turn on two-factor login.
- [ ] **Printify account** → *Manage my stores* → connect the Etsy shop.
- [ ] In Etsy, add **Printify as a production partner** (Shop Manager → Settings → Production
      partners). Every listing must name it.
- [ ] **Printify personal access token**: My Profile → Connections → generate a token with
      products, uploads, shops and catalog access. Save it in a password manager.
- [ ] **OpenAI API account** (for images): add $20 credit and set a **monthly usage limit**
      (Settings → Limits).
- [ ] **Anthropic API account** (for the agents): add credit and set a **monthly spend limit**
      in the Console. Use an API key, not a Claude Pro/Max login.
- [ ] Optional: **eRank** basic plan for keyword research.

## Part 2: Configure the factory (owner + Claude, about 30 minutes)

```bash
cd ai-factory
cp config.example.json config.json
cp .env.example .env          # paste PRINTIFY_TOKEN and OPENAI_API_KEY
```

- [ ] Set `brandName` in `config.json`.
- [ ] `node scripts/printify-catalog.mjs shops` → copy the Etsy shop's ID into `printify.shopId`.
- [ ] `node scripts/printify-catalog.mjs search "bella"` (or "comfort colors", "gildan") → pick
      a soft unisex tee → `printify.blueprintId`.
- [ ] `node scripts/printify-catalog.mjs providers <blueprintId>` → pick a US provider with good
      reviews → `printify.printProviderId`.
- [ ] `node scripts/printify-catalog.mjs variants <blueprintId> <providerId>` → confirm the
      colors and sizes in `config.json` exist, and note the print-area size.
- [ ] Set `departments.shirts.startDate` to today.

## Part 3: First test run (do this BEFORE any automation)

- [ ] Make one design by hand: `new-design` → `generate-image` → `check` → `approve yes`.
- [ ] `node scripts/publish.mjs` (dry run). Read the output.
- [ ] `node scripts/publish.mjs --live --limit 1`.
- [ ] Open the listing on Etsy and check the title, tags, photos, price, shipping, AI note and
      production partner.
- [ ] **Order one shirt yourself.** Check print quality and delivery time before scaling up.

## Part 4: Known gap: print resolution

AI image models output about 1024×1536 pixels. Printify recommends about 4500×5400 for a
full-size tee print, so un-upscaled art can print soft. Options, cheapest first:
1. Keep designs smaller on the shirt (lower `placement.scale`). Bold flat art upscales well.
2. Run art through an AI upscaler (Upscayl is free on a desktop; paid APIs exist) before `check`.
3. We add an upscale step to the scripts once the first test print shows whether it's needed.

## Part 5: Put it in the cloud with StarNet (after Part 3 works)

- [ ] Rent the server: Oracle Always Free (Pay As You Go + $1 budget alert) or Contabo (~$7/mo).
      At least 2 GB RAM; 4 GB+ preferred.
- [ ] Lock it down: create a non-admin user, install Tailscale, close public SSH, firewall
      everything else. Never open StarNet's port (8787) to the internet.
- [ ] Install Node 22 and build tools (`build-essential`, `python3`, needed for `node-pty`).
- [ ] Clone StarNet at the **`v0.15.0` tag** (not main), after reviewing what changed since
      0.13.3. Run `node sidecar/index.js` as a background service. No auto-updates.
- [ ] Copy this `ai-factory` folder to the server. Point StarNet's agents at the playbooks:
      Boss = `boss/BOSS.md` (Fable 5.2), department leads = the playbooks (Sonnet 5.5),
      workers = Haiku 5.5. Keep **approval mode on**.
- [ ] **Computer access:** `ssh -L 8787:127.0.0.1:8787 you@<server-tailscale-name>`, then open
      http://localhost:8787. (StarNet only answers to "localhost", so this tunnel is the
      supported way in.)
- [ ] **Phone access:** run StarNet's relay (`relay/`) on the same server, put it behind
      `tailscale serve` for HTTPS, and set `STARNET_REMOTE_RELAY` to that address. Phone needs
      the Tailscale app on.
- [ ] Back up `designs/` and `ledger/` off the server weekly.

## Part 6: Weekly rhythm (once running)

- **Overnight:** agents fill `designs/queue/`.
- **Morning (10–15 min, phone):** approve or reject the batch.
- **After approving:** `publish.mjs --live` (the Boss can run this once you've approved).
- **Monday:** Boss sends the 5-line report and the scoreboard.
- **Day 60:** keep or kill each department.
