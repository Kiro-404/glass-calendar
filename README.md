# Glass Calendar

Calm frosted-white smart calendar (Flutter): calendar, tasks (priority queue), notes the AI understands,
flashcards + study plan, timer + Pomodoro, alarms, photo schedule import, voice assistant, holidays and
birthdays, Arabic/RTL, dark mode, home-screen widget, backup, .ics import/export.

## Run it (FlutLab or any Flutter setup)
This zip is a complete Flutter project, including `android/` with every permission, the
notification receivers, desugaring and the home-screen widget already set up.

**FlutLab:** Upload as a ZIP file, then pick a recent Flutter version (3.27 or newer, Dart 3.6+).
**Local:** `flutter pub get` then `flutter run`.

First launch shows the onboarding: pick a language, allow notifications, add your Gemini key
(or your server URL).

Optional:
- Icons and splash are already generated into `android/`. To redo them: `python3 tools/make_icons.py`,
  then `dart run flutter_launcher_icons` and `dart run flutter_native_splash:create`.
- iOS: the `ios/` project is included (bundle id `com.hiroki.calendar`, camera/photos/microphone/speech
  permission texts, notification setup). Build it on a Mac with Xcode: `flutter pub get`, `cd ios && pod install`,
  then `flutter run`. The home-screen widget is Android-only.
- The package name is `com.hiroki.calendar`. Change `namespace` and `applicationId` in
  `android/app/build.gradle`, the `package` line of the two Kotlin files and their folder before publishing.

## Server (optional, recommended before release)
`server/` is a Cloudflare Worker that holds your Gemini key and stores cloud backups. See `server/README.md`.

## What is where
- Task order: `lib/services/task_ranking.dart` (pinned first, then priority weight + closeness to the due time).
- Notes -> AI links, summary, reminders: `note_ai.dart`, `note_store.dart`, `notification_service.dart`.
- Study plan (7/3/1 days before an exam, 18:00): `study_plan.dart`. Flashcards: `card_store.dart`, `flashcard_ai.dart`.
- Notification Done/Snooze buttons: `notification_actions.dart` (works with the app closed).
- Arabic strings: edit `tools/gen_ar.py`, then `python3 tools/gen_ar.py`.
- Pure-logic checks without Flutter: `dart run tools/check_logic.dart`. Flutter tests: `flutter test`. Worker tests: `cd server && npm test`.
- Progress / what is done and what is next: `docs/IMPLEMENTATION_LOG.md`.
- AI models: `GeminiService.modelChain` (default `gemini-3.8-flash`, fallbacks `3.6-flash`, `3.5-flash-lite`); override in Settings.

## Known limits
- Dark mode is a colour inversion of the light design (no separate palette); accent colour is fixed.
- Google Calendar sync is file-based (.ics). Live two-way sync needs a Google Cloud OAuth setup that cannot ship inside this project.
- Alarms are high-priority alarm notifications, not a full clock-app ringing screen.
- Islamic holidays use the tabular Islamic calendar and can be a day off the official sighting.
- Imported .ics: only FREQ=WEEKLY and FREQ=YEARLY repeats are kept (INTERVAL/BYDAY/UNTIL are ignored).
