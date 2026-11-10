# Org Chart

One boss. Each department has a lead and cheap workers. You only talk to the Boss.

```
                         YOU (owner: approves anything public or anything that costs money)
                                              │
                                  BOSS: Claude Fable 5.2
                    final quality review, priorities, weekly report to you
                                              │
              ┌───────────────────────────────┴───────────────────────────────┐
     SHIRTS LEAD: Claude Sonnet 5.5                               GIFTS LEAD: Claude Sonnet 5.5
     picks winners, writes listings                               picks winners, writes listings
              │                                                               │
   ┌──────────┼───────────┬───────────┐                          ┌───────────┼───────────┐
 Scout      Maker      Checker     Analyst                      Scout      Maker      Checker
 Haiku 5.5  Haiku 5.5  Haiku 5.5   Haiku 5.5                    Haiku 5.5  Haiku 5.5  Haiku 5.5
                 │
          Image model (OpenAI gpt-image or Google Gemini image), called by script
```

The **Publisher** isn't an AI. It's `scripts/publish.mjs`, a plain program that does exactly what
it's told and nothing else. Publishing is where mistakes cost money and shops, so it shouldn't
be creative.

## Why this shape (and not a Fable in every department)

- **Haiku 5.5 is very cheap** ($0.10 per million words in, $0.50 out, roughly). Workers do the
  volume: 200 ideas, 100 briefs, 100 safety checks. Mistakes here are cheap because someone
  above checks.
- **Sonnet 5.5 leads** are good at taste and writing ($2 / $10). They pick the best 20 of 100
  and write the listing copy.
- **One Fable 5.2 boss** ($8 / $40) is the most capable model. It's used only where judgment
  matters: final review before anything goes public, and deciding where to focus next.
- A Fable per department plus a "super Fable" would roughly triple the cost without better
  output at this size. If a lead's picks are consistently bad, upgrade that one lead to
  Opus 5.5 ($4 / $20). Don't upgrade everything up front.

## Estimated cost per design

| Step | Model | Approx. cost |
|---|---|---|
| Idea + brief + safety check | Haiku 5.5 | under $0.01 |
| Pick + write listing | Sonnet 5.5 | ~$0.04 |
| Final review | Fable 5.2 | ~$0.20 |
| Artwork (about 2 attempts) | Image model, medium quality | ~$0.08 |
| Artwork (about 2 attempts) | Image model, high quality | ~$0.35 |
| **Total per published design** | | **~$0.35 to $0.60** |

At 100 designs a month that's about $35–60, plus about $20–40 for the Boss's planning and
reports. **Budget about $60–100 a month in AI**, plus $0.20 per Etsy listing.

Prices are API list prices as of Nov 2026 and change often. Check the Anthropic and OpenAI
pricing pages before trusting this table.

## Rules for every role

1. Original work only. See `rules/CONTENT_RULES.md`. No exceptions for "everyone else does it."
2. Workers never publish, never spend money, never contact anyone outside the factory.
3. Anything public or anything that costs money goes to the owner for approval.
4. Every department has a monthly budget cap (`config.json`). Hitting it stops the department
   until the owner raises it.
5. Day-60 kill rule: a department that hasn't beaten its costs by day 60 gets shut off.

## Using these models inside StarNet

Use an **Anthropic API key**. Don't sign in with a Claude Pro or Max subscription: those can't
be used in third-party agent apps. Model IDs: `claude-fable-5-2`, `claude-opus-5-5`,
`claude-sonnet-5-5`, `claude-haiku-5-5`. Set a monthly spend limit in the Anthropic Console as
a second safety net beyond StarNet's own caps.
