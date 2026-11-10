# Content Rules

Every agent reads this before making or approving anything. The Checker enforces it, the Boss
double-checks it, and `scripts/check.mjs` blocks the obvious cases automatically.

**Why it's strict:** Etsy and Printify both shut down whole shops and accounts after repeated
IP complaints. One sweep by a rights holder can take out every listing at once. The shop is
tied to the owner's real name, bank account and tax info. Plenty of other sellers get away with
it until they don't. We're building something we want to keep.

## Topical: YES. Trademarked: NO.

Riding a moment is the strategy. Using someone else's property is not. The trick is to joke
about the **feeling** of the moment, not the **property**.

| Moment | ✅ Do (our own take) | ❌ Don't |
|---|---|---|
| Big superhero movie coming out | "Villain era", "Henchman Local 404", two washed-up villains *we invented* in a basement | Iron Man, Doom, any Marvel/DC character, costume, logo or lookalike |
| Super Bowl / playoffs | "Here for the snacks", "Football wife, emotionally unavailable until February" | Team names, logos, player names, "Super Bowl" (trademarked) |
| A viral meme phrase | Our own twist on the format, drawn by us | The original meme photo (someone owns it), or phrases someone has trademarked |
| Holiday season | Original characters, puns, niche jokes | Grinch, Rudolph (the character), Disney anything |
| A celebrity moment | The situation without the person ("me after one pickleball game") | Their name, face or likeness |

## Never

- Characters, logos, names or recognizable lookalikes from any brand, studio, game, sports
  league, band or company. That includes "inspired by" versions where you can still tell who
  it is.
- Real people: names, faces, likenesses, quotes attributed to them.
- Copying another seller's design, layout or exact joke. Use a different joke on the same topic.
- Song lyrics, movie quotes, book quotes.
- Hate, slurs, harassment, sexual content involving anyone who looks young, and anything
  violating Etsy's prohibited-items policy.
- Health or medical claims.

## Allowed with care

- **Weed and stoner humor:** common on apparel, but most ad platforms (Etsy Ads, Meta, TikTok)
  restrict drug content. Keep these designs in their own collection and **don't run paid ads
  on them**. Check Etsy's prohibited-items policy before the first one goes live.
- **Profanity:** fine on shirts. Mark the listing so it isn't shown as a kids' product.
- **Politics:** skip it for the first 60 days. It's high-risk and splits buyers.

## Every listing must include

1. **AI disclosure** in the description, e.g. "Design created with the help of AI tools, then
   reviewed and finalized by our studio." (`publish.mjs` adds this automatically.)
2. **Printify listed as the production partner** in the Etsy listing settings. This is set once
   per shop in Etsy's production partner settings, and the Publisher reminds you.
3. **Honest photos.** Use mockups from Printify. Never show a product we don't sell.

## The test the Checker and Boss apply

Ask three questions. If any answer is "yes" or "maybe", reject it:

1. Would a fan instantly recognize a specific character, brand, team, person or logo?
2. Could the joke only work if you know a specific movie, show, game or product?
3. Does it look like another seller's existing design?

Questions 1 and 3 are the dangerous ones. Question 2 is a softer "maybe": rework it.
