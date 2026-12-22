import { describe, it, expect } from 'vitest';
import { createClient } from '@supabase/supabase-js';

const { TEST_SUPABASE_URL, TEST_SUPABASE_ANON_KEY, TEST_EMAIL, TEST_PASSWORD } = process.env;

describe.skipIf(!TEST_SUPABASE_URL)('receipt to waste flow', () => {
  it('logs RM 13.00 when 2 x RM 6.50 milk is discarded', async () => {
    const sb = createClient(TEST_SUPABASE_URL!, TEST_SUPABASE_ANON_KEY!);
    await sb.auth.signInWithPassword({ email: TEST_EMAIL!, password: TEST_PASSWORD! });

    const { data: receiptId, error } = await sb.rpc('confirm_receipt', {
      p_store: 'Test Mart', p_purchase_date: null,
      p_items: [{ name: 'Milk 1L', quantity: 2, unit_price: 6.5, category: 'dairy' }],
    });
    expect(error).toBeNull();

    const { data: item } = await sb.from('inventory_items')
      .select().eq('receipt_id', receiptId).single();
    expect(item.status).toBe('active');

    await sb.rpc('resolve_item', { p_item_id: item.id, p_action: 'discarded', p_qty: 2 });
    const { data: log } = await sb.from('waste_logs').select().eq('item_id', item.id).single();
    expect(Number(log.loss_amount)).toBe(13);
  });
});
