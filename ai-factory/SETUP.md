# Setup Checklist

Work top to bottom. Check items off as you go. The owner's accounts are the owner's: agents
never create accounts or enter payment details.

## Part 1: Accounts (owner, about 1 hour, ~$105–125 up front)

Do these in order. Save every key in a password manager; never paste keys into chat.

- [x] **Etsy shop** (https://www.etsy.com/sell): published, Etsy Payments on, Etsy Plus
      ($10/mo; gives 15 listings + $5 ads credit monthly and the $29 set-up fee back after
      6 months). Set a calendar reminder at day 60 to cancel Etsy Plus if the shop is killed.
- [ ] **Printify** (https://printify.com/app/register): My stores → connect Etsy. Profile →
      Connections → generate a token (all scopes). Shown once: save it.
- [ ] In Etsy, add **Printify as a production partner** (Shop Manager → Settings → Production
      partners). Every listing must name it.
- [ ] **Vultr** (https://www.vultr.com/register/): card with the $0 deposit option, 2FA on,
      then https://my.vultr.com/settings/#settingsapi → Enable API (+ Allow All IPv4).
      Don't create a server; Claude does that with the API key.
- [ ] **Tailscale** (https://login.tailscale.com/start): install on phone and computer
      (https://tailscale.com/download), same login. Turn on MagicDNS + HTTPS at
      https://login.tailscale.com/admin/dns.
- [ ] **OpenAI** (https://platform.openai.com/signup): add $20, auto-recharge off, $30 monthly
      budget, **verify the organization** (ID check, needed for image models), create a key.
- [ ] **Anthropic** (https://console.anthropic.com): add $25, create a key. API key only,
      never a Claude Pro/Max login.

**Where keys go:** the Vultr key goes to Claude through the secure credential form (it's the
only key Claude needs, to build the server). The Printify, OpenAI and Anthropic keys are
pasted by the owner directly into the server's StarNet dashboard / `ai-factory/.env`, so they
live only on the owner's server.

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

## Part 5: The server (Vultr + StarNet), after Part 1

1. Claude creates a Vultr **Regular Cloud Compute 2 GB** server (~$10/mo; 4 GB ~$20/mo if
   needed), Ubuntu 24.04, US East, through the Vultr API with a first-boot script that
   installs Node 22, build tools, Tailscale, StarNet **v0.15.0** (git tag, not main) as a
   service, the phone relay as a service, and a firewall that only allows Tailscale traffic.
2. Owner joins the server to Tailscale once: Vultr dashboard → the server → **View Console**,
   log in as root (password shown in Vultr), run `tailscale up --ssh`, open the link it prints.
   Then `tailscale serve --bg 8799` (HTTPS for the phone relay).
3. **Computer access:** `ssh -N -L 8787:127.0.0.1:8787 starnet@station`, then open
   http://localhost:8787. StarNet only answers to "localhost", so this tunnel is the way in.
   (The service runs with `STARNET_TRUST_LOCAL_PEERS=1` so the dashboard gets its key through
   the tunnel; acceptable because the server runs nothing else.)
4. **Phone access:** with Tailscale on, open `https://station.<your-tailnet>.ts.net`, pair it
   from StarNet's Remote settings, and Add to Home Screen.
5. In StarNet: paste the Anthropic and OpenAI keys, turn **approval mode ON**, then set up the
   team per `ORG_CHART.md` (Boss = Fable 5.2, leads = Sonnet 5.5, workers = Haiku 5.5).
6. Copy `ai-factory` onto the server and fill `config.json` / `.env` (Printify token,
   OpenAI key). Back up `designs/` and `ledger/` weekly.

Not yet tested on a real server: Linux isn't an official StarNet target. If a step errors,
send Claude the error text (never keys or passwords).

## Part 6: Weekly rhythm (once running)

- **Overnight:** agents fill `designs/queue/`.
- **Morning (10–15 min, phone):** approve or reject the batch.
- **After approving:** `publish.mjs --live` (the Boss can run this once you've approved).
- **Monday:** Boss sends the 5-line report and the scoreboard.
- **Day 60:** keep or kill each department.
