# Glass Calendar - implementation log (resume from here)

Source of truth for "what is done". Updated 2026-12-02. Plan = Master Engineering Directive + Technical Audit.

Legend: DONE = in the code and checked by reading it; TESTED = a test that was **actually executed**;
WRITTEN = test file exists but has **not been run** (no Flutter/Dart SDK was available in the session).

## Release 0.4 - Stabilization

| # | Item (audit ref) | Status | Notes |
|---|---|---|---|
| 3.1 | Safe SharedPreferences -> SQLite migration | DONE (by owner) + WRITTEN tests | One transaction, count verification, old keys removed only after commit and only for fully migrated sources. `test/db_migration_test.dart` |
| 3.2 | Atomic validated restore | DONE (by owner) + WRITTEN | `BackupService.validate` + `Db.replaceAll` (single transaction) + pre-restore copy, notifications rescheduled after commit. `test/backup_validation_test.dart` |
| 3.3 | Secrets in secure storage | DONE (by owner) | gemini_key, app_token, backup_code in flutter_secure_storage, legacy values moved then removed |
| 3.4 | Worker security | DONE (owner) + **TESTED (12/12)** | Fail-closed APP_TOKEN, hashed backup keys, no CORS, size limits, rate-limit binding. `cd server && npm test` |
| 3.5 | AI destructive actions | DONE (owner: delete proposal card) + this session: permission tiers, write cap, untrusted-data labels, arg limits. WRITTEN `test/chat_tools_test.dart` |
| 3.6 | Recurring tasks | DONE (owner: per-day `doneDates`) + session 2: daily/weekly(weekdays)/monthly/yearly, INTERVAL, UNTIL | `test/recurring_test.dart`, WRITTEN `test/recurrence_rules_test.dart` |
| 3.7 | Focus timer persistence | **Done this session** | Pomodoro now persists (`focus_session.dart`), recomputes from end time, idempotent log row (id = session id), 250 ms redraw. Plain timer was already persisted; its redraw also changed 16 ms -> 250 ms. WRITTEN `test/focus_session_test.dart` |
| 3.8 | Notifications | DONE (session 2, unrun) | Exact-alarm fallback; timezone change detected on resume (`refreshTimezone`); `NotificationHealth`; repeat rules the OS cannot repeat are scheduled as the next 8 occurrences and topped up on resume (every 12 h). Not done: OEM-specific battery guidance text |
| 3.9 | ICS | DONE (session 2, unrun) | RRULE DAILY/WEEKLY/MONTHLY/YEARLY with INTERVAL, BYDAY, UNTIL, COUNT (stored as until); EXDATE/RDATE reported as lossy; all-day exported as DATE. Not done: real Google/Apple/Outlook sample files |
| 3.10 | Gemini | **Done this session** | Model ids verified against ai.google.dev on 2026-12-02. Configurable model (Settings), fallback chain `3.8-flash -> 3.6-flash -> 3.5-flash-lite`, 404/429/503 move to next model, 15 MB inline limit. `gemini-2.5-flash` removed from chain: Google restricts it to accounts that already used it. WRITTEN `test/gemini_models_test.dart` |
| 3.11 | SQLite | DONE (unrun) | `Db.integrityReport()`; schema v2 adds `courses`, `semesters`, `inbox` (additive upgrade). See `docs/DATABASE.md` |
| 3.12 | Import review | DONE (owner: review sheet + duplicate detection) | Not done: PDF input, rotated/blurry handling beyond what Gemini does |
| 3.13 | Release config | PARTIAL (owner) | Debug signing removed (key.properties). **Package id set to `com.hiroki.calendar`** (Android + iOS, via `tools/rename_package.sh`). Release keystore still to be created by the owner |
| CI | GitHub Actions | WRITTEN | `.github/workflows/ci.yml` (analyze, test, worker tests) - not run |

## AI providers (session 2, requested by owner)
Gemini, xAI Grok, OpenRouter, and any OpenAI-compatible endpoint (Ollama / LM Studio / self-hosted). The app keeps one
internal Gemini-shaped request; `OpenAiAdapter` translates to/from chat-completions, so chat tools, import, syllabus,
inbox and notes AI work on every provider. Keys per provider in secure storage; model and base URL editable in Settings.
Limits: server proxy and non-image files (PDF) are Gemini-only; plain `http` is allowed only for localhost/LAN hosts
(Android also needs a network-security config for cleartext - not added yet). WRITTEN `test/openai_adapter_test.dart`.

## Release 0.5 - Core Student (session 2, all unrun)
| Item | Status | Where |
|---|---|---|
| Course + Semester data model, stores, backup v2 (v1 backups still restore) | DONE | `models/course.dart`, `services/academic_store.dart`, `db.dart`, `backup_service.dart` |
| Events/notes linked to a course (picker in both editors) | DONE | `widgets/course_picker.dart`, editors |
| Courses screen (semester view, progress) / course page (exams, assignments, lectures, notes, files) | DONE | `screens/courses_screen.dart`, `course_detail_screen.dart`, `course_editor_sheet.dart` |
| Syllabus scanner (PDF/photo/text -> editable review -> course + events, dedup, optional note) | DONE | `services/syllabus_ai.dart`, `screens/syllabus_flow.dart` |
| Smart Inbox (text/photo/PDF/voice capture, AI suggestions, approve before save, nothing auto-inserted) | DONE | `services/inbox_*.dart`, `screens/inbox_screen.dart` |
| Navigation: Calendar, Tasks, Courses, AI, More (Inbox, Notes, Timer, Alarm, Settings); Scan syllabus is on the Courses screen, Import schedule on the Calendar screen | DONE | `home_shell.dart`, `more_screen.dart` |
| Arabic strings for all of the above | DONE | `tools/gen_ar.py` -> `l10n_ar.dart` |
| Tests: CourseSummary, SyllabusAi.parse, InboxAi.parse | WRITTEN | `test/academic_logic_test.dart` |
Known gaps: course colour is not yet shown on calendar tiles; inbox voice capture is dictation (no audio file kept);
no DB v1->v2 upgrade test against a real sqflite file (`db_migration_test.dart` covers the logic only).

## Not started (0.6+)
Daily Briefing, Adaptive Planner, Quiz generator, FSRS, Exam mode, widgets, Google sync, shared spaces, knowledge graph,
independent dark theme (still colour inversion in `main.dart`), localisation clean-up, real screenshots.

## Open decisions / known gaps
1. Worker auth is **single-owner** (one shared APP_TOKEN). That is not multi-user authentication; documented in
   `server/README.md`. Real accounts need a persistent store and are planned for 0.7 as a replaceable adapter.
2. Release id (see 3.13).
3. Recurrence: `Repeat` enum + `interval`/`weekdays`/`until` (no RRULE `BYSETPOS`, `EXDATE`; those are reported as lossy on import).

## How to verify on your machine
```
flutter pub get
flutter analyze
flutter test                 # includes the WRITTEN tests above - fix anything that fails
cd server && npm test        # 12 tests, run in this session: all passed
```

---
## Session 2 additions (all WRITTEN, none executed - no Flutter SDK in the build environment)

Legend as above. Nothing here has been compiled or run; the owner will run and debug manually.

| Area | Status | Notes |
|---|---|---|
| Multi-provider AI (Gemini, xAI Grok, OpenRouter, custom OpenAI-compatible incl. Ollama/LM Studio) | WRITTEN | `ai_provider.dart`, `openai_adapter.dart` translate the internal Gemini-shaped request, so chat tools, import, notes AI keep working. Per-provider key/model/base URL in Settings. Non-image files (PDF) only on Gemini. http allowed only for localhost/LAN. Android cleartext config for local servers still needed. |
| AI tool safety | WRITTEN | Permission tiers, delete = proposal needing human confirmation, per-turn write cap. |
| Focus timer persistence | WRITTEN | Timestamp-based session, idempotent log row. |
| Recurrence (daily/weekly/monthly/yearly, interval, weekdays, until) + ICS RRULE import/export | WRITTEN | COUNT converted to `until`. All-day no longer forced to 09:00. |
| Notification health, timezone refresh, occurrence scheduling | WRITTEN | Topped up on resume every 12h. |
| DB schema v2 (courses, semesters, inbox), backup v2 | WRITTEN | See docs/DATABASE.md. v1 backups still import. |
| 0.5 Courses & semesters (models, store, summary, UI) | WRITTEN | `courses_screen`, `course_detail_screen`, `course_editor_sheet`; course picker in event and note editors. |
| 0.5 Syllabus scanner | WRITTEN | Photo/PDF/text -> editable review -> course + linked events (+ requirements note). Duplicates unchecked by default. |
| 0.5 Inbox | WRITTEN | Text/photo/PDF/voice capture; AI proposes, person ticks, then created. |
| Navigation | WRITTEN | Calendar, Tasks, Courses, AI, More (Inbox, Notes, Timer, Alarm, Settings). |
| Arabic strings for new UI | WRITTEN | `python3 tools/gen_ar.py` regenerates `l10n_ar.dart`. |
| Tests | WRITTEN, NOT RUN | focus_session, chat_tools, db_migration, gemini_models, openai_adapter, recurrence_rules, ics, course_flow. |

### Not done yet (next)
- 0.6: daily briefing, adaptive planner (with approval), AI quiz generator, FSRS, exam simulation.
- Independent light/dark themes (dark is still colour inversion), glass performance, accessibility pass.
- Package id: done (`com.hiroki.calendar`).
