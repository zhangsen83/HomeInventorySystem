import { describe, it, expect } from 'vitest';
import { dishPhotos } from './photos.js';

const IMG = (n: string) => `https://thumb.wikimedia.org/wikipedia/commons/thumb/1/10/${n}.jpg/960px-${n}.jpg`;

// A fake Wikipedia answering a formatversion=2 query; records the URLs it was asked for.
function wiki(body: object, ok = true) {
  const asked: URL[] = [];
  const fetchImpl = (async (url: URL) => {
    asked.push(url);
    return { ok, json: async () => body };
  }) as unknown as typeof fetch;
  return { fetchImpl, asked };
}

describe('dishPhotos', () => {
  it('finds each dish photo in one request, following redirects, in order', async () => {
    const { fetchImpl, asked } = wiki({
      query: {
        normalized: [{ from: 'ayam kecap', to: 'Ayam kecap' }],
        redirects: [{ from: 'Banana fritters', to: 'Banana fritter' }],
        pages: [
          { title: 'Ayam kecap', thumbnail: { source: IMG('Ayam') } },
          { title: 'Banana fritter', thumbnail: { source: IMG('Banana') } },
          { title: 'Spinach soup' }, // article without an image
          { title: 'Made up dish', missing: true },
        ],
      },
    });
    expect(await dishPhotos(['ayam kecap', 'Banana fritters', 'Spinach soup', 'Made up dish'], fetchImpl))
      .toEqual([IMG('Ayam'), IMG('Banana'), null, null]);
    expect(asked).toHaveLength(1);
    expect(asked[0].searchParams.get('titles')).toBe('ayam kecap|Banana fritters|Spinach soup|Made up dish');
  });

  it('gives every dish null when Wikipedia says too many requests, is down, or for empty names', async () => {
    expect(await dishPhotos(['Ayam kecap', 'Nasi lemak'], wiki({}, false).fetchImpl)).toEqual([null, null]);
    const down = (async () => { throw new Error('offline'); }) as unknown as typeof fetch;
    expect(await dishPhotos(['Ayam kecap'], down)).toEqual([null]);
    const { fetchImpl, asked } = wiki({});
    expect(await dishPhotos(['  ', ''], fetchImpl)).toEqual([null, null]);
    expect(asked).toHaveLength(0); // nothing to ask, no request
  });

  it('keeps a "|" in a name from asking for extra titles', async () => {
    const { fetchImpl, asked } = wiki({ query: { pages: [] } });
    await dishPhotos(['Nasi lemak|Main Page'], fetchImpl);
    expect(asked[0].searchParams.get('titles')).toBe('Nasi lemak Main Page');
  });

  it('only accepts images from Wikimedia over https', async () => {
    const page = (source: string) => wiki({ query: { pages: [{ title: 'Ayam kecap', thumbnail: { source } }] } }).fetchImpl;
    expect(await dishPhotos(['Ayam kecap'], page('https://evil.example/x.jpg'))).toEqual([null]);
    expect(await dishPhotos(['Ayam kecap'], page('https://wikimedia.org.evil.example/x.jpg'))).toEqual([null]);
    expect(await dishPhotos(['Ayam kecap'], page('http://upload.wikimedia.org/x.jpg'))).toEqual([null]);
    expect(await dishPhotos(['Ayam kecap'], page(IMG('Ayam')))).toEqual([IMG('Ayam')]);
  });
});
