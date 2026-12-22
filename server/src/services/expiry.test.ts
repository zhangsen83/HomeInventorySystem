import { describe, it, expect } from 'vitest';
import { tidyMatches } from './expiry.js';

const items = [{ id: 'a', name: 'Milk' }, { id: 'b', name: 'Eggs' }, { id: 'c', name: 'Chicken' }];
const c = (o: object) => ({ heard: 'x', item_id: null, candidates: [], date: null, storage: null, ...o });

describe('tidyMatches', () => {
  it('keeps valid matches in order', () => {
    const r = tidyMatches({ changes: [c({ item_id: 'b', date: '2026-11-08' }), c({ item_id: 'c', storage: 'freezer' })] }, items);
    expect(r.map((x) => [x.item_id, x.date, x.storage])).toEqual([['b', '2026-11-08', null], ['c', null, 'freezer']]);
  });
  it('drops unknown ids, bad dates and empty entries', () => {
    const r = tidyMatches({ changes: [
      c({ item_id: 'zzz', date: '2026-11-08' }),
      c({ item_id: 'a', date: '2026-02-30' }),
      c({ item_id: 'b', storage: 'garage' }),
    ] }, items);
    expect(r).toEqual([expect.objectContaining({ item_id: null, candidates: [], date: '2026-11-08' })]);
  });
  it('the last phrase for an item wins and is marked', () => {
    const r = tidyMatches({ changes: [c({ item_id: 'a', date: '2026-10-20' }), c({ item_id: 'a', date: '2026-10-23' })] }, items);
    expect(r).toHaveLength(1);
    expect(r[0]).toMatchObject({ date: '2026-10-23', said_twice: true });
  });
  it('keeps only known candidate ids for an unclear match', () => {
    const r = tidyMatches({ changes: [c({ candidates: ['a', 'b', 'nope', 'a'], date: '2026-10-23' })] }, items);
    expect(r[0].candidates).toEqual(['a', 'b']);
  });
});
