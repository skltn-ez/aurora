# Which coding agent does what best

Who gets a task: try the external agents first (Devin, OpenCode, Antigravity, Freepi). Claude Haiku is the fallback.
Claude reviews every piece and fills in this file from what the review found, not from the agent's own report.

**Best so far**
- New package with clear rules (data, reminders, updates): Devin, swe-2-flash-medium. Fast, and can run several at once.
- Screens from the design: Devin for the first version. OpenCode, deepseek-v4.1-flash-free, does good shared UI but slowly.
- Hard fixes, safety work and joining parts together: Haiku, so far. The others have not been tried on this yet.
- Tidying code without changing behavior: Antigravity, gemini-4-hydrogen-medium. Quick and exact in its first task.
- Freepi: only through OpenCode in a separate copy of the public code. Not tried yet.

Everyone's reports say "done" too early. Always run the tests again and read the code.

| Date | Task | Agent and model | Kind | Passed first review | What the review found | Time |
|---|---|---|---|---|---|---|
| 22 Dec | 01 project setup | OpenCode, deepseek-v4.1-flash-free | setup | yes | slow to start | 13 min |
| 22 Dec | 03 shared UI | OpenCode, deepseek-v4.1-flash-free | UI | mostly | small design differences | 33 min |
| 22 Dec | 04 sentence parser | OpenCode, deepseek-v4.1-flash-free | logic | no | many everyday sentences wrong, two more rounds by Devin | 27 min |
| 22 Dec | 02 database | Devin, swe-2-flash-medium | data | no | one round of fixes | about 1 h |
| 22 Dec | 15 memory data | Devin, swe-2-flash-medium | data | no | one short round of fixes | 11 min |
| 22 Dec | 08 reminders, 14 updates | Devin, swe-2-flash-medium | Android | no | one short round of fixes for both | 13 min each |
| 22 Dec | 05 Today and Agenda | Devin, swe-2-flash-medium | UI | no | one round of fixes | 30 min |
| 22 Dec | 07 Food and Money | Devin, swe-2-flash-medium | UI | no | one round of fixes | 26 min |
| 22 Dec | 06 Habits, 12 Settings and Insights | Devin, swe-2-flash-medium | UI | no | one round of fixes, finished by Haiku | 20 to 40 min |
| 22 Dec | 11 calendar sync | Devin, swe-2-flash-medium | Android | no | serious: could delete a whole repeating event | 18 min |
| 22 Dec | 06c, 10d, 10e, 12e, 12f | OpenCode, four free models | mixed | not finished | stopped early, no fair result | 5 min |
| 22 Dec | 11c calendar safety | Haiku | Android | mostly | one Android rule wrong, fixed in review | 21 min |
| 22 Dec | 11d calendar choice | Haiku | UI, Android | yes | nothing in review, not run on a phone yet | 27 min |
| 22 Dec | 10a assistant engine | Haiku | logic | no | refused password kept in chat, lost a reminder time | 29 + 14 min |
| 22 Dec | 10d Talk and Photo | Haiku | UI | mostly | three small display flaws | 19 min |
| 22 Dec | 04e everyday and Nepali sentences | Haiku | logic | no | about 15 of 50 new sentences wrong, good after round three | 13 + 7 + 4 min |
| 22 Dec | 13 check-ins | Haiku | logic | no | background notification missing | 9 + 2 min |
| 22 Dec | 18 release setup | Haiku | build | yes | nothing in review, first release still open | 3 min |
| 22 Dec | 19 joining all screens | Haiku | integration | no | chosen AI agent ignored, settings needed a restart | 30 + 14 min |
| 22 Dec | 20 split the Insights files (trial) | Antigravity, gemini-4-hydrogen-medium | tidying | yes | nothing. It needs a list of allowed commands, one refused command ends its run | 4 min |
