# Subie

A subscription manager for Android, built around a month calendar. Each subscription sits on the day it takes your money, and the total at the top says what is left to pay.

Dark only. No account and no server of its own: your data is kept on the phone.

## Features

**Calendar and totals**
- A month calendar with each service's icon on its charge day. Swipe to change month.
- What is left to pay this month, what is due in the next 7 days, and an optional monthly budget.
- Insights: spending by category, a month-by-month chart, the yearly forecast and the average month.

**Subscriptions**
- Monthly, yearly, one-time or every N days, with free trials.
- Split between up to 20 people, counting only your share.
- Share a receipt to Subie from your bank's app. For one you already have, it records what you paid and says when the price has changed.
- A yearly recap card to share.
- A new subscription filled in from a screenshot of the payment: name, price, currency, date and the bank's charges, read on the phone.
- Prices in any of the world's currencies, converted to the one you choose, with your bank's charges added as a percentage.
- Price history, payment history and "mark as paid".
- Pause, duplicate, or cancel and keep a record of what you save.
- Your own lists and categories, a description under each name, a cancel link and a card expiry warning.
- Make it yours: accent colour, background, corners, app icon, calendar style, week start, home screen order, list spacing, motion and haptics.

**Reminders**
- Several per subscription, at a time you choose, with "Paid" and "Remind me tomorrow" on the notification.
- An occasional "Still using it?" in the app.

**Keeping your data**
- Back up and restore as a JSON file, export to CSV or import from one, or save automatically to a folder you choose.
- Fingerprint or PIN lock.

## Privacy

Subie goes online for two things only:

| What | Where | What is sent |
|---|---|---|
| Exchange rates | fawazahmed0's free currency list | Nothing about you |
| Service logos | Apple's iTunes Search API | The name you type |

Logo lookup can be turned off in Settings. Rates can be typed by hand. A cancel link opens in your browser when you tap it.

Android's own cloud backup, if it is switched on for the phone, can include the app's data.

## Building

You need Flutter 3.50 or later, the Android SDK (platform 37) and JDK 17 or later.

```sh
flutter pub get
flutter test
flutter build apk --release --target-platform android-arm64
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`.

### Signing

Release builds use the key described in `D:/Android/signing/subie.properties`. Without that file they are signed with the debug key, which is fine for trying the app but not for keeping it: an APK signed with a different key cannot install over it.

To make a key once, on Windows:

```powershell
powershell -ExecutionPolicy Bypass -File tools\make-signing-key.ps1
```

The script and `android/app/build.gradle.kts` both use paths under `D:\Android`; change them to suit your machine. Keep a copy of the key and its properties file somewhere safe, and never commit them.

## Releasing

Pushing a version tag makes GitHub build a signed release APK and a debug APK, and attach both to a **draft** release. Nobody else sees it until you press "Publish release".

Once, give GitHub the signing key (it goes to the repository's encrypted secrets):

```powershell
powershell -ExecutionPolicy Bypass -File tools\set-release-secrets.ps1
```

Then for each release, set `version` in `pubspec.yaml` (raise the number after `+` too), commit, push, and tag it with the same version:

```sh
git tag v1.0.0
git push origin v1.0.0
```

The debug APK is signed with a throwaway key, so it cannot install over the release one. Uninstalling to try it erases the app's data, so back up first.

## Layout

| Path | What is in it |
|---|---|
| `lib/data` | Subscriptions, storage, reminders, rates, logos, backup |
| `lib/ui` | Screens, drawers and controls |
| `lib/puff` | Motion: the settings and parts only Subie has, over the [Puff](https://github.com/Rykode/puff) package |
| `android` | Manifest, resources and the Kotlin for backup, lock and shortcuts |
| `test` | Unit and widget tests |

## Credits

The interface is set in [Rubik](https://github.com/googlefonts/rubik), under the SIL Open Font License (`assets/fonts/OFL.txt`).
