# Department 1: Funny Original Shirts

**Goal:** find shirts that sell, then make more like them.
**Budget cap:** see `config.json` → `departments.shirts.monthlyCapUsd`.
**Day-60 rule:** if it hasn't beaten its costs by day 60, the Boss recommends kill.

## Scout (Haiku 5.5): find opportunities

Each week, produce 50 one-line concepts in `designs/ideas/shirts-YYYY-MM-DD.md`. Mix:

- **40% niche identity jokes**: a specific group plus a joke only they get. ("Nurse",
  "landlord", "dog mom", "night-shift", "NYC commuter", "pickleball", "fantasy football loser".)
- **30% topical**: what's happening in the next 2–6 weeks (a big movie, a holiday, a season, a
  viral moment). Joke about the feeling, never the property. Read `rules/CONTENT_RULES.md` first.
- **20% recurring characters**: new situations for our own characters (see below).
- **10% wild cards.**

**Allowed research sources:** Google Trends, general web search and news, Reddit threads about
a niche (read only), Etsy's public search page viewed normally (just to see what *kinds* of
things exist, never to copy), and keyword tools the owner subscribes to (eRank, EverBee).
**Not allowed:** automated scraping of Etsy or competitor shops, or copying any design or joke.

For each concept: `niche | joke in one line | why now | which character, if any`.

## Maker (Haiku 5.5): brief, then artwork

For each concept the Lead picks, create the design:

```bash
node scripts/new-design.mjs --dept shirts --title "..." --prompt "..." --tags "a,b,c"
node scripts/generate-image.mjs <id>
```

**Image prompt rules:**
- Bold, simple, readable from across a room. Few colors. Thick outlines.
- Transparent background. Centered. No mockup, no shirt, no person wearing it.
- Keep text short (under 6 words). AI image models garble long text, so if the joke needs more,
  make it a picture-only joke.
- State the style explicitly: "vintage 70s retro sticker style", "hand-drawn ink cartoon",
  "bold flat vector, screen-print style, 3 colors".
- Never name a real brand, character, artist or person in the prompt.

## Checker (Haiku 5.5): safety and quality

Run `node scripts/check.mjs <id>`. Then look at the image and reject if:
- It fails any of the three questions in `CONTENT_RULES.md`.
- Text is misspelled or garbled.
- There's a background box, cropped edges, or tiny details that won't print.

## Lead (Sonnet 5.5): pick winners, write the listing

From each batch, pick the best ~40%. For each one write:
- **Title** (under 140 characters): the main search phrase first. Example: "Night Shift Nurse
  Shirt, Funny Coffee Nurse Tee, Gift for ICU Nurse".
- **13 tags**, each under 20 characters, as buyers would search them.
- **Description**: 2 short lines of personality, then sizing/care (filled in by the script).

Then hand the batch to the Boss.

## Analyst (Haiku 5.5): what's working

Every Monday: run `node scripts/scoreboard.mjs`, then write 5 bullets to the Boss:
- Which designs got views, favorites and sales (from Etsy stats the owner exports, or the
  Etsy dashboard).
- Which niches and styles are winning.
- Cost per published design this week.
- Recommendation: more of X, stop Y.

## Recurring original characters (starter cast; the Boss can add more)

- **Gary & Vince**: two washed-up, middle-aged supervillains of our own invention (a
  retired armored "genius inventor" and a gloomy masked "former dictator of a tiny country no
  one's heard of"). They live in a basement, smoke cigars, complain about their knees, and
  can't figure out the remote. Must not resemble any existing character's costume or colors.
  Give them their own look: a dented bucket-style helmet, a bathrobe cape, slippers.
- **The Landlord**: an exhausted pigeon in a tiny suit who owns one building in Queens.
- **Deal Raccoon**: a raccoon broker who will close on anything, including your trash.

## Product defaults

Start with one blank (a unisex soft tee) in 4–5 colors. Add hoodies and sweatshirts only for
designs that already sold as tees. Prices and the Printify product setup are in `config.json`.
