import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { env } from '../config.js';

const options = { auth: { persistSession: false, autoRefreshToken: false } };
export const supabaseAuth = createClient(env.SUPABASE_URL, env.SUPABASE_PUBLISHABLE_KEY, options);

export const supabaseForUser = (token: string): SupabaseClient =>
  createClient(env.SUPABASE_URL, env.SUPABASE_PUBLISHABLE_KEY, {
    ...options,
    global: { headers: { Authorization: `Bearer ${token}` } },
  });
