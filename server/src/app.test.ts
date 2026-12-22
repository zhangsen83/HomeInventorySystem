import { describe, it, expect } from 'vitest';
import request from 'supertest';
import { app } from './app.js';

describe('API security', () => {
  it('health check works', async () => {
    expect((await request(app).get('/health')).status).toBe(200);
  });
  it('rejects scans without a token', async () => {
    expect((await request(app).post('/receipts/scan')).status).toBe(401);
  });
  it('rejects expiry matching without a token', async () => {
    expect((await request(app).post('/receipts/expiry-match')).status).toBe(401);
  });
  it('rejects recipes with a fake token', async () => {
    const r = await request(app).post('/recipes/generate').set('Authorization', 'Bearer fake');
    expect(r.status).toBe(401);
  });
});
