import { describe, it, expect, vi, beforeEach } from 'vitest';
import express from 'express';
import request from 'supertest';

const ocr = vi.fn();
const parse = vi.fn();
vi.mock('../services/preprocess.js', () => ({ preprocess: async (b: Buffer) => b }));
vi.mock('../services/ocr.js', () => ({ extractText: (...a: unknown[]) => ocr(...a) }));
vi.mock('../services/gemini.js', () => ({ parseReceipt: (...a: unknown[]) => parse(...a) }));
vi.mock('../services/expiry.js', () => ({ matchExpiry: vi.fn() }));

const { receipts } = await import('./receipts.js');
const { errorHandler } = await import('../errors.js');
const app = express().use('/receipts', receipts).use(errorHandler);

const RECEIPT = { store_name: 'Lotus', purchase_date: null, items: [{ name: 'Milk' }] };
const scan = (stream: boolean) => {
  const r = request(app).post('/receipts/scan').attach('image', Buffer.from('jpeg'), { filename: 'r.jpg', contentType: 'image/jpeg' });
  return stream ? r.set('Accept', 'application/x-ndjson') : r;
};
const lines = (text: string) => text.trim().split('\n').map((l) => JSON.parse(l));

describe('POST /receipts/scan', () => {
  beforeEach(() => {
    ocr.mockReset().mockResolvedValue('LOTUS MILK 1L 6.95 TOTAL 6.95 THANK YOU');
    parse.mockReset().mockResolvedValue(RECEIPT);
  });

  it('reports each step as it finishes, then the receipt', async () => {
    const r = await scan(true);
    expect(r.headers['content-type']).toContain('application/x-ndjson');
    const out = lines(r.text);
    expect(out.slice(0, 3)).toEqual([{ step: 'received' }, { step: 'text' }, { step: 'items' }]);
    expect(out[3].done.items).toEqual(RECEIPT.items);
  });

  it('says which step failed: too little text is the text step, and unreadable', async () => {
    ocr.mockResolvedValue('blur');
    const out = lines((await scan(true)).text);
    expect(out).toEqual([
      { step: 'received' },
      { failed: 'text', error: 'Could not read the receipt. Retake the photo in better light.', unreadable: true },
    ]);
  });

  it('a photo with no receipt in it fails the items step as unreadable, so the app offers Retake', async () => {
    const { AppError } = await import('../errors.js');
    parse.mockRejectedValue(new AppError(422, "We couldn't find a receipt in this photo."));
    const out = lines((await scan(true)).text);
    expect(out.at(-1)).toEqual({ failed: 'items', error: "We couldn't find a receipt in this photo.", unreadable: true });
  });

  it('a crash while finding items fails the items step with a plain message', async () => {
    parse.mockRejectedValue(new Error('EACCES gcp-key.json'));
    const out = lines((await scan(true)).text);
    expect(out.at(-1)).toEqual({ failed: 'items', error: 'Something went wrong. Please try again.', unreadable: false });
  });

  it('older app builds still get one JSON answer', async () => {
    const r = await scan(false);
    expect(r.status).toBe(200);
    expect(r.body.items).toEqual(RECEIPT.items);
  });
});
