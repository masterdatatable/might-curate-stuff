// might curate stuff idk: "autofill" server function (Supabase Edge Function).
// 1. Reads the link: YouTube/Vimeo via their free oEmbed lookups, other pages via their <title>/meta tags
//    (and, for articles, a word count).
// 2. Asks Claude Haiku to pick the category and fill in the details.
// 3. Returns the page's preview picture (link.image) for the post's square thumbnail.
// Only signed-in people can call it (the function checks their login itself), so strangers can't spend your AI budget.
// Needs one secret: ANTHROPIC_API_KEY (Dashboard -> Edge Functions -> Secrets).
// Deploy with "Verify JWT" turned OFF: this project uses Supabase's newer signing keys, so the login check happens in this code instead.

import Anthropic from "npm:@anthropic-ai/sdk";

const CATEGORIES: Record<string, string> = {
  movie: "genre, runtime (minutes), language, year, director",
  tv: "genre, seasons, episodes, episodeLength (minutes), language, year, whereToWatch",
  book: "genre, author, pages, year",
  article: "genre (topic), wordCount, readingTime (minutes), source, author",
  music: "artist, genre, language, format (Album or Single)",
  podcast: "host, genre, episodeLength (minutes), language",
  place: "city, type, priceLevel",
  food: "city, type, cuisine, priceLevel",
  product: "brand, type, priceRange",
  video: "creator (channel), genre (topic), length (minutes), language",
  app: "platform, genre, pricing (Free or Paid)",
  other: "(no fields)",
};

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

function safeUrl(raw: unknown): URL | null {
  try {
    const u = new URL(String(raw));
    if (u.protocol !== "https:") return null;
    const host = u.hostname.toLowerCase();
    // Don't let the function be pointed at internal addresses.
    if (host === "localhost" || host.endsWith(".local") || host.endsWith(".internal") || /^[\d.]+$/.test(host) || host.includes(":")) return null;
    return u;
  } catch {
    return null;
  }
}

async function fetchText(url: string, maxBytes = 600_000): Promise<{ text: string; type: string } | null> {
  try {
    const res = await fetch(url, {
      signal: AbortSignal.timeout(7000),
      redirect: "follow",
      headers: { "User-Agent": "Mozilla/5.0 (compatible; MightCurateStuffBot/1.0)", "Accept-Language": "en" },
    });
    if (!res.ok || !res.body) return null;
    const reader = res.body.getReader();
    const chunks: Uint8Array[] = [];
    let total = 0;
    while (total < maxBytes) {
      const { done, value } = await reader.read();
      if (done) break;
      chunks.push(value);
      total += value.length;
    }
    reader.cancel().catch(() => {});
    const buf = new Uint8Array(total);
    let off = 0;
    for (const c of chunks) { buf.set(c.subarray(0, Math.min(c.length, total - off)), off); off += c.length; if (off >= total) break; }
    return { text: new TextDecoder().decode(buf), type: res.headers.get("content-type") || "" };
  } catch {
    return null;
  }
}

const decode = (s: string) =>
  s.replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#39;|&#x27;/g, "'").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/\s+/g, " ").trim();

function meta(html: string, key: string): string | null {
  const re = new RegExp(`<meta[^>]+(?:property|name)=["']${key}["'][^>]*>`, "i");
  const tag = html.match(re)?.[0];
  const content = tag?.match(/content=["']([^"']*)["']/i)?.[1];
  return content ? decode(content).slice(0, 400) : null;
}

async function readLink(u: URL) {
  const host = u.hostname.replace(/^www\.|^m\./, "");
  const info: Record<string, unknown> = { url: u.href, site: host };

  // YouTube / Vimeo: free oEmbed lookups give the real title and channel.
  const oembed = /(^|\.)youtube\.com$|^youtu\.be$/.test(host)
    ? `https://www.youtube.com/oembed?format=json&url=${encodeURIComponent(u.href)}`
    : /(^|\.)vimeo\.com$/.test(host) ? `https://vimeo.com/api/oembed.json?url=${encodeURIComponent(u.href)}` : null;
  if (oembed) {
    const r = await fetchText(oembed, 50_000);
    if (r) {
      try {
        const o = JSON.parse(r.text);
        info.title = o.title;
        info.channel = o.author_name;
        if (o.duration) info.lengthMinutes = Math.round(Number(o.duration) / 60);
        if (typeof o.thumbnail_url === "string" && o.thumbnail_url.startsWith("https://")) info.image = o.thumbnail_url;
      } catch { /* ignore */ }
    }
    return info;
  }

  const page = await fetchText(u.href);
  if (!page || !/html/i.test(page.type)) return info;
  const html = page.text;
  info.title = meta(html, "og:title") || decode(html.match(/<title[^>]*>([\s\S]*?)<\/title>/i)?.[1] || "").slice(0, 300) || null;
  info.siteName = meta(html, "og:site_name");
  info.description = meta(html, "og:description") || meta(html, "description");
  info.type = meta(html, "og:type");
  info.author = meta(html, "author") || meta(html, "article:author");
  // The page's preview picture (what WhatsApp shows), used as the post's thumbnail.
  const img = meta(html, "og:image:secure_url") || meta(html, "og:image") || meta(html, "twitter:image") || meta(html, "twitter:image:src");
  if (img) {
    try { const abs = new URL(img, u.href); if (abs.protocol === "https:") info.image = abs.href.slice(0, 1000); } catch { /* ignore */ }
  }
  // Rough word count of the main text (useful for articles).
  const body = (html.match(/<article[\s\S]*?<\/article>/i)?.[0] || html.match(/<body[\s\S]*<\/body>/i)?.[0] || "")
    .replace(/<(script|style|noscript|nav|header|footer|aside)[\s\S]*?<\/\1>/gi, " ")
    .replace(/<[^>]+>/g, " ");
  const words = decode(body).split(" ").filter((w) => /\w/.test(w)).length;
  if (words > 150) info.approxWordCount = words;
  return info;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "Use POST" }, 405);

  // Only signed-in people may use auto-fill (protects your AI budget).
  // We ask Supabase Auth who the caller is, which works with every kind of Supabase key.
  const auth = req.headers.get("Authorization") || "";
  const apikey = req.headers.get("apikey") || "";
  const who = auth.startsWith("Bearer ") && apikey
    ? await fetch(`${Deno.env.get("SUPABASE_URL")}/auth/v1/user`, { headers: { Authorization: auth, apikey } }).catch(() => null)
    : null;
  if (!who || !who.ok) return json({ error: "Sign in to use auto-fill." }, 401);

  let input: Record<string, unknown>;
  try { input = await req.json(); } catch { return json({ error: "Send JSON" }, 400); }
  const typedTitleRaw = String(input.title || "").trim();
  const u = input.url ? safeUrl(input.url) : null;
  if (input.url && !u) return json({ error: "The link must be a public https:// address." }, 400);
  if (!u && !typedTitleRaw) return json({ error: "Add a link or a title first." }, 400);

  const link = u ? await readLink(u) : { note: "No link was given; work from the title alone." };
  const typedTitle = String(input.title || "").slice(0, 200);
  const why = String(input.why || "").slice(0, 400);
  const guess = String(input.category || "other");

  const prompt = [
    "You fill in details for one recommendation on a small friends' recommendation website.",
    "",
    "What the server read from the link (may be partial or missing):",
    JSON.stringify(link),
    "",
    "Title typed by the poster: " + (typedTitle || "(none)"),
    "Poster's note: " + (why || "(none)"),
    "Category guessed from the link: " + guess,
    "",
    "Category ids and their detail fields:",
    ...Object.entries(CATEGORIES).map(([k, v]) => `- ${k}: ${v}`),
    "",
    "Rules:",
    "- Prefer facts from the link data; add what you reliably know about the item. Use null when unsure. Never invent numbers.",
    "- For a YouTube or Vimeo link pick 'video' unless it is clearly a music video (music) or a podcast episode (podcast); creator is the channel.",
    "- For articles, use approxWordCount for wordCount and readingTime = wordCount / 230, rounded.",
    "- genre/topic: 1 to 3 words, several separated by '/'. language: the language's English name. priceLevel/priceRange: Free, $, $$, $$$ or $$$$.",
    "- title: the item's proper title, without site names like ' - YouTube' or ' | Netflix'.",
    "",
    'Reply with only JSON: {"category": "<id>", "title": "<string>", "details": {"<field>": <value or null>}}',
  ].join("\n");

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json({ error: "Auto-fill isn't switched on yet: the ANTHROPIC_API_KEY secret is missing.", link }, 503);

  try {
    const client = new Anthropic({ apiKey });
    const res = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 2000,
      output_config: { effort: "low" },
      messages: [{ role: "user", content: prompt }],
    });
    if (res.stop_reason === "refusal") return json({ error: "Claude couldn't help with this link.", link }, 422);
    const text = res.content.map((b) => (b.type === "text" ? b.text : "")).join("");
    const start = text.indexOf("{"), end = text.lastIndexOf("}");
    const parsed = start >= 0 && end > start ? JSON.parse(text.slice(start, end + 1)) : null;
    if (!parsed || typeof parsed !== "object") return json({ error: "Auto-fill came back garbled. Try again.", link }, 502);
    return json({ ...parsed, link });
  } catch (e) {
    console.error(e);
    if (e instanceof Anthropic.RateLimitError) return json({ error: "Too many auto-fills right now. Try again in a minute.", link }, 429);
    if (e instanceof Anthropic.AuthenticationError) return json({ error: "The Anthropic API key isn't valid. Check the secret in Supabase.", link }, 503);
    return json({ error: "Auto-fill failed. Try again in a moment.", link }, 502);
  }
});
