import type { ErrorRequestHandler } from 'express';
import multer from 'multer';

export class AppError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

export const errorHandler: ErrorRequestHandler = (err, _req, res, _next) => {
  if (err instanceof AppError) { res.status(err.status).json({ error: err.message }); return; }
  if (err instanceof multer.MulterError) { res.status(400).json({ error: 'Image too large or invalid' }); return; }
  console.error(err);
  res.status(500).json({ error: 'Something went wrong. Please try again.' });
};

export async function retryOnce<T>(fn: () => Promise<T>): Promise<T> {
  try { return await fn(); }
  catch (e) {
    if (e instanceof AppError && e.status < 500) throw e; // don't retry user errors
    await new Promise((r) => setTimeout(r, 500));
    return fn();
  }
}
