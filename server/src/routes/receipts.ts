import { Router } from 'express';
import multer from 'multer';
import { AppError, retryOnce } from '../errors.js';
import { preprocess } from '../services/preprocess.js';
import { extractText } from '../services/ocr.js';
import { parseReceipt } from '../services/gemini.js';
import { matchExpiry } from '../services/expiry.js';
import { z } from 'zod';

const upload = multer({
  storage: multer.memoryStorage(),                 // never written to disk
  limits: { fileSize: 8 * 1024 * 1024, files: 1 },
  fileFilter: (_req, file, cb) =>
    cb(null, ['image/jpeg', 'image/png', 'image/webp'].includes(file.mimetype)),
});

export const receipts = Router();

type Step = 'received' | 'text' | 'items';

/** Reads a receipt photo step by step; a failure carries the step it failed on. */
async function scanSteps(photo: Buffer, onStep: (s: Step) => void) {
  const ms = (a: number, b: number) => Math.round(b - a);
  let step: Step = 'received';
  try {
    const t0 = performance.now();
    const image = await preprocess(photo);
    onStep('received');
    step = 'text';
    const t1 = performance.now();
    const text = await retryOnce(() => extractText(image));
    const t2 = performance.now();
    if (text.trim().length < 20) {
      throw new AppError(422, 'Could not read the receipt. Retake the photo in better light.');
    }
    onStep('text');
    step = 'items';
    const receipt = await retryOnce(() => parseReceipt(text, image));
    const t3 = performance.now();
    onStep('items');
    return { ...receipt, timings_ms: { preprocess: ms(t0, t1), ocr: ms(t1, t2), parse: ms(t2, t3), total: ms(t0, t3) } };
  } catch (e) {
    throw Object.assign(e as object, { step });
  }
}

receipts.post('/scan', upload.single('image'), async (req, res) => {
  if (!req.file) throw new AppError(400, 'Attach a JPEG or PNG photo of the receipt');
  const log = (r: { items: unknown[]; timings_ms: object }) =>
    console.log(JSON.stringify({ event: 'scan', user: req.userId, items: r.items.length, ...r.timings_ms }));

  // Older app builds want one JSON answer; new ones ask for a line per finished step.
  if (req.get('Accept') !== 'application/x-ndjson') {
    const r = await scanSteps(req.file.buffer, () => {});
    log(r);
    res.json(r);
    return;
  }

  res.status(200).set({ 'Content-Type': 'application/x-ndjson', 'Cache-Control': 'no-cache', 'X-Accel-Buffering': 'no' });
  res.flushHeaders();
  const send = (o: object) => res.write(JSON.stringify(o) + '\n');
  try {
    const r = await scanSteps(req.file.buffer, (step) => send({ step }));
    log(r);
    send({ done: r });
  } catch (e: any) {
    if (!(e instanceof AppError)) console.error(e);
    send({
      failed: e.step ?? 'received',
      error: e instanceof AppError ? e.message : 'Something went wrong. Please try again.',
      unreadable: e instanceof AppError && e.status === 422,
    });
  }
  res.end();
});

const ExpiryBody = z.object({
  transcript: z.string().trim().min(1).max(1000),
  items: z.array(z.object({ id: z.string().min(1).max(64), name: z.string().min(1).max(120) })).min(1).max(100),
});

// Voice expiry input: the phone turns speech into text; this matches the words to receipt lines.
receipts.post('/expiry-match', async (req, res) => {
  const body = ExpiryBody.safeParse(req.body);
  if (!body.success) throw new AppError(400, 'Send what was said and the receipt items');
  const t0 = performance.now();
  // Malaysia time: before 8 am the UTC date is still yesterday.
  const today = new Date(Date.now() + 8 * 3600_000).toISOString().slice(0, 10);
  const changes = await retryOnce(() => matchExpiry(body.data.transcript, body.data.items, today));
  const total = Math.round(performance.now() - t0);
  console.log(JSON.stringify({ event: 'expiry-match', user: req.userId, changes: changes.length, total }));
  res.json({ today, changes, timings_ms: { total } });
});
