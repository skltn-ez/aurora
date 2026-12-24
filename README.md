<a href="https://github.com/skltn-ez/aurora/releases/latest"><img src="docs/images/hero.png" alt="Aurora on two phones. In Talk, the messages &quot;remind me to call mom tomorrow at 6 pm&quot; and &quot;spent 450 on lunch&quot; have become a reminder and an expense. Beside it is the Today screen in dark mode."></a>

Aurora is a personal assistant for Android. Tell it what to remember, what you ate or what you
spent, and it keeps your tasks, habits, food, money and calendar in one place on your phone.

**[Download the latest version](https://github.com/skltn-ez/aurora/releases/latest)** · Android 8 or
newer · [What's new](docs/whats-new)

<table>
  <tr>
    <td width="50%"><img src="docs/images/today.png" alt="The Today screen: what's next, today's tasks and habits."></td>
    <td width="50%"><img src="docs/images/food.png" alt="The Food screen: 760 kcal left of a 2,100 goal, with protein, carbs, fat and the day's meals."></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/images/money.png" alt="The Money screen: Rs 26,620 left this month, with expenses, savings for wishes and income."></td>
    <td width="50%"><img src="docs/images/habits.png" alt="The Habits screen: five habits with this week's days ticked off."></td>
  </tr>
</table>

## What it does

- **Talk.** Type or speak a sentence and Aurora adds it. Every card has Edit and Undo.
- **Today.** Your next task or event, the day's list, bills and habits on one screen.
- **Reminders and timers.** Try "20 min timer for microwave".
- **Food.** Log a meal in words, scan a barcode, or take a photo of your plate. Photos need an AI key.
- **Money.** A monthly budget by category, bills to pay, and receipts read from a photo with an AI key.
- **Wishlist.** Add something you want and Aurora works out what to set aside each month.
- **Habits.** Yes or no, counted, or step by step, with streaks.
- **Insights.** Your week in tasks, habits, calories and money.
- **Calendar.** Sync with the calendars on your phone.
- **On your computer.** Open Aurora in a browser on the same Wi-Fi with a code from your phone. Changes
  show on both at once.
- **Aurora online.** Optional: open Aurora in a browser anywhere, even when your phone is off.

<img src="docs/images/themes.png" alt="The Today screen in six of Aurora's looks: Sand, Lagoon and Rose in light, Plum, Ink and Aurora in dark.">

## Install

1. On your phone, open the [latest release](https://github.com/skltn-ez/aurora/releases/latest) and
   download the `.apk` file.
2. Open it. Android asks you to allow installs from your browser the first time.
3. To look around first, turn on **Sample data** in Settings, under Your data. You can remove it
   again without touching your own entries.

Aurora checks this repository for new versions and can install them from Settings, under Updates.

## Your data and your keys

Your tasks, meals, money and habits are stored on your phone, and nothing is tracked. You can export
everything except your keys from Settings.

Aurora online is off until you turn it on. It then keeps a copy of your data on a server, so it needs a
login. The copy is locked on your phone with a passphrase only you know before it is uploaded. Nobody can
get a forgotten passphrase back for you. Your AI keys and food photos never go online. The login is for
the maker's own copy and new sign-ups are closed; [docs/ONLINE.md](docs/ONLINE.md) shows how it works.

Talk works without any key, using the assistant built into the app. Add your own key for smarter
answers, photo reading or another voice:

| For | Services |
|---|---|
| Answers and photos | Claude, OpenAI, Gemini, or any OpenAI-compatible service |
| Voice | Your phone's own voice, OpenAI, ElevenLabs, Deepgram, or an OpenAI-compatible service |

Keys are encrypted on the phone. With a key, what you say and the details needed to answer it go
straight from your phone to the service you picked. Aurora also goes online to look up scanned
barcodes on [Open Food Facts](https://world.openfoodfacts.org) and to check for updates.

## Build it yourself

You need Flutter 3.50.4, Java 21 and the Android SDK.

```sh
git clone https://github.com/skltn-ez/aurora
cd aurora
flutter pub get
flutter test
flutter run
```

- [docs/PLAN.md](docs/PLAN.md): how the app was planned
- [docs/RELEASE.md](docs/RELEASE.md): how a version is signed and published
- [design/](design): the interface design
- [tools/readme/](tools/readme): how the pictures above are made

The pictures show the real app with made-up data.
