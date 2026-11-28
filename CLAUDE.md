# might curate stuff idk

A small website for a WhatsApp group that shares interesting posts, video essays and articles that expand how we think. Members don't have to agree with what's shared; the idea is that there's always something interesting to read when you have time. Other kinds of recommendations (books, films, music, places…) are welcome too.

UI wording: shared items are **posts** ("share something", "why is it worth someone's time?"). The database table is still called `picks`.

The owner is a beginner programmer. Explain changes in plain language, ask before big decisions, and keep things simple.

## Current state

- **Stage 1 (done):** a demo with browser-only storage and pretend friends. It lives on as a Claude artifact; the repo no longer contains it.
- **Stage 2 (in progress):** `index.html` is served by GitHub Pages and talks to Supabase (project `jodcqwodzcccqiosxupg`) through supabase-js from jsDelivr.
  - `supabase/schema.sql`: tables `profiles`, `picks`, `reactions`, `comments` plus row-level security. The first person to sign in becomes the owner (`profiles.is_owner`). The owner runs this file in the Supabase SQL editor; this session cannot run SQL.
  - Sign-in: Google through Supabase Auth.
  - `supabase/functions/autofill/index.ts`: an Edge Function that reads a link (YouTube/Vimeo oEmbed, otherwise page meta tags and a word count) and asks Claude Haiku (`claude-haiku-5-5`) for the category and details. It needs the `ANTHROPIC_API_KEY` secret. The owner deploys it from the dashboard editor.

## Product rules (agreed with the owner)

**Posts**
- Every post needs a **title** and a **why** sentence, and a **link (https only)**, except movies and TV shows, where the link is optional (`LINK_OPTIONAL`; database rule `picks_url_required` in `004_optional_links.sql`). For those, auto-fill first asks the function for Wikidata matches (`mode: "search"`); if more than one, the form shows a "Which one did you mean?" list, and the pick fills details from that film's Wikipedia page, which also becomes the link (with its poster as thumbnail). Rating 1–5 and a "something to think about" question (`picks.question`) are optional.
- Categories are a fixed list (see `CATS` in `index.html`), with Article, Video, Podcast and Book first. Each has its own detail fields.
- Category is guessed instantly from the link/title, then AI fills details. AI-filled details are marked ✨ and stay editable.
- Pasted links with tracking tags or redirect wrappers get a warning and a "Remove tracking" button (`cleanLink`). Never strip silently.
- Pasting a link that's already been shared shows "Already shared by … · View it" (`checkDuplicate`); it doesn't block.
- Films and shows: auto-fill also returns `links` (Wikipedia, IMDb from Wikidata P345, Letterboxd from P6127) and, if the `OMDB_API_KEY` secret is set, `ratings` (IMDb, Rotten Tomatoes, Metacritic) plus an `on` date. They're stored in `details.links` / `details.ratings` (checked by `cleanExt`) and shown under the details as a snapshot ("ratings as of …"). For films, the title and thumbnail link to Letterboxd when known (`titleHref`), and picking from the which-one list stores the Letterboxd page as the post's link (details and poster are still read from Wikipedia). Letterboxd ratings are deliberately not fetched: there's no public API and their terms don't allow scraping.
- Square thumbnail on every card: `details.thumb` (auto-fill's `link.image`), else the YouTube thumbnail, else the category's line icon (`CAT_ICONS`).

**Reactions and conversation**
- ♥ love (stored as reaction kind `like`), ✅ tried, 💬 comments, 🔖 save (private, `saves` table), ↗ share.
- Comments support one level of replies (`parent_id`), editing your own (`edited_at`), and @mentions by display name.
- 🔔 notifications (`notifications` table, created only by database triggers): comments, replies, mentions, loves, tried, new member joined (owner), you're approved. `#activity` lists them and marks them read.

**Finding things**
- "Got time?" chips (5 / 15 / 30 min / longer) filter by length; 🎲 Surprise me opens a random post you haven't tried.
- "✦ N new since your last visit" (per device, `mcs.lastSeen.<user>` in localStorage) and a "new" badge on cards.
- Collections (`collections`, `collection_items`): any member makes them from a post's ⋯ menu; `#c-<id>` shows one; listed on home and on profiles.
- Filters: category, poster, rating, tried/not tried, genre, language, length, city, price, platform; filters appear only when they apply.

**People**
- Profiles at `#u-<id>`: name, stats, tabs for Posts / Tried / Loved / Comments / Collections, and Saved (only on your own profile). People change only their own name.
- No member approval: anyone who signs in with Google can post, react and comment straight away (the owner said they don't need approval). The database still has `profiles.approved` and `site_settings.require_approval` (false); setting it to true in the SQL editor would switch approval back on, but the owner tools no longer show approve buttons. The owner gets a 🔔 "joined the group" notification for each new member.
- Delete my account (non-owners) on your own profile, via the `delete_my_account()` database function.
- Everyone edits/deletes only their own posts and comments; the owner can delete anything and hide posts (`picks.hidden`).

**Weekly top**
- Score = ♥ 1 + ✅ tried 2 + 💬 comment 2, counting only other people's reactions (`scoreOf`). "This week's top" (the 3 posts shared in the last 7 days with score > 0) sits on the home page with **Share to WhatsApp** and **Copy message** (`weekTopText`: 🥇🥈🥉, score, post links). The owner's weekly roundup is also ordered by score.
- There's no stats page; the owner asked for it to be removed.

**Owner tools** (`#owner`, footer link for the owner): members list, a weekly roundup (copy or open in WhatsApp), hidden posts, and a JSON backup download.

**Getting the word out**
- The owner's Instagram (`INSTAGRAM_URL`, https://www.instagram.com/bodisaiteja/) is linked in the footer ("made by @bodisaiteja on instagram") and as a button on the owner's profile.
- Home intro with sign-in, Join the WhatsApp group (`WHATSAPP_URL`) and Copy group link; members can hide it, and the footer's "About this group" brings it back.
- First sign-in shows a welcome dialog: the group's three ideas, a display-name box, and "Share something" / "Start reading".
- Every post has a share button (system share sheet on phones; otherwise WhatsApp / Telegram / email / copy link). Post pages are `#p-<id>`.
- Link previews: Open Graph tags point to `og.png` (from `tools/og-image.html`).
- Installable app: `manifest.webmanifest` + `icons/` (from `tools/icon.html`). On Android the installed app appears in the share sheet (`share_target` → `?share_url=…`), which opens the share form.

**Database migrations** (the owner runs each once in the Supabase SQL editor): `schema.sql`, `002_profile_names.sql`, `003_more_features.sql`, `004_optional_links.sql`. The site checks for 003's tables and quietly turns those features off if they're missing.

**Keep-awake**: `.github/workflows/keep-awake.yml` reads one post every two days so Supabase doesn't pause the free project.

## "What's new" guide (update it with every change)

- `#updates` ("What's new", footer link) is a plain summary of what people can do on the site, grouped by topic (`GUIDE` in `index.html`). The owner asked for **no version numbers or dates** on it.
- **Whenever a change adds, removes or changes something members can do, update `GUIDE` and bump `GUIDE_VERSION`** (a hidden counter). That makes the ✦ appear next to the footer link until each person opens the page (`mcs.updatesSeen` in localStorage). Fixes that change nothing visible don't need an update.

## Design

Single dark look matching the owner's reference image: near-black background, olive green header band (`#363D27`), black boxes with white serif labels (Playfair Display italic), pale lavender accent (`#C8CCEA`).

- **Everything displays in lowercase** (`text-transform: lowercase` on body, buttons, selects, placeholders). Text is stored as typed; inputs show what people type. Never add uppercase styling.
- Headings and the site name use **Bricolage Grotesque** (heavy weights, slightly tight letter-spacing); body text uses Inter.
- Colours are CSS tokens in `:root`. Change them there, not inline.

## Safety

- Never commit secrets. The Supabase **anon/public** key may live in the page; the **service role** key and the **Anthropic API key** must only ever be stored as Supabase secrets.
- Values from posts are user input: render with `textContent`, only link out to `https://` URLs.

## Skills in this repo

`/grill-me` (sharpen an idea through questions), `/prototype` (throwaway prototypes), `/teach` (lessons). From mattpocock/skills, MIT licensed — see `.claude/skills/LICENSE-mattpocock-skills`.
