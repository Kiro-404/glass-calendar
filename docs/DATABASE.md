# Database (SQLite, sqflite)

Every table is `id INTEGER PRIMARY KEY, json TEXT`; the JSON shape is owned by the model classes.

| Table | Since | Content |
|---|---|---|
| events | v1 | CalEvent (incl. courseId, interval, weekdays, until) |
| notes | v1 | Note (incl. courseId) |
| alarms, cards, focus | v1 | alarms, flashcards, finished focus sessions |
| meta | v1 | counters (`events_next`, `courses_next`...) |
| courses | v2 | Course (+attachments, importance, archived) |
| semesters | v2 | Semester |
| inbox | v2 | InboxItem (+AI suggestions awaiting review) |

Migration v1 -> v2: `CREATE TABLE IF NOT EXISTS` for the three new tables; no existing row is touched.
Backups: version 2 contains all tables; version 1 files still import (missing tables = empty).
Integrity on restore: `courseId` / `semesterId` pointing to nothing are cleared.
