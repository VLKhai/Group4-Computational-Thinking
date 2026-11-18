# Pocket — Flutter app

The app for the Smart Personal Finance Assistant. It shows what the API in
`src/finance_assistant/api.py` returns and computes no totals itself.

```bash
flutter pub get
flutter run -d chrome                  # development, with the Test Lab tab
flutter build web --release            # served to phones by scripts/serve_phone.py
flutter build apk --debug              # Android: build/app/outputs/flutter-apk/
flutter analyze && flutter test
```

Build options:

- `--dart-define=API_URL=http://192.168.1.5:8000` sets the server. By default a release web
  build uses the address it was opened from; it can also be changed in Settings.
- `--dart-define=SHOW_LAB=true` keeps the Test Lab tab in a release build.

The web bootstrap does not register Flutter's offline-first service worker, so
rebuilding the app does not leave browsers displaying a cached older UI.

See the main [README](../README.md) for using the app on a phone.
