// Real photos of dishes: the main image of each dish's Wikipedia article. No key, no account, no
// cost. One request covers every dish, because Wikipedia rate-limits clients that ask often.
// A dish without an article, an image, or an answer in time gets null, so the app keeps its icon.

const API = 'https://en.wikipedia.org/w/api.php';
// Wikimedia asks every API client to say who it is.
const AGENT = 'Simpan/1.0 (home pantry app; capstone project)';

// Only Wikimedia's own image hosts (upload. or thumb.wikimedia.org) over https, never anywhere else.
function wikimediaImage(src: unknown): src is string {
  try {
    const u = new URL(String(src));
    return u.protocol === 'https:' && u.hostname.endsWith('.wikimedia.org');
  } catch {
    return false;
  }
}

/** Photo URLs for article titles like "Ayam kecap", in the same order; null where there is none. */
export async function dishPhotos(titles: string[], fetchImpl: typeof fetch = fetch): Promise<(string | null)[]> {
  // "|" separates titles in the API; Wikipedia titles never contain it.
  const asked = titles.map((t) => t.replace(/\|/g, ' ').trim().slice(0, 80));
  const wanted = [...new Set(asked.filter(Boolean))];
  if (!wanted.length) return asked.map(() => null);
  const url = new URL(API);
  for (const [k, v] of Object.entries({
    action: 'query', format: 'json', formatversion: '2', redirects: '1', titles: wanted.join('|'),
    prop: 'pageimages', piprop: 'thumbnail', pithumbsize: '800',
  })) url.searchParams.set(k, v);
  try {
    const res = await fetchImpl(url, { headers: { 'User-Agent': AGENT }, signal: AbortSignal.timeout(3000) });
    if (!res.ok) return asked.map(() => null); // 429 "too many requests" included
    const q: any = (await res.json())?.query ?? {};
    // Follow Wikipedia's spelling fixes and redirects ("banana fritters" -> "Banana fritter").
    const hop = new Map<string, string>();
    for (const m of [...(q.normalized ?? []), ...(q.redirects ?? [])]) hop.set(m.from, m.to);
    const image = new Map<string, string>();
    for (const p of q.pages ?? []) {
      if (wikimediaImage(p?.thumbnail?.source)) image.set(p.title, p.thumbnail.source);
    }
    return asked.map((t) => {
      let title = t;
      for (let i = 0; i < 3 && hop.has(title); i++) title = hop.get(title)!;
      return image.get(title) ?? null;
    });
  } catch {
    return asked.map(() => null);
  }
}
