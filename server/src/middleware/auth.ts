import type { RequestHandler } from 'express';
import type { SupabaseClient } from '@supabase/supabase-js';
import { supabaseAuth, supabaseForUser } from '../services/supabase.js';

declare global {
  namespace Express { interface Request { userId?: string; db?: SupabaseClient } }
}

export const requireAuth: RequestHandler = async (req, res, next) => {
  const token = req.headers.authorization?.match(/^Bearer (.+)$/)?.[1];
  if (!token) { res.status(401).json({ error: 'Not signed in' }); return; }

  const { data, error } = await supabaseAuth.auth.getUser(token);
  if (error || !data.user) { res.status(401).json({ error: 'Session expired, sign in again' }); return; }

  req.userId = data.user.id;
  req.db = supabaseForUser(token);
  next();
};
