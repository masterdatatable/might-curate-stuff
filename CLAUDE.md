# might curate stuff idk

A small website where a group of friends share recommendations (movies, shows, books, articles, music, podcasts, videos, places, food, products, apps/games) and react to each other's picks.

The owner is a beginner programmer. Explain changes in plain language, ask before big decisions, and keep things simple.

## Current state

- **Stage 1 (done):** `index.html` is a single self-contained page. Posts live in the browser's `localStorage` (key `friendpicks.stage1.v1`). Pretend friends (Priya, Alex, Sam, Jordan) and a "Viewing as" switcher simulate other people.
- **Stage 2 (in progress):** host on GitHub Pages, shared database + "Sign in with Google" via Supabase, a server function that reads links (e.g. YouTube title/channel) and calls Claude Haiku for auto-fill. Then remove the pretend friends.

## Product rules (agreed with the owner)

- Every pick needs a **link (https only)**, a **title** and a **why** sentence. Rating 1–5 is optional.
- Categories are a fixed list: Movie, TV Show, Book, Article, Music, Podcast, Video, Place, Food, Product, App / Game, Other. Each has its own detail fields (see `CATS` in `index.html`).
- Category is guessed instantly from the link/title, then AI fills details. AI-filled details are marked ✨ and stay editable.
- Reactions: 👍 like, ✅ "I tried it", 💬 comments.
- Everyone edits/deletes only their own posts and comments; the owner can delete anything.
- Browsing should be open to anyone with the link; posting/reacting requires Google sign-in (Stage 2).
- Filters: category, poster, rating, tried/not tried, genre, language, length, city, price, platform; filters appear only when they apply.

## Design

Single dark look matching the owner's reference image: near-black background, olive green header band (`#363D27`), white condensed uppercase headings (Anton), black boxes with white serif labels (Playfair Display), pale lavender accent (`#C8CCEA`). Colours are CSS tokens in `:root` — change them there, not inline.

## Safety

- Never commit secrets. The Supabase **anon/public** key may live in the page; the **service role** key and the **Anthropic API key** must only ever be stored as Supabase secrets.
- Values from posts are user input: render with `textContent`, only link out to `https://` URLs.

## Skills in this repo

`/grill-me` (sharpen an idea through questions), `/prototype` (throwaway prototypes), `/teach` (lessons). From mattpocock/skills, MIT licensed — see `.claude/skills/LICENSE-mattpocock-skills`.
