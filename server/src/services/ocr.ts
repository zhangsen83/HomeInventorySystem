import { env } from '../config.js';
import { AppError } from '../errors.js';

export async function extractText(image: Buffer): Promise<string> {
  const res = await fetch('https://vision.googleapis.com/v1/images:annotate', {
    method: 'POST',
    // Key in a header, not the URL, so it never appears in proxy logs
    headers: { 'Content-Type': 'application/json', 'X-Goog-Api-Key': env.VISION_API_KEY },
    body: JSON.stringify({
      requests: [{
        image: { content: image.toString('base64') },
        features: [{ type: 'DOCUMENT_TEXT_DETECTION' }],   // best for dense receipts
        imageContext: { languageHints: ['en', 'ms'] },
      }],
    }),
    signal: AbortSignal.timeout(10_000),
  });
  const data: any = await res.json();
  const r = data.responses?.[0];
  if (!res.ok || r?.error) {
    console.error('Vision error:', (data.error ?? r?.error)?.message);   // Google's reason, kept out of the client response
    throw new AppError(502, 'Text recognition failed');
  }
  return r?.fullTextAnnotation?.text ?? '';
}
