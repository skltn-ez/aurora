# README pictures

The pictures in the main README are the real app with made-up data. To make them again after a
design change, run these from the repository's root:

```sh
flutter test tools/readme/shots_test.dart
npm install --no-save playwright && npx playwright install chromium
node tools/readme/pictures.mjs
```

1. `shots_test.dart` opens the app on an in-memory database and saves each screen to `build/readme/`.
2. `pictures.html` puts the screens in phone frames with their headings.
3. `pictures.mjs` saves the results to `docs/images/`.
