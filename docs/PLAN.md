# Build plan

Status: the user approved the stack, the Flutter download and a public GitHub repo on 2026-12-22. Do not start a
package until Claude assigns it.

Stack: Flutter 3.50.4 in its own SDK folder, Android first. SQLite through drift, secure storage for
keys, no server, on-device alarms, WorkManager for check-ins, the Android calendar provider.

| # | Package | Agent | Owns | Needs | Done when |
|---|---|---|---|---|---|
| 1 | Project setup: app, pinned packages, bundled fonts, folder layout | Devin | root config, `android/`, `lib/main.dart` | user's OK | Debug APK builds, analyze is clean |
| 2 | Database: tables, repositories, change log, undo, export, delete all | Devin | `lib/data/` | 1 | Tests cover each repository, undo and repeats |
| 3 | Theme and shared parts: colors, type, cards, pills, sheets, dock and its motion | OpenCode | `lib/ui/shared/` | 1 | Gallery screen matches the design in light and dark |
| 4 | Built-in agent: offline parser for tasks, habits, spending and food | Devin | `lib/agent/local/` | 2 | Table of phrases passes, with fixed clock |
| 5 | Today, Agenda, task and event sheets | OpenCode | `lib/ui/today/` | 2, 3 | Matches design, works on real data |
| 6 | Habits: list, sheets, form, stack and side by side | OpenCode | `lib/ui/habits/` | 2, 3 | Same |
| 7 | Food and Money, with their sheets | OpenCode | `lib/ui/food/`, `lib/ui/money/` | 2, 3 | Same |
| 8 | Reminders: exact alarms, snooze, quiet hours, restart and time zone changes | Devin | `lib/platform/reminders/` | 2 | Fires on the phone with the app closed and after a restart |
| 9 | AI providers: Claude, OpenAI, Gemini; tools, photo reading, fallback | Devin | `lib/agent/remote/` | 2, 4 | Mock server tests, including bad key, refusal and offline |
| 10 | Talk and Photo screens, voice | OpenCode | `lib/ui/talk/`, `lib/ui/photo/` | 3, 4, 9 | Ask-first, Edit and Undo work |
| 11 | Calendar sync and steps | Devin | `lib/platform/calendar/`, `lib/platform/steps/` | 2 | Two-way sync makes no duplicates or loops |
| 12 | Insights, Analytics, Settings, Welcome | OpenCode | `lib/ui/insights/`, `lib/ui/settings/`, `lib/ui/welcome/` | 2, 3 | Matches design, no sample data |
| 13 | Check-ins and suggestions | Devin | `lib/agent/checkins/` | 8, 9 | Respects quiet hours and toggles |
| 14 | Updates from GitHub | Devin | `lib/platform/updates/` | 1, repo | Old signed build updates to a new one with data kept |
| 15 | Memory data: facts, their source, change log, undo, export | Devin | `lib/data/` (memory files) | 2 | Tests cover off, clear, duplicate facts and undo |
| 16 | Memory in the agent: "remember that...", asking before saving a noticed pattern, choosing facts for a request | Devin | `lib/agent/memory/` | 4, 9, 15 | Nothing is saved without a request or a yes |
| 17 | Memory page in Settings | OpenCode | `lib/ui/settings/memory/` | 12, 15, design synced | Matches design |

Two agents may run at once only when their packages share no files and neither needs the other.

## Memory
Requested by the user on 2026-12-22. Short facts about the user, on their own page in Settings.
- Groups: routine, food, money, and how the user likes to be talked to.
- A fact is saved only when the user says so ("remember that...") or agrees after Aurora notices a pattern.
  A declined pattern is not asked again.
- Each fact shows where it came from and can be edited or deleted. The user can clear all or turn memory off.
  Off means nothing new is saved and no fact is used or sent. A separate switch turns off noticing patterns.
- Facts stay on the phone. Only the ones a request needs go to the AI service whose key is in use, and the
  page says so.
- Changes appear in the change history. Clearing memory also removes the fact text
  from that history. Undo works until the app closes.
- Passwords, PINs, card numbers and keys are refused. "Remember to ..." is a task, not a fact.

## Updates
- Read the latest public GitHub release. No token in the app.
- Before opening Android's installer, check the file's SHA-256, package name, higher version code and
  signing certificate.
- One permanent release key, kept outside this folder with a backup. It never enters the repo.
- Android asks for "install unknown apps" the first time and for confirmation every time.
- The app closes during the update and cannot count on reopening itself.

## Review by Claude, for every package
1. Read the whole diff and check that only owned files changed.
2. Rerun format, analyze and tests rather than trusting the report.
3. Compare screens with the design in light and dark, then test on the phone.
4. Send problems back to the same agent with the exact failure.
