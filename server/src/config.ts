import { z } from 'zod';

const Env = z.object({
  PORT: z.coerce.number().default(3000),
  SUPABASE_URL: z.url(),
  SUPABASE_PUBLISHABLE_KEY: z.string().min(20),
  VISION_API_KEY: z.string().min(20),
  GCP_PROJECT: z.string().min(1),                       // Vertex AI bills this project; credentials come from GOOGLE_APPLICATION_CREDENTIALS
  GCP_LOCATION: z.string().default('global'),
  GEMINI_PARSE_MODEL: z.string().default('gemini-3.1-flash-lite'),
  GEMINI_RECIPE_MODEL: z.string().default('gemini-3.5-flash'),
});

export const env = Env.parse(process.env);
