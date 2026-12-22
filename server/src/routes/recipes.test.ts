import { describe, it, expect } from 'vitest';
import { pantryId } from './recipes.js';

describe('pantryId', () => {
  const ids = new Set(['milk', 'a1b2-c3']);
  it('keeps a known id', () => expect(pantryId('milk', ids)).toBe('milk'));
  it('strips the brackets Gemini copies from the prompt', () => {
    expect(pantryId('[milk]', ids)).toBe('milk');
    expect(pantryId(' [a1b2-c3] ', ids)).toBe('a1b2-c3');
  });
  it('drops an id the model made up, or none', () => {
    expect(pantryId('[cheese]', ids)).toBeNull();
    expect(pantryId(null, ids)).toBeNull();
    expect(pantryId('', ids)).toBeNull();
  });
});
