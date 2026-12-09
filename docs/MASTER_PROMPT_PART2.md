# GLASS CALENDAR - MASTER PROMPT, PART 2 (CONTINUATION)

You are continuing work on the existing Glass Calendar Flutter/Dart repository. This prompt is the complete list of everything that is **still missing or only partly done**, from the smallest detail to the biggest feature, plus new requirements from the owner. Read `docs/IMPLEMENTATION_LOG.md` first: it is the source of truth for what is already done.

## 0. STANDING RULES (unchanged, always apply)
1. Work on the real repository. Never rewrite from scratch. Preserve existing user data and backups (v1 and v2 backups must still restore).
2. No Supabase, no Firebase, no mandatory paid service, no vendor lock-in. Local-first, SQLite is the source of truth, core features work offline and without an account. All data exportable. Optional cloud sits behind replaceable interfaces.
3. No hardcoded secrets. Secrets only in flutter_secure_storage. AI is optional; the app is fully usable without it. AI output is only ever a proposal: nothing AI-generated is saved without a review step; AI can never delete without explicit human confirmation.
4. No fake buttons, no placeholder screens, no "UI only" features. Every visible control does something real.
5. Keep dependencies minimal. Justify any new package in the log.
6. Every new user-visible string goes through `tr()` and has an Arabic entry in `tools/gen_ar.py` (then regenerate `l10n_ar.dart`). Arabic is Egyptian-friendly but clear. RTL must work everywhere.
7. Add a test for every critical behavior. Never report a test as passed unless it was executed. If the environment has no Flutter SDK, mark tests WRITTEN, not PASSED. (Owner's current instruction: do not run or test anything now; keep writing code. The owner will run the app and debug manually after all additions are finished.)
8. Keep the project buildable at every milestone. Update `docs/IMPLEMENTATION_LOG.md` after each milestone. Update docs when architecture changes.
9. Android/iOS package id is already `com.hiroki.calendar` (do not change it).

---
## 1. NEW OWNER REQUIREMENTS

### 1.1 Smart Departure & Wake-up Alarm ("do not be dumb")
Goal: the app understands that an exam at 10:00 does not mean "alarm at 10:00". It asks how long the person needs and sets the alarm for the right time.

**Trigger points** (offer the flow, never force it):
- When creating/editing an event whose category is Exam (and optionally Class, or any event the person marks "I have to travel to it").
- When AI/Inbox/Syllabus/Import creates exams (offer after the review step, once for all of them: "Set smart alarms for your 4 exams?").
- A small "Smart alarm" row inside the event editor and on the event details.

**The question** (short, friendly, one screen / bottom sheet): "How long do you need before this starts?" with
- quick chips: 30 min, 1 h, 1.5 h, 2 h, 3 h, Custom;
- an optional split: wake-up + getting ready (default 45), travel (default 30), buffer (default 15); the total is shown live ("Alarm at 08:00 - 2 h 0 min before 10:00");
- a toggle "Remember this for the same place / for all exams" (default on).

**Computation (pure Dart, unit tested, no AI, no network):**
- `alarmTime = eventStart - (prep + travel + buffer)`.
- All-day events: ask for the intended time first; never default to 09:00.
- Round to a 5-minute step. If the result is in the past, show it and ask instead of silently firing now or moving it.
- Handle midnight crossing (exam at 00:30 -> alarm on the previous day), DST and timezone changes (recompute when the zone changes).
- Multiple exams on the same morning: one alarm for the earliest, not N alarms. Show which event it serves.
- If the person already has an alarm within 30 minutes of the computed time, show it and offer to reuse/adjust instead of creating a second one.
- If the event is moved, renamed, deleted or marked done: the linked alarm is moved/updated/removed (with a snackbar and Undo). Never leave orphan alarms.
- Store the link: `AlarmEntry.eventId`, `leadMinutes`, `source: smart`. Add it to backup v3 (additive, old backups still restore) and to the DB integrity check.

**Learning without AI:** remember per-person defaults (last prep time, last travel time, per course/location if a location is set), and suggest them next time ("Last time you chose 2 h"). Optional: a field "Where" on events so the travel time can be remembered per place. No paid maps/traffic API. Optionally allow a self-hostable routing service (OSRM) later behind an interface, off by default.

**Honesty rules:** distinguish a normal notification from an exact alarm. If exact alarm permission is missing or the OS/manufacturer may block it, show a clear status chip on the alarm ("May not ring: allow exact alarms / disable battery optimization") with a button that opens the right settings screen. Never promise a guaranteed alarm clock where the OS does not allow it. Also schedule a normal reminder at the event start minus the usual reminder offsets as a safety net.

**AI part (optional, reviewable):** in the assistant chat the person can say "wake me up for tomorrow's exam, I need 2 hours" and the assistant creates a *proposal* card (alarm time, linked event) that the person confirms. The assistant may ask a clarifying question if the prep time is missing. It must use the same pure function above so results are identical with or without AI.

**Tests:** 10:00 exam + 2 h -> 08:00; 00:30 exam; past result; DST day; two exams one morning; event moved/deleted updates the alarm; backup round trip of linked alarms; assistant cannot create an alarm without confirmation.

### 1.2 Time-aware greetings and a living home screen
- Greeting changes by time of day and is localized (Arabic/English), using the person's name if known (ask once in onboarding, optional, editable in Settings):
  - Early morning (04-08), morning (08-12), noon (12-15), afternoon (15-18), evening (18-22), night (22-04).
  - Examples (AR): "صباح الخير يا Hiroki"، "مساء النور"، "لسه صاحي؟ ما تنساش تنام كويس" (late night). Examples (EN): "Good morning", "Good evening", "Still up? Get some rest."
  - Several variations per period (pick one by day-of-year so it does not flicker on every rebuild). Friday gets a special line, exam day gets a motivating line, no-events day gets a calm line.
  - Context lines under the greeting from REAL data only: "You have 3 things today", "Exam in 2 days: Physics", "Nothing planned. Enjoy your day." Never invent data.
- The greeting appears on Today Briefing (see 2.1) and at the top of the Calendar.
- Seasonal/occasion touches are optional and must be tasteful and data-driven (e.g. Ramadan/Eid greeting only if the owner enables "Islamic occasions" in Settings; use a standard library/algorithm, no external service).

### 1.3 Independent Day and Night themes with living backgrounds
Replace the current color inversion with two independent themes (see section 8 for tokens). On top of that:
- **Day theme:** soft bright sky gradient; a gentle, low-opacity **sun** in the background corner with a very slow glow/breathing animation and a few slow, faint clouds. Warm accent touches. Calm, not busy.
- **Night theme:** deep navy gradient; a soft **crescent moon** with faint glow, a few tiny stars with a very slow twinkle, optionally an occasional shooting star (rare, short, off by default or very subtle).
- **Optional extras (owner said "other things"):** dawn/dusk blend by time of day when theme is Auto (sun slowly lower in the evening, moon phase based on the real date, computed locally), subtle parallax on scroll, a tiny seasonal effect toggle (off by default).
- **Animation rules:** gentle, slow (8-30 s loops), never distracting, never behind important text without enough contrast. Drawn with `CustomPainter` / one `AnimationController` (no heavy packages, no video/Lottie unless justified). Wrap in `RepaintBoundary`. Respect "reduce motion" (system setting) and a Settings switch "Background animation" (On / Low / Off). Pause animation when the app is in the background and on low battery/battery saver. Must not cause jank on a low-end phone: no full-screen blur re-rasterization per frame.
- Settings: Theme = Auto (follows system, or by sunrise/sunset), Light, Dark; Background animation = On/Low/Off.
- Tests: theme tokens exist for both modes, contrast ratio check for text/background in both themes (>= 4.5:1), animation off when reduce-motion is on.

---
## 2. RELEASE 0.6 - INTELLIGENCE (nothing done yet)

### 2.1 Today Briefing (Daily AI Briefing, works without AI)
A dashboard screen (default landing or a card at the top of Calendar), computed from real data with plain Dart; AI only adds an optional written summary.
- Greeting (1.2), today's schedule in order, **top 3 priorities** (task ranking), upcoming exams (next 14 days with countdown), pending assignments, overdue tasks (with "Reschedule" / "Done"), **schedule conflicts** (overlapping events, an alarm/wake-up that clashes, exam + deadline same day), recommended study sessions (from the planner), due flashcards count, current focus stats.
- Smart alarm status for tomorrow's first event ("Alarm set for 08:00" / "No alarm for tomorrow's 10:00 exam - set one").
- Optional AI paragraph ("Today in one sentence") generated only from the structured data, clearly labeled, cached per day, never blocking the screen; offline/no key -> the dashboard still shows everything.
- Optional morning notification with the briefing (time configurable, off by default).
- Tests for conflict detection, overdue logic, top-3 ranking, empty states.

### 2.2 Adaptive Study Planner (extends the existing study plan)
Inputs: available time per day (configurable weekly pattern), course importance, exam dates, assignment deadlines, past focus sessions, completion progress, overdue subjects.
- Generates a realistic distribution of study blocks (no more than the available hours; breaks; spread before exams; harder/high-importance courses get more time).
- **Missed-session handling:** when a planned block passes without a focus session, offer "Redistribute" which produces a proposal diff (moved/added/removed blocks).
- **Never overwrite silently:** show a proposal screen (before/after), approve all/some/none; Undo afterwards.
- Pure, deterministic core (unit tested); AI may only suggest priorities, never write blocks directly.
- Study blocks are real events (category study/lesson-like) linked to the course; they can be dragged/edited like any event.

### 2.3 AI Quiz Generator
- From a note, selected notes, a course, or an attached file (image/PDF where the provider supports it).
- Types: multiple choice, true/false, short answer; difficulty (easy/medium/hard); number of questions; topic selection; explanation for each answer.
- **Validate before saving:** schema check, exactly one correct option, no duplicate options, answer present, length limits, language match, dedupe against existing questions. Invalid items are dropped and reported ("2 questions were discarded").
- Review screen: edit/delete/approve each question. Saved quizzes live in SQLite (new table, additive migration v3) and are exportable and in backups.
- Works with every AI provider through the existing adapter.

### 2.4 Spaced Repetition (FSRS)
- Evaluate and implement FSRS as a modular, pure-Dart scheduler behind an interface (`Scheduler`), keep Leitner as an alternative.
- Per card: difficulty, stability, retrievability, due, state, review history (log table, additive migration). Ratings: Again/Hard/Good/Easy.
- Migrate existing Leitner cards without losing progress (map box -> initial stability), reversible, tested.
- Statistics screen: due today, retention, streak, reviews per day, hardest cards.
- Unit tests with fixed review sequences.

### 2.5 Exam Simulation
- Timed exam from a quiz or a set of cards/questions; countdown that survives app restarts (timestamp based like the focus timer); question navigator with flag-for-review; auto-submit at time end.
- Automatic scoring where possible (MCQ, true/false); short answers self-graded or AI-assisted *with review*.
- Results: score, time, mistake analysis, topic/course performance, history chart over time, "review wrong answers", "make flashcards from mistakes" (proposal).
- Tests: scoring, timer restore, auto-submit.

---
## 3. RELEASE 0.4 GAPS (must still be finished)

### 3.6 Recurring tasks
- Postponement (snooze this occurrence to another time without changing the rule) and partial completion (e.g. progress %/subtasks) per occurrence. Model with `EventOccurrence` overrides (moved/cancelled/partial), additive migration, ICS EXDATE/RECURRENCE-ID mapping where possible.
- Priority ranking correct for recurring items (occurrence-based). Tests for each.

### 3.8 Notifications & alarms (remaining)
- Device reboot and app-update rescheduling (verify boot receiver + `rescheduleAll` on first launch after update), DST day behaviour, duplicate prevention (stable ids; tested), revoked-permission detection with an in-app banner and fix button.
- Manufacturer-specific guidance (Xiaomi, Huawei, Oppo/Realme, Samsung, Vivo, OnePlus): a "Make alarms reliable" screen with per-brand steps and deep links where available. Honest wording: ordinary notification vs exact alarm.
- Notification tests with a fake plugin (permission granted/denied/revoked).

### 3.9 ICS
- Real sample files from Google Calendar, Apple Calendar, Outlook (TZID with VTIMEZONE, UTC, all-day, RRULE variants) as test fixtures; verify round trips. Duplicate detection on re-import; explicit lossy-warning screen listing everything not imported.

### 3.10 AI providers (remaining)
- Request timeouts, retry with backoff on 429/503, quota awareness (parse headers, show "limit reached, try later/other provider"), response validation, context-size limits, per-provider file limits. Provider health "Test connection" button. Optional provider fallback order (e.g. try OpenRouter if Gemini fails) - user-configured only.
- Android network-security config allowing cleartext **only** for localhost/LAN used by Ollama/LM Studio, documented.

### 3.11 SQLite
- Add indexes (events by start/courseId, notes by courseId, cards by due, inbox by status). Organize DAO/repository boundaries (stores should not talk to SQL directly). Corrupted-record report screen (Settings -> Data health) with "export problematic rows" and safe repair. Real sqflite-ffi migration tests (v1->v2->v3).

### 3.12 Schedule import
- Accept PDF as well as images; rotate/auto-orient, downscale; handle Arabic-Indic digits and Arabic month/day names, 12/24 h formats, multi-column timetables, partial extraction (show what is missing). Review screen already exists: keep it mandatory.

### 3.13 Production build
- Release keystore instructions (`android/key.properties` template without secrets), `.gitignore` entries, dev vs prod flavors (`dev` uses suffix `.dev`), Play policy review (exact alarm permission justification text, notification permission, microphone/camera usage), iOS: permission strings review (camera, photos, microphone, speech), notification capabilities, bundle id `com.hiroki.calendar`, privacy manifest. Document what requires a Mac/Apple account.

### 3.4 Backend
- Per-user accounts and per-user isolation are NOT implemented (single shared token). Either implement optional accounts behind an adapter (portable, self-hostable, e.g. Node + SQLite/Postgres, token with expiry, hashed credentials, rate limits, brute-force lock) or document the exact infrastructure needed. Core app must stay independent.

---
## 4. RELEASE 0.7 - ECOSYSTEM
- Portable sync architecture: `SyncAdapter` interface, change log with tombstones and per-record versions, conflict policy (last-writer-wins + conflict list), encrypted payload, self-hostable server reference implementation; local data is never overwritten without a snapshot.
- Android widget upgrade: next event, next exam, current focus session, one important task, quick actions (add task, start focus). Document limits honestly.
- iOS WidgetKit: investigate and document; implement a separate SwiftUI extension only if it can be done without breaking the Flutter build; never claim parity.
- Optional Google Calendar sync: OAuth done correctly (PKCE, no embedded client secret), incremental sync, conflict handling, revoked-authorization handling, off by default, ICS always available.
- Shared Study Spaces: design doc + (later) implementation on the authenticated backend only; roles, invitations, no guessable IDs or public backup codes. Outside core offline features.
- Knowledge Graph: design doc only at first (courses, topics, notes, cards, exams, assignments, sessions; link types; storage as an additive table; no priority over core).

---
## 5. UI / UX (remaining details)
- Independent themes with semantic tokens (use exactly: Light bg #F7F8FC, surface #FFFFFF, text #1F2A44, secondary #6B7690, accent #5B73F0, success #4DBF9D, danger #E5707E; Dark bg #10131B, surface #1A2030, text #F3F5FA, secondary #AAB3C5, accent #8C9BFF, success #55CDAA, danger #FF8290). No color inversion anywhere (check image/widget colors too).
- Glass performance: no nested BackdropFilter; static translucent cards inside long lists; one blur layer at most per screen region; `RepaintBoundary` around animated parts; counters (timer seconds) rebuild only their own widget. Profile-mode measurement notes in the log.
- Course color shown on calendar tiles, task rows, and notes.
- Accessibility: Semantics labels on all icon buttons, min 48 dp touch targets, dynamic font scaling up to 200% without overflow, high-contrast mode, focus order, screen-reader friendly dates ("Tuesday 15 December, 9 AM").
- Localization: centralize strings (remove hardcoded text), plural and number formats, Arabic-Indic digit option, mixed Arabic/English text direction handled with correct bidi.
- Small phones: bottom nav must not overflow with 5 tabs; test at 320 dp width and 2x text scale.
- Empty states, loading states, error states for every screen; undo snackbars for destructive actions; haptics subtle.
- Onboarding: ask name (optional), language, theme, whether to enable AI, notification/alarm permissions with clear reasons, optional first semester.

## 6. PLATFORM QUALITY
- Android: 13+ notification permission, exact alarm (13/14 behavior), boot recovery, battery optimization, widget behavior, ringtone integration, different screen sizes, different manufacturers. Document each result honestly.
- iOS: notification permission, background limits, Focus modes, timezone, camera/photos/mic/speech permissions, WidgetKit investigation. Document platform differences.

## 7. TESTING (to be written; run only when the owner says so)
Unit, widget, integration, DB, migration (real sqflite), restore rollback, backend authorization, AI tool safety (no delete without confirm), notification permission changes, ICS interoperability fixtures, smart-alarm computation, greeting selection by time, theme contrast, RTL/LTR rendering, offline behavior, no secrets in the repository (a test/script grepping for key patterns), existing data compatibility. Never report an unexecuted test as passed.

## 8. DELIVERABLES (Part 10 of the original directive)
At the end of each release: files inspected, files modified, explanation, security improvements, DB changes and migration notes, new features, tests executed and results, remaining bugs, external dependencies (cost/limits), build status.
At final completion: updated source, DATABASE.md, ARCHITECTURE.md, API docs, testing report, security report, release build instructions, `.env.example` without secrets, deployment instructions, backup and recovery instructions, list of all remaining limitations, real screenshots (Today Briefing, Calendar, Course Details, Smart Inbox, Study Plan, Focus Mode, Dark Theme) taken from the running app, never concept art.

## 9. ORDER OF WORK
1. 1.3 themes + living backgrounds, 1.2 greetings (they touch every screen, do them early).
2. 1.1 Smart departure/wake-up alarm (+ AlarmEntry link, backup v3, tests).
3. 2.1 Today Briefing, 2.4 FSRS, 2.2 planner, 2.3 quiz, 2.5 exam simulation.
4. Section 3 gaps (indexes, recurrence overrides, PDF import, notification reliability, ICS fixtures, provider hardening, release config).
5. Section 5 accessibility/localization/performance pass.
6. Section 4 ecosystem items and the 1.0 release checklist.
After each step: update the log, keep the app buildable, and list what was NOT done.
