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

- Every pick needs a **link (https only)**, a **title** and a **why** sentence. Rating 1–5 is optional.
- Categories are a fixed list: Movie, TV Show, Book, Article, Music, Podcast, Video, Place, Food, Product, App / Game, Other. Each has its own detail fields (see `CATS` in `index.html`).
- Category is guessed instantly from the link/title, then AI fills details. AI-filled details are marked ✨ and stay editable.
- When a pasted link has tracking tags (utm_*, fbclid, YouTube/Spotify `si`, Amazon `ref`…) or is a redirect wrapper (google.com/url, l.facebook.com), the form warns and offers "Remove tracking" (`cleanLink` in `index.html`). It warns, never strips silently.
- Reactions: 👍 like, ✅ "I tried it", 💬 comments.
- Everyone edits/deletes only their own posts and comments; the owner can delete anything.
- Profiles: `#u-<user id>` shows a person's page (name, stats, tabs for Picks / Tried / Liked / Comments). Anyone can view; people can change only their own display name (`supabase/002_profile_names.sql`).
- Home page has an intro ("things that expand how we think") with sign-in, **Join the WhatsApp group** (`WHATSAPP_URL` in `index.html`) and Copy group link. Signed-in members can hide it; the footer's "About this group" brings it back.
- Every post has a **share** button: on phones it opens the system share sheet (WhatsApp etc.); otherwise a panel with WhatsApp (`wa.me`), Telegram, email, copy link. The message is title, “why” – poster, original link, and the post's own page `#p-<id>`.
- Every post card has a square thumbnail on the left: `details.thumb` (the page's preview image, returned by auto-fill as `link.image`), else the YouTube thumbnail worked out from the link, else a placeholder with the category's line icon (`CAT_ICONS`) in the category colour. The share form previews it and lets you remove it.
- `#p-<id>` shows a single post with comments open; the time on each card links there.
- Link previews: Open Graph tags in `index.html` point to `og.png` (made from `tools/og-image.html`). Hash links share one preview, because the hash never reaches the server.
- First sign-in (profile younger than 3 days, not yet seen on this device) shows a welcome dialog: the group's three ideas, a display-name box, and "Share something" / "Start reading".
- Category order puts the group's main formats first: Article, Video, Podcast, Book, then the rest.
- Browsing should be open to anyone with the link; posting/reacting requires Google sign-in (Stage 2).
- Filters: category, poster, rating, tried/not tried, genre, language, length, city, price, platform; filters appear only when they apply.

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
