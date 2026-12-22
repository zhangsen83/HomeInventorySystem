import express from 'express';
import helmet from 'helmet';
import { requireAuth } from './middleware/auth.js';
import { perUser } from './middleware/rateLimit.js';
import { receipts } from './routes/receipts.js';
import { recipes } from './routes/recipes.js';
import { errorHandler } from './errors.js';

export const app = express();
app.set('trust proxy', 1);                  // behind the HTTPS tunnel
app.use(helmet());
app.use(express.json({ limit: '50kb' }));

app.get('/health', (_req, res) => { res.json({ ok: true }); });
app.use('/receipts', requireAuth, perUser(20), receipts);
app.use('/recipes', requireAuth, perUser(15), recipes);
app.use((_req, res) => { res.status(404).json({ error: 'Not found' }); });
app.use(errorHandler);
