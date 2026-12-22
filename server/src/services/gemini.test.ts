import { describe, it, expect } from 'vitest';
import { z } from 'zod';
import { cleanName, rejectNonReceipt, safeJson, tidyItems } from './gemini.js';

describe('safeJson fallback parser', () => {
  const S = z.object({ a: z.number() });
  it('parses plain JSON', () => expect(safeJson(S, '{"a":1}')).toEqual({ a: 1 }));
  it('strips code fences', () => expect(safeJson(S, '```json\n{"a":2}\n```')).toEqual({ a: 2 }));
  it('rejects the wrong shape', () => expect(() => safeJson(S, '{"a":"x"}')).toThrow());
  it('rejects empty output', () => expect(() => safeJson(S, undefined)).toThrow());
});

describe('rejectNonReceipt', () => {
  it('lets a receipt with items through', () => expect(() => rejectNonReceipt(true, 3)).not.toThrow());
  it('rejects a photo that is not a receipt, as unreadable (422)', () => {
    expect(() => rejectNonReceipt(false, 0)).toThrow(expect.objectContaining({ status: 422 }));
  });
  it('rejects a receipt with no items, even if the model invented some flag', () => {
    expect(() => rejectNonReceipt(true, 0)).toThrow(expect.objectContaining({ status: 422 }));
    expect(() => rejectNonReceipt(false, 2)).toThrow(expect.objectContaining({ status: 422 }));
  });
});

describe('tidyItems', () => {
  const item = (o: object) => ({ name: 'X', quantity: 1, unit_price: 4.9, discount: 0, line_total: 4.9,
    category: 'frozen' as const, is_food: true, ...o });
  it('merges the same product printed twice', () => {
    const r = tidyItems([item({ name: 'Lo Mai Gai' }), item({ name: 'lo mai gai ' })]);
    expect(r).toHaveLength(1);
    expect(r[0]).toMatchObject({ quantity: 2, line_total: 9.8, needs_review: false });
  });
  it('keeps shelf price and discount separate', () => {
    const [r] = tidyItems([item({ quantity: 2, unit_price: 2.5, discount: -2.5, line_total: 2.5 })]);
    expect(r).toMatchObject({ unit_price: 2.5, discount: 2.5, needs_review: false });
  });
  it('marks bags and fees as not products, but not tea bags', () => {
    const r = tidyItems([item({ name: 'Plastic Bag' }), item({ name: 'MEMBERSHIP FEE (NEW)' }),
      item({ name: 'BEG PLASTIK' }), item({ name: 'Lipton Tea Bag 25s' })]);
    expect(r.map((i) => i.is_product)).toEqual([false, false, false, true]);
  });
  it('flags a line whose printed total does not add up', () => {
    const [r] = tidyItems([item({ quantity: 0.2802, unit_price: 13.99, line_total: 3.95 })]);
    expect(r.needs_review).toBe(true);
  });
});

describe('cleanName', () => {
  it.each([
    ['Ayam Segar T/Pack', 'Ayam Segar'],
    ['Fresh Milk 1L', 'Fresh Milk'],
    ['Gardenia Bread 400g', 'Gardenia Bread'],
    ['Minced Beef 500 GM T/PACK', 'Minced Beef'],
    ['Milo 6X200ML', 'Milo'],
    ['Sugar 1kg/pkt', 'Sugar'],
    ['Eggs Grade A 30pcs (L)', 'Eggs Grade A'],
    ['Lipton Tea Bag 25s', 'Lipton Tea Bag'],
    ['Kit Kat 2F Value Pack 4x17g', 'Kit Kat 2F Value Pack'],
    ['McVities Dark Choc Digestive T/Pack (2x316g)', 'McVities Dark Choc Digestive'],
  ])('%s -> %s', (raw, clean) => expect(cleanName(raw)).toBe(clean));

  it('leaves names without pack or size text alone', () => {
    for (const n of ['7 Up', 'Tea Bag', 'Coconut Milk', 'Pecan Pie', 'Teh Tarik', 'Kit Kat 2F Value Pack', 'Family Pack']) expect(cleanName(n)).toBe(n);
  });
  it('keeps the original when only size text was printed', () => {
    expect(cleanName('500G')).toBe('500G');
  });
});
