import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    env: {
      SUPABASE_URL: 'https://example.supabase.co',
      SUPABASE_PUBLISHABLE_KEY: 'x'.repeat(30),
      VISION_API_KEY: 'x'.repeat(30),
      GCP_PROJECT: 'test-project',
    },
  },
});
