# Aurora: rules for coding agents

Aurora is a personal assistant app for Android: tasks, reminders, habits, food, money and insights.
Claude plans the work, reviews it, and runs builds and phone tests. You build one package from
`docs/PLAN.md` at a time.

## Before you start
- Read your package in `docs/PLAN.md`, then `design/README.md` and `design/CHANGES.md`.
- `design/project/Main.dc.html` is the specification for looks and behavior. Match its text, sizes,
  colors, motion and rules. Names, dates, amounts and history in it are samples: never ship them.
- `design/` is overwritten automatically. Never edit it.

## Limits
- Touch only the files your package owns. If you need another file changed, say so in your report.
- Do not commit, push, switch branches, change the Flutter SDK, or add a dependency. Ask in your report.
- Do not install, remove or clear anything on a phone.
- API keys live only in secure storage. Never put one in the database, logs, exports, errors or tests.
- No server, analytics SDK or tracking. Network calls go only to the AI or voice provider the user
  chose, to GitHub for updates, and, only when the user turned it on, to Aurora online (`docs/ONLINE.md`).

## Code
- Every data change goes through a repository, in one transaction with its change-log row, so Undo
  and Analytics stay right.
- An Undo button wraps its writes in `historyRepository.runUndoable` and calls `undoAction` with the
  result. Never call `undoLatest` from a screen: another change may have come in between. Read the
  repository before the sheet closes, because `ref` no longer works after that.
- Store money as integer minor units, times as UTC plus the time zone name, and calendar days as dates.
- Take the clock as a parameter so tests can fix the time.
- Every screen needs light, dark and empty states, large text, and labels for screen readers.

## Finish
Run `dart format`, `flutter analyze` and `flutter test`. Report what you changed, the real output of
those commands, and anything unfinished or different from the design. Never weaken a test to pass it.
