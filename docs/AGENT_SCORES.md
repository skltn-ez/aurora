# Which coding agent does what best

Who gets a task: external agents first (Agentastic, OpenCode, Devin, Antigravity, Freepi), several at once where possible. Claude Haiku may help alongside them or as the fallback (allowed again on 24 Dec).
Claude reviews every piece and fills in this file from what the review found, not from the agent's own report.

**Best so far**
- New package with clear rules (data, reminders, updates): Devin, swe-2-flash-medium. Fast, and can run several at once.
- Screens from the design: Devin for the first version. OpenCode, deepseek-v4.1-flash-free, does good shared UI but slowly.
- Hard fixes, safety work and joining parts together: Agentastic Particle-1, which also runs the tests itself.
- Tidying code without changing behavior: Antigravity, gemini-4-hydrogen-medium. Quick and exact in its first task.
- Free models through OpenCode, one equal trial task: coarena deepseek-v4-1-flash was the most exact but has a small daily limit. tokenharbour deepseek-v4.1-flash is the everyday choice: fast, no limit met so far.
- iceman-free (OpenCode): new on 22 December. Fast, follows a precise brief well and can do several at once. Its logic needs a careful review.
- Freepi: only through OpenCode in a separate copy of the public code. Good code, but it stops to ask questions and needs a careful review of the edge cases.
- Agentastic with Particle-1 (free, no account, no daily request limit according to its guide): exact on its first task and the only free one that runs the tests itself. Runs in its own Linux. Particle may keep and train on what it reads, so only give it public code.
- On 23 December apinex answered "subscription expired" and quotum never got past its free queue.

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
| 22 Dec | 21 own AI and voice services | Antigravity, gemini-4-hydrogen-medium | logic | not finished | its usage ran out halfway | - |
| 22 Dec | 21b own AI services, finished | OpenCode, tokenharbour deepseek-v4.1-flash | logic | mostly | all tests passed at once, one rule added in review | 19 min |
| 22 Dec | 21c own voice services | Haiku | logic | mostly | a key could go to a changed address, fixed in review | 8 min |
| 22 Dec | 27 photo reading in every screen | OpenCode, tokenharbour deepseek-v4.1-flash | integration | yes | nothing in review, all tests passed at once | - |
| 22 Dec | 28 picking the right heard word | OpenCode, tokenharbour deepseek-v4.1-flash | logic | no | word list far too broad, it changed correct sentences ("mail the doctor"); fixed in review. Its free usage ran out near the end | - |
| 22 Dec | 32 own services in Settings, no screens | OpenCode, iceman-free | integration | mostly | one small rule fixed, and it noticed that the voice setting had two names | 7 min |
| 22 Dec | 31 correcting a misheard message, engine | OpenCode, iceman-free | logic | no | a waiting question could be lost or used wrongly, a failed save lost the old answer, three tests set up wrong; fixed in review | 11 min |
| 22 Dec | 30 task groups, data | OpenCode, apinex deepseek-v4.1-flash | data | not finished | stopped halfway and asked a question | about 30 min |
| 22 Dec | 36 task groups, data, second half | OpenCode, iceman-free | data | mostly | the code was right, three of its tests were set up wrong | under 40 min |
| 22 Dec | 35 correcting a misheard message, screen | OpenCode, iceman-free | UI | mostly | large text overflowed, Cancel left the microphone on | under 40 min |
| 22 Dec | 34 tasks, bills, habits and events look different | OpenCode, iceman-free | UI | no | good drawings, but days mixed up, a bill ticked without being paid, repeated code and deleted comments; row list written again in review | about 40 min |
| 22 Dec | 33 sheet for any OpenAI-compatible service | OpenCode, iceman-free | UI | mostly | could save the wrong photo model, five tests set up wrong, file too long | about 50 min |
| 22 Dec | 37 group sheet, chips and Settings page | OpenCode, iceman-free | screen | yes, with fixes | colours too wide at large text, a raw database stream that hung the Settings tests, two wrong test set-ups | - |
| 22 Dec | 38 groups in the chat | OpenCode, iceman-free | logic | yes, with fixes | never connected to the real app (only its own tests had it), "finish the essay in Study" and "5pm" not handled, "go to study group" misread | - |
| 22 Dec | 39 own services in "Your own keys" | OpenCode, iceman-free | screen | yes, with fixes | tangled pick rules, Undo needed the page to stay open, five wrong test set-ups. The file split was exact | - |
| 22 Dec | 40 group filter on Today and What's next | OpenCode, iceman-free | screen | yes, with fixes | the filter could stay on with no way back, a second copy of the groups provider, several wrong test set-ups | - |
| 22 Dec | 41 sample data to add and remove | OpenCode, iceman-free | data, screen | yes, with fixes | clean removal and good tests, but check-ins would have sent notifications about made-up rows, spending notes did not match their categories, habits looked newer than their entries | 14 min |
| 22 and 23 Dec | 42 putting an exported copy back, no screen | OpenCode, Freepi deepseek-v4.1-flash, tests finished by deepseek-v4.1-flash-free | data | mostly | one table name wrong. Freepi often stops to ask a question, so its tests stayed half done; the second agent finished them exactly | - |
| 23 Dec | 43 each food in a photo once | OpenCode, Freepi deepseek-v4.1-flash | logic | yes | nothing | - |
| 23 Dec | 44 a question never changes data | OpenCode, Freepi deepseek-v4.1-flash | logic | no | the main case still showed a card, a repeating task could move, did not compile; right after one round of corrections | about 25 min |
| 23 Dec | 45 "a habit named Gym" | OpenCode, iceman-free | logic | yes | one wrong test, long silent pauses | 13 min |
| 23 Dec | 47 what is planned for tomorrow | OpenCode, tokenharbour2 deepseek-v4.1-flash | logic | yes | one sentence too many matched | 6 min |
| 23 Dec | 48 "add it as income" and unclear amounts | OpenCode, coarena gpt-6-luna | logic | mostly | replaced a general hint everywhere to make its own test pass | 5 min |
| 23 Dec | 46 the AI reads every message first | OpenCode, Freepi deepseek-v4.1-flash | logic | no | clear structure in one place, but it could drop a reminder, and the AI was not told the time or that earlier messages were done; it stopped to ask three times | about 25 min |
| 23 Dec | 49 recent messages for the AI | OpenCode, coarena gpt-6-luna | logic | yes, with fixes | a hidden field where a parameter was enough | 7 min |
| 23 Dec | 50 time limit for one request | OpenCode, Freepi deepseek-v4.1-flash | logic | yes | nothing. apinex stopped before it, its access had expired | 12 min |
| 23 Dec | 51 putting a copy back, the screen | OpenCode, deepseek-v4.1-flash-free | screen | yes | nothing in review, all tests passed at once | 13 min |
| 23 Dec | 52 alarms for habits that repeat during the day | OpenCode, tokenharbour2 deepseek-v4.1-flash:free | logic | yes | nothing, all tests passed at once | 4 min |
| 23 Dec | 53 "every hour" in Talk, replies from what was saved | OpenCode, Freepi deepseek-v4.1-flash, then deepseek-v4.1-flash-free | logic | yes, with fixes | Freepi stopped to ask three times and did half; the free one finished it, but missed "until 6 pm" and "every 24 hours" | 35 min |
| 23 Dec | 54 habit form with repeats | OpenCode, deepseek-v4.1-flash-free | screen | yes, with fixes | overflow with large text, "Every: Every hour", Repeat reset the time | 6 min |
| 23 Dec | 55 moving the habit cards freely | OpenCode, tokenharbour2 deepseek-v4.1-flash:free | screen | yes, unfinished | good gesture code; its free allowance ended before the tests | 20 min |
| 23 Dec | 56 categories in Talk | OpenCode, Freepi deepseek-v4.1-flash | logic | yes, with fixes | stopped to ask seven times; lost the category with the default reminder time | 40 min |
| 23 Dec | 57 habit form layout | OpenCode, Freepi deepseek-v4.1-flash | screen | yes, with fixes | good layout, wrong checks in its own tests | 6 min |
| 23 Dec | 58a fixed header on the task and event sheets | OpenCode, Freepi deepseek-v4.1-flash (two at once) | screen | yes | nothing, all tests passed | 9 min |
| 23 Dec | 58b fixed header on the money and meal sheets | OpenCode, Freepi deepseek-v4.1-flash (two at once) | screen | yes, with fixes | forgot to switch one sheet, its tests hung and needed fixing | 12 min |
| 23 Dec | 60a screens fit: Today, Habits, Talk | OpenCode, Freepi deepseek-v4.1-flash (three at once) | screen | yes, with fixes | good tests, two wrong lookups; asked for the scope after almost every step | 17 min |
| 23 Dec | 60b screens fit: Money, Food, Settings and more | OpenCode, Freepi deepseek-v4.1-flash (three at once) | screen | yes, with fixes | one real fix; its tests hung on a live query and closed the sheets they checked | 14 min |
| 23 Dec | 61 reminders in hard cases | OpenCode, Freepi deepseek-v4.1-flash (three at once) | logic | yes, with fixes | right about Snooze and deleted tasks; changed a limit that was meant to be so | 8 min |
| 23 Dec | 62 export and restore of every column | OpenCode, coarena gpt-6-luna | logic | yes, with fixes | thorough test, did not compile when the daily limit ran out | 5 min |
| 23 Dec | 63a and 63b cut-off text | OpenCode, Freepi deepseek-v4.1-flash (three at once) | screen | half | 7 of 10 points right, no tests, two files did not compile | 20 min |
| 23 Dec | 64 Undo of every kind of change | OpenCode, Freepi deepseek-v4.1-flash | logic | yes, with fixes | a strong test with five type mistakes; the app had no fault | 26 min |
| 23 Dec | 59 everyday sentences in Talk | Devin, swe-2-flash-medium | logic | yes, with fixes | careful and complete, over 120 sentences; some new rules went too far and lost normal tasks | 60 min |
| 23 Dec | 65 odd answers from the AI | Devin, swe-2-flash-medium | logic | yes, with a fix | over 170 cases and real gaps closed; one new rule would have refused normal yes or no habits | about 15 min |
| 23 Dec | 66 labels and size of every button | Freepi, then Devin | UI | no, nothing written | both used up their daily allowance while still reading; done by the reviewer with a small shared check | none |
| 23 Dec | 67 chores that start with "look at" or "change" | Agentastic, Particle-1, high | logic | yes, with a small fix | real causes found, only allowed files touched, tests run and reported truthfully; one rule was too wide ("move the dentist" became a new task) | 10 min |
| 24 Dec | 68 ticking habits and tasks from Talk | Agentastic, Particle-1, high | logic | yes, with two small fixes | right cause, 11 files, honest report; read the whole chat history to find the last item, and missed "Yeah Done" with a capital | 20 min |
| 24 Dec | 69 vague plans and repeated reminders | Agentastic, Particle-1, high | logic | yes | finished after the PC went offline once and was resumed | about 30 min with the break |
| 24 Dec | 70 simpler "Your own keys" screen | Agentastic, Particle-1, high | screens | yes, unchanged | also found and fixed the title under the status bar; checked large text and small phones | 25 min |
| 24 Dec | 71 barcode scanner for packaged food | Agentastic, Particle-1, high (two at once) | logic and screen | yes, with small fixes | complete, with tests for a missing product, no network and no camera | about 55 min |
| 24 Dec | 72 habit notes, limits and long gaps | Agentastic, Particle-1, high (two at once) | data and screen | yes, with small fixes | database upgrade right the first time, checked on a real copy | about 55 min |
| 24 Dec | 73a colour theme palettes | Agentastic, Particle-1, high | screens | yes, unfinished | all 239 colours equal to the design; its service was busy before the screens | 15 min |
| 24 Dec | 73b colour theme settings and tests | Claude Haiku | screens | yes, with fixes | right in every theme; preview spacing and one dark card corrected | not timed |
| 24 Dec | 74a habit notes and limits in Talk | Claude Haiku | logic | yes, unfinished | sound structure, no tests, questions matched too much | not timed |
| 24 Dec | 74b finishing 74a, with tests | Agentastic, Particle-1, high | logic | yes, unchanged | every point fixed, over 30 new tests, honest report | 14 min |
| 24 Dec | 75a backup size, export message, silent reminder failures | OpenCode, Freepi deepseek-v4.1-flash | logic | half | the code it wrote was right, but it stopped to ask twice and did not compile | 8 min |
| 24 Dec | 75b finishing 75a, with tests | Agentastic, Particle-1, high | logic | yes, with a small fix | all parts and tests right; one internal note would have shown in History. Guest use ended during its last test run: the service now asks for an account | 10 min |
| 24 Dec | 76 food ideas, protein on the card, no full highlight | OpenCode, coarena gpt-6-luna | logic | yes, with fixes | quick and tidy; read "have" as a food word and guessed one test number | 11 min |
| 24 Dec | 77a countdown notifications | Agentastic, Particle-1, high | logic | yes, with fixes | solid, 2,889 tests run by itself; a first countdown vanished before the notification permission was given | |
| 24 Dec | 77b countdowns in Talk | Agentastic, Particle-1, high | logic | half | the engine was right, but the sentence reader was rewritten: "the timer broke 20 minutes ago" started a timer | |
| 24 Dec | 78 update check without the GitHub API | Agentastic, Particle-1, high | logic | yes, with a small fix | careful with errors and waiting times | |
| 24 Dec | 79 Settings in four groups | Agentastic, Particle-1, high | screens | yes | matches the design | |
| 24 Dec | 80a the assistant faces | Agentastic, Particle-1, high | screens | yes, one colour changed | exact shapes, still while nothing moves, good tests | |
| 24 Dec | 80b Talk opens in the box | Agentastic, Particle-1, high | screens | yes | late voice events can not touch the box; many tests | |
| 24 Dec | 80c live Deepgram words | Agentastic, Particle-1, high | logic | yes, with a small fix | a connection that opened late stayed open | |
| 24 Dec | 81 playful greetings | Agentastic, Particle-1, high | screens | yes | 38 more lines added afterwards | |
| 24 Dec | 83 easier-to-read lists in Talk | Agentastic, Particle-1, high | logic and screens | yes, with fixes | totals counted only the first 30 rows, and a weekday for past meals meant the next one | |
| 24 Dec | 84 see-through bars in Talk | Agentastic, Particle-1, high | screens | yes | measured the bars instead of guessing, kept the scroll place | |
| 24 Dec | 85 suggestions that fit, "Did you mean" | Agentastic, Particle-1, high | logic | yes, with fixes | matching names by sound is careful; three suggestions got no useful answer without an AI key, though the brief ruled that out | |
| 24 Dec | 86 money in green | Agentastic, Particle-1, high | screens | yes | finds amounts without marking dates, times or calories | |
| 24 Dec | 87a Wishlist data and sums | Agentastic, Particle-1, high | logic | yes, with fixes | sums matched the worked example; indexes were missing for updated phones, and deleting a wish could change the budget wrongly | |
| 24 Dec | 82 reading answers aloud | Agentastic, Particle-1, high | logic and screens | yes, with small fixes | careful with silent mode, the microphone and the paid voice; its own last test run was too slow to finish | 30 min |
| 24 Dec | 87b Wishlist screens | Agentastic, Particle-1, high | screens | yes, with fixes | matches the design; the main button could stay off, and a screen reader could not reach one button | 45 min |
| 24 Dec | 87c Wishlist in Talk | Agentastic, Particle-1, high | logic | yes, with fixes | "I want you to remind me at 5" became a wish, and the 17 in "iPhone 17" became the price | 30 min |
| 24 Dec | 88a live link between phone and browser | Agentastic, Particle-1, high | logic | yes, with fixes | careful with codes and the shared database; files in folders were refused, a silent Wi-Fi drop was not noticed, and one failed reconnect stopped all later tries | 1 h |
| 24 Dec | 88b phone settings page and notification | Agentastic, Particle-1, high | screens and Android | yes, with fixes | Show code could crash a running app, and the service was refused when Wi-Fi came late | 28 min |
| 24 Dec | 88c browser app | Agentastic, Particle-1, high | screens | yes, with fixes | kept the dead database after a reconnect, and a reload always opened Today | 29 min |
| 24 Dec | 88d pages for a laptop | Agentastic, Particle-1, high | screens | yes, unchanged | clean, with 967 tests passing | 28 min |
| 27 Dec | 90 Talk sees past days | OpenCode, Freepi deepseek-v4.1-flash | logic | no | stopped to ask four times, wrote one test file that did not compile and nothing in the app | about 15 min |
| 27 Dec | 90 Talk sees past days | Agentastic, Particle-1, high | logic | yes, with fixes | counting rules right; "log 2 glasses" and "remind me on Friday" also sent past days, and a day out of reach was called empty | 57 min |
| 28 Dec | View shows the change first | OpenCode, Freepi deepseek-v4.1-flash | screens | yes, unfinished | sheet and tests right first time; stopped to ask twice and left out the last file, which Claude added, and one test tapped off screen | 3 min |
| 28 Dec | 91a Talk sees saved food | Freepi, deepseek-v4.1-flash | logic | mostly | good code, did not compile until one import was fixed, stopped to ask in every round | about 15 min |
| 28 Dec | 91b food with own nutrition | Freepi, deepseek-v4.1-flash | UI | no | rounded grams to the nearest half when editing, a missing import, last parts finished in review, stopped to ask in every round | about 20 min |

## The same small task for every free model
Task: which service reads photos, the sheet when none does, and tests for both. 18 extra tests were kept secret.

| Model | Time | Secret tests | Its own tests | Notes |
|---|---|---|---|---|
| coarena, deepseek-v4-1-flash | 6.5 min | 18 of 18 | all passed | used in the app, then reached its daily limit |
| tokenharbour, deepseek-v4.1-flash | 4 min | 18 of 18 | 5 failed | the code was right, its sheet tests were not |
| coarena, gpt-6-luna | 2 min | 18 of 18 | some failed | fastest, same daily limit |
| apinex, deepseek-v4.1-flash | 25 min | 18 of 18 | all passed | exact but slow, few requests a minute |
| tokenharbour, mimo-v2.6-flash | over 45 min | 18 of 18 | some failed | stopped, too slow |
| crowllm, deepseek-v4-flash | over 25 min | 12 of 18 | some failed | stopped, its answers kept breaking off |

## A small task for newly added models
Task: a repeating-date function, a bug fix in a time label, and tests, in a tiny JavaScript project outside Aurora. 26 extra tests were kept secret, and the untouched project passes 1. Not comparable with the table above. A model was stopped after 5 minutes without visible progress.

| Date | Model | Time | Secret tests | Its own tests | Notes |
|---|---|---|---|---|---|
| 22 Dec | freepi, deepseek-v4.1-flash | 1 min | 26 of 26 | all passed | fast and exact |
| 23 Dec | tokenharbour2, deepseek-v4-flash | stopped at 5 min | 1 of 26 | none written | read the files, then went silent |
| 23 Dec | tokenharbour2, mimo-v2.5 | stopped at 5 min | 1 of 26 | none written | read the files, then went silent |
| 22 and 23 Dec | quotum, officina-deepseek-v4-1-flash-1214-uncensored | stopped at 10 min, twice | 1 of 26 | none written | server refused: "model unavailable", then "free busy" and "free queue full" |
