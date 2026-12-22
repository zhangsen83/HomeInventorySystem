# Simpan: home inventory system

Simpan ("keep" in Malay) is a mobile app that helps households keep track of the food they buy, use it before it expires, and see how much money is lost to waste.

You photograph a grocery receipt; the app reads the items, quantities and prices, estimates when each item expires, and adds them to your pantry. It then warns you about food that is about to expire, suggests recipes that use it up, and shows your spending and waste over time.

## Features

| Area | What it does |
|---|---|
| Receipt scanning | Take a photo of a receipt; the items, quantities and prices are read automatically. Progress is shown step by step, and photos that are not receipts are rejected. |
| Review before saving | Check and edit every line, set expiry dates (typed or spoken), then save the whole receipt in one step. |
| Pantry | Items grouped by where they are kept (fridge, freezer, shelf), coloured by how soon they expire. Add items by hand, mark them as used or thrown away, and see the history. |
| Expiry estimates | Default shelf lives per food category, checked against the USDA FoodKeeper data. |
| Recipes | Suggests recipes that use the food expiring soonest, filtered by time, meal type and the user's allergies. "I cooked this" takes the ingredients out of the pantry. |
| Insights | Spending by category and month, a monthly budget, and the money lost to wasted food. |
| Notifications | Reminders before food expires, and an in-app list of what needs attention. |
| Account | Sign up, log in, allergies, budget, and deleting the account with all its data. |

## How it is built

```
Phone app (Flutter)  ──►  Supabase (Postgres, sign-in, row-level security)
        │
        └──►  Server (Node.js / Express)  ──►  Google Cloud Vision (reads the receipt text)
                                          └──►  Gemini on Vertex AI (finds items, expiry, recipes)
```

- **App:** Flutter 3.41 (Dart 3.11), for iOS and Android.
- **Database and sign-in:** Supabase. Every table has row-level security, so each user can only read and change their own rows. A reviewed receipt is saved in one database transaction (`confirm_receipt`).
- **Server:** Node.js 24, Express 5, TypeScript. It holds the Google Cloud keys, so the app never sees them. Receipt photos are kept in memory only and never written to disk. Each account is rate-limited.
- **AI services:** Google Cloud Vision for reading text, Gemini (Vertex AI) for turning that text into items, matching spoken expiry dates, and writing recipes.

## Folders

```
app/                 Flutter app
  lib/
    app/             app start-up, navigation shell
    core/            theme and shared widgets
    features/        one folder per feature, each split into data / domain / presentation
      auth/  home/  insights/  notifications/  onboarding/
      pantry/  profile/  receipts/  recipes/
  test/              automated tests (widget and unit tests)
  assets/            icons and images
  android/ ios/ web/ platform projects
  tool/              script that renders the app icon

server/              Node.js server
  src/
    app.ts           routes, security headers, rate limits
    routes/          /receipts (scan, expiry matching) and /recipes (generate)
    services/        OCR, Gemini, expiry, image preparation, Supabase
    middleware/      sign-in check, rate limiting
  sql/               database setup, run in number order (see below)
  scripts/           FoodKeeper comparison used to set shelf-life defaults
  Dockerfile, docker-compose.yml
```

## Setting it up

You need: Flutter 3.41 or newer, Node.js 24, a Supabase project, and a Google Cloud project with the Cloud Vision API and Vertex AI turned on. For iOS builds you also need Xcode on a Mac.

### 1. Database (Supabase)

In the Supabase dashboard, open **SQL Editor** and run the files in `server/sql/` in number order, `01` to `17`.

- Several files (`07`, `09`, `10`) update databases created before a feature existed. On a new project they are harmless to run.
- `15_demo_account.sql` sets up an optional demo account with a pantry that resets every night. It needs the `pg_cron` extension. If you use it, sign up the demo account in the app first, and run `15` again after `17`.

### 2. Server

```bash
cd server
cp .env.example .env      # then fill in the values
npm install
npm run dev               # http://localhost:3000, check with /health
```

Settings in `server/.env`:

| Setting | What it is |
|---|---|
| `PORT` | Port to listen on (default 3000) |
| `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` | From Supabase: Project Settings → API |
| `VISION_API_KEY` | Google Cloud API key with the Cloud Vision API enabled |
| `GCP_PROJECT`, `GCP_LOCATION` | Google Cloud project ID and Vertex AI location (`global`) |
| `GOOGLE_APPLICATION_CREDENTIALS` | Path to a service-account key file with Vertex AI access |
| `GEMINI_PARSE_MODEL`, `GEMINI_RECIPE_MODEL` | Gemini models for reading receipts and for recipes |

Never commit `.env` or the key file; both are in `.gitignore`.

**Running it with Docker** (as deployed):

```bash
cd server
docker compose up -d --build
```

The container listens only on `127.0.0.1:3300`. In the deployed setup, Tailscale Funnel gives it a public HTTPS address and forwards requests to that port.

### 3. App

Create `app/dart_defines.json` (it is git-ignored):

```json
{
  "SUPABASE_URL": "https://<your-project>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "<publishable key>",
  "API_URL": "http://<your-computer's-IP>:3000"
}
```

Then:

```bash
cd app
flutter pub get
flutter run --dart-define-from-file=dart_defines.json
```

Use your computer's network address in `API_URL` (not `localhost`) when running on a real phone. To build an Android install file: `flutter build apk --release --dart-define-from-file=dart_defines.json`.

## Tests

```bash
cd app && flutter test            # app tests
cd server && npm test             # server tests
```

`server/src/integration.test.ts` runs a full receipt-to-waste check against a real Supabase project. It is skipped unless `TEST_SUPABASE_URL`, `TEST_SUPABASE_ANON_KEY`, `TEST_EMAIL` and `TEST_PASSWORD` are set.

## Data sources

- **Shelf-life defaults:** USDA FSIS FoodKeeper data, compared per category by `server/scripts/foodkeeper_compare.py`; the results are in `server/sql/11_foodkeeper_shelf_life.sql`.
- **Recipe photos:** the main image of each dish's Wikipedia article, fetched from Wikimedia when recipes are generated.
