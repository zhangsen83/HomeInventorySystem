import { rateLimit } from 'express-rate-limit';

export const perUser = (limit: number) => rateLimit({
  windowMs: 15 * 60 * 1000,
  limit,
  keyGenerator: (req) => req.userId!,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  message: { error: 'Too many requests. Try again in a few minutes.' },
});
