import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'features/onboarding/data/intro_flag.dart';
import 'features/insights/data/insights_repository.dart';
import 'features/insights/data/summary_repository.dart';
import 'features/notifications/data/reminders.dart';
import 'features/profile/data/profile_repository.dart';
import 'features/receipts/data/receipt_queue.dart';
import 'features/receipts/data/receipt_repository.dart';
import 'features/recipes/data/recipe_repository.dart';
import 'app/app_shell.dart';
import 'features/pantry/data/supabase_pantry_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: const String.fromEnvironment('SUPABASE_URL'),
    publishableKey: const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );
  final introSeen = await const IntroFlag().seen();
  runApp(SimpanApp(
      home: AuthGate(
          signedIn: AppShell(
              repo: SupabasePantryRepository(),
              receipts: ApiReceiptRepository(),
              summary: SupabaseSummaryRepository(),
              recipes: ApiRecipeRepository(),
              insights: SupabaseInsightsRepository(),
              profile: SupabaseProfileRepository(),
              queue: FileReceiptQueue(),
              // The web has no scheduled notifications.
              reminders: kIsWeb ? NoReminders() : LocalReminders(),
              reminderSettings: kIsWeb ? null : ReminderSettings()),
          introSeen: introSeen)));
}
