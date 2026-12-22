import { Router } from 'express';
import { ThinkingLevel } from '@google/genai';
import { z } from 'zod';
import { env } from '../config.js';
import { AppError, retryOnce } from '../errors.js';
import { ai, safeJson } from '../services/gemini.js';
import { dishPhotos } from '../services/photos.js';

const RecipeSchema = z.object({
  recipes: z.array(z.object({
    title: z.string(),
    summary: z.string(),
    cook_time_minutes: z.number(),
    servings: z.number(),
    ingredients: z.array(z.object({
      name: z.string(), amount: z.string(), from_inventory: z.boolean(),
      pantry_item_id: z.string().nullable(), // the [id] of the pantry item this uses, or null
    })),
    steps: z.array(z.string()),
    uses_expiring: z.array(z.string()),
    // A Wikipedia dish title to find a photo; optional so a missing one never fails the recipes.
    photo_query: z.string().optional(),
  })),
});

/** The pantry item an ingredient uses. Gemini often copies the prompt's "[id]" brackets, so they are
 *  stripped; an id that is still unknown was made up and would deduct the wrong item later: null. */
export function pantryId(raw: string | null, ids: Set<string>): string | null {
  const id = raw?.trim().replace(/^\[(.*)\]$/, '$1').trim();
  return id && ids.has(id) ? id : null;
}

export const recipes = Router();

// The items the user picked under "Use up first", and the time and meal they chose; all optional.
const GenerateBody = z.object({
  item_ids: z.array(z.string().max(64)).max(10).optional(),
  max_minutes: z.union([z.literal(15), z.literal(30), z.literal(60)]).optional(),
  meal: z.enum(['breakfast', 'lunch', 'dinner', 'snack']).optional(),
}).optional();

recipes.post('/generate', async (req, res) => {
  const t0 = performance.now();
  const body = GenerateBody.safeParse(req.body).data;
  const chosen = new Set(body?.item_ids ?? []);

  const [pantry, profile] = await Promise.all([
    req.db!.from('inventory_with_risk')
      .select('id, name, quantity, unit, days_left, risk_score')
      .gte('days_left', 0)                          // never suggest expired food
      .order('risk_score', { ascending: false })
      .limit(200), // whole pantry: a picked item may not be among the riskiest
    req.db!.from('profiles').select('allergens').single(),
  ]);
  if (pantry.error || profile.error) throw new AppError(500, 'Could not load your pantry');
  if (!pantry.data.length) throw new AppError(422, 'Add some items to your pantry first');

  const fmt = (i: any) => `[${i.id}] ${i.name} (${i.quantity} ${i.unit}, ${i.days_left} days left)`;
  // Picked items lead; otherwise the five riskiest. 15 items in all keeps the prompt short.
  const picked = pantry.data.filter((i) => chosen.has(i.id));
  const first = picked.length ? picked : pantry.data.slice(0, 5);
  const rest = pantry.data.filter((i) => !first.includes(i)).slice(0, 15 - first.length);
  const priority = first.map(fmt).join('; ');
  const others = rest.map(fmt).join('; ') || 'none';
  const ids = new Set(pantry.data.map((i) => i.id as string));
  const allergens: string[] = profile.data.allergens ?? [];

  const prompt = `
Suggest 3 home-cooked recipes for a Malaysian household.
Use as many PRIORITY ingredients as possible; they expire soonest:
${priority}
Other ingredients available: ${others}
Assume basic staples: salt, sugar, cooking oil, soy sauce, garlic, onion, rice.
Never use these allergens or anything containing them: ${allergens.join(', ') || 'none'}.
${body?.meal ? `Each recipe is a ${body.meal} dish.\n` : ''}Each recipe takes under ${body?.max_minutes ?? 45} minutes in total, with clear steps in order (one per item, without numbers).
Set from_inventory true only for ingredients from the two lists above, and pantry_item_id to that
item's id, the text inside its square brackets without the brackets; otherwise from_inventory false
and pantry_item_id null.
List in uses_expiring the PRIORITY ingredients each recipe uses.
Set photo_query to the exact title of the English Wikipedia article about the dish, or the closest
general dish that has one, with no extra words (e.g. "Ayam kecap", "Banana fritter", "Spinach soup").`;

  const result = await retryOnce(async () => {
    const r = await ai.models.generateContent({
      model: env.GEMINI_RECIPE_MODEL,
      contents: prompt,
      config: {
        responseMimeType: 'application/json',
        responseJsonSchema: z.toJSONSchema(RecipeSchema),
        // Default (high) thinking took ~20 s and hit the timeout; low answers in ~6 s.
        thinkingConfig: { thinkingLevel: ThinkingLevel.LOW },
        abortSignal: AbortSignal.timeout(20_000),
      },
    });
    return safeJson(RecipeSchema, r.text);
  });

  // Defence in depth: drop any recipe that still mentions an allergen
  const banned = allergens.map((a) => a.toLowerCase());
  const safe = result.recipes.filter((r) =>
    !r.ingredients.some((i) => banned.some((a) => i.name.toLowerCase().includes(a))))
    .map((r) => ({ ...r, ingredients: r.ingredients.map((i) => ({ ...i, pantry_item_id: pantryId(i.pantry_item_id, ids) })) }));

  // A real photo per dish, in one lookup; none just means the app keeps its icon.
  const photos = await dishPhotos(safe.map((r) => r.photo_query ?? ''));
  const withPhotos = safe.map((r, i) => ({ ...r, photo_url: photos[i] }));

  const total = Math.round(performance.now() - t0);
  console.log(JSON.stringify({ event: 'recipes', user: req.userId, recipes: safe.length, total }));
  res.json({ recipes: withPhotos, timings_ms: { total } });
});
