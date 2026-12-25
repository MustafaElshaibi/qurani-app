# Qurani app

The Qurani website as an app for Android and iPhone: read the Qur'an, listen to more than 200
reciters, memorize, and keep recitations on the phone so they play with no internet. In Arabic
(right to left) and English, light and dark.

## What works with no internet

- The app opens and shows everything it has seen: surahs, reciters, plan, favorites, notes.
- Downloaded surahs play, seek, repeat verses and go on to the next downloaded one, also with the
  screen off.
- The whole Qur'an text (about 3 MB) comes to the phone by itself over Wi-Fi. A download also brings
  the translation in use, the verse and word times and the reciter's photo.
- Changes to favorites, notes and the plan wait and reach the account later.

A recitation counts as downloaded only when every byte is there and it really is an MP3. Until then it
is kept apart as a partial file. Downloads run in the background, go on after a lost connection or a
restart, and wait for Wi-Fi unless mobile data is allowed.

## Where things come from

| What | Source | Terms |
| --- | --- | --- |
| Reciters, recordings, verse and word times, live streams | [mp3quran.net](https://www.mp3quran.net) | "We allow any visitor or developer to copy any material or use any link" (privacy page) |
| Text, translations, tafsir, search | [Quranpedia](https://quranpedia.net) | Free for apps; offline copies should be kept up to date, so the app renews each one after 30 days; translations belong to their authors |
| Reciter photos | The site's own database, from Wikimedia Commons | Author and licence are shown with each photo |
| Which translations are hidden | The website’s admin page, kept in the site's own database | Asked for whenever the app opens; the last answer counts with no internet |
| Accounts and saved data | The site's own Supabase project | The database's row rules |

Reciters are read from the server, so a new one appears without a new app. Only Supabase's
publishable key is in the code. It is meant to be public, and the row rules decide what it can reach.

## Run and build

Flutter 3.50 or later.

    flutter pub get
    flutter run

A file for trying the app on phones, signed with Android's debug key:

    flutter build apk --release --android-project-arg=test-build=true

Add `--split-per-abi` for smaller files, one for each kind of phone.

### Signing for Google Play

A store build is signed with the owner's own upload key and stops with a clear message without it. It
never falls back to the debug key.

1. Make the key once, outside the project, and keep a copy of the file and its passwords somewhere safe:

       keytool -genkeypair -v -keystore ~/keys/qurani-upload.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload

2. Copy `android/key.properties.example` to `android/key.properties` and fill it in. Git ignores it.
3. Raise the number after the `+` in `version:` in `pubspec.yaml`, because Google Play takes each one only
   once. When the part before it changes, change `appVersion` in `lib/ui/features/settings_page.dart` too.
4. Build the file to upload, `build/app/outputs/bundle/release/app-release.aab`:

       flutter build appbundle --release

A phone with a test build has to uninstall it before the store version, because the two are signed with
different keys. Its downloads go with it.

iPhone: the project in `ios/` is set up (background audio, photo access, icons) but has never been
built, because that needs a Mac with Xcode. There: `flutter build ios`, then choose a team in Xcode.

## Tests

    flutter test

The pictures for Google Play are drawn from the same screens: `STORE_PICTURES=/some/folder flutter test test/store`.

`test/support/stand_in.dart` answers like the real services, with a quiet tone in place of recitations.
The same stand-in runs as a server for an emulator, and can be told to be slow or to fail:

    dart run tool/stand_in_server.dart
    flutter run --android-project-arg=cleartext=true \
      --dart-define=MP3QURAN_V3=http://10.0.2.2:8787/api/v3 --dart-define=MP3QURAN_V4=http://10.0.2.2:8787/v4 \
      --dart-define=QURANPEDIA=http://10.0.2.2:8787/v2 --dart-define=SUPABASE_URL=http://10.0.2.2:8787 \
      --dart-define=SUPABASE_PUBLISHABLE_KEY=stand-in

`PICTURES=/some/folder flutter test test/ui` keeps a picture of every screen.

## Where the code is

- `lib/domain`: rules with no Flutter in them, the same as the website's (`src/lib` there), so saved
  data means the same in both.
- `lib/data`: services, files on the phone, downloads, player, account.
- `lib/ui`: `core` for looks and words, `features` for the screens.

`lib/ui/core/site_strings.dart` is made from the website's words by `tool/strings_from_site.mjs`.

## Accounts

Email and password, the same accounts as the website. The links in the sign-up and password mails open
the website at https://quran.elshaibi.com, which finishes there; then sign in to the app. That address stands in
`lib/config.dart`, and Supabase must list it among its redirect addresses, or it uses its own site address instead.
