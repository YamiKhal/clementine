# 🍊 Clementine

A cute little family kitchen app for **Windows and Android**: pantry, recipes, a meal calendar,
and a shopping list that fills itself in. All data lives in a **private GitHub repo**,
so it's free, needs no server, and syncs between everyone's devices.

## What it does

| Tab | What you do there |
| --- | --- |
| **Today** | See today's meals. Tap ✓ when you've cooked one and its ingredients come out of the pantry. Also shows what you can cook with what's at home, what's coming up, and what's running low. |
| **Plan** | A month calendar. Tap a day, then **+**, then a recipe (2 taps). Long-press or right-click a meal to skip it, move it, or remove it. |
| **Recipes** | Photos, ingredients, steps, tags. Filter by **Ready to cook**, meaning everything is already in the pantry. |
| **Pantry** | One box does both search and add. Type `2 kg flour` and press Enter. Use the −/+ buttons to adjust amounts, swipe to delete. Set an optional "low" level and a best-before date. |
| **Shop** | Built automatically from the next 7 days of meals minus what's in the pantry, plus anything running low, plus extras you add. Tap an item when you've bought it and it goes into the pantry. Hold an item to set the amount. |

**English / العربية**: tap the 🌐 language button (on the first screen or in Settings) and pick a language from the little menu. The layout flips right-to-left in Arabic.
- You can type in either language: `2 kg flour`, `٢ كيلو طحين`, `نص كيلو رز`, `كيلوين سكر`.
- Food names are **stored in English**, so the family's pantry, recipes and shopping list always match. Each person sees them in their own language: one person types `طحين`, everyone with English sees *Flour*, and everyone with Arabic sees *طحين*.
- Every name field (pantry item, recipe name, each ingredient) has a small 🌐 button. It opens a second field for the name in the other language. Leave it empty and the app fills it in; type it yourself and the app learns the word for the whole family.
- About 330 common foods and Arab dishes are built in. Names nobody has translated yet, for example ones typed offline, are translated online **before each push to GitHub** (pull → translate → push). Both languages are then saved on the item, and the word goes into the shared family dictionary.

**Offline first**: the app opens and works fully without internet, including the automatic shopping list in the supermarket. Changes are saved on the device right away. When the connection returns, the app pulls GitHub, merges and pushes, much like `git pull` and `git push`:
- An item changed on only one side takes that side's version.
- An item changed on both sides is merged field by field. Pantry amounts merge **additively**: if Mom used 200 g offline and Dad bought 1 kg, the result is +800 g.
- Deletions sync across devices.
- Recipe photos are downloaded ahead of time so they show offline too.

Small conveniences:
- Text like "2 kg flour", "1 1/2 cups milk" or "eggs 6" is understood. Units convert automatically (g↔kg, ml↔l, tsp/tbsp/cup).
- Pasting a whole ingredient list or step list into the recipe editor splits it into lines.
- Every destructive action has **Undo**.
- Ingredient emoji and pantry category (Fridge/Produce/…) are guessed from the name.

**Notifications** work while the app is closed:
- a meal reminder at a time you pick for each meal slot (it also tells you if anything is missing)
- an evening "Did you make it?" that opens the cook screen
- a morning pantry check for things that expire soon or are running low
- family updates, e.g. "Mom planned Lasagna for Friday" (Android: a background sync every ~30 min; Windows: while the app is in the tray)

On Windows, closing the window hides it to the tray. Settings has a **Start with Windows** switch (the app starts hidden).

## Tech

- **Flutter** (one Dart codebase, native on both platforms)
- **GitHub Contents API** used as the database: `data/pantry.json`, `recipes.json`, `plan.json`, `shopping.json`, and photos in `images/`
- **Offline first**: a local JSON cache plus the last-seen GitHub version (the merge base). Changes push about 3 s after an edit, and the app syncs again whenever the connection comes back (`connectivity_plus`). Merging is 3-way, per item and per field.
- **Bilingual**: `core/dictionary.dart` (EN⇄AR food words, plus words the family has learned, synced in `data/dictionary.json`), `i18n.dart` (UI strings), and `core/units.dart` (parses Arabic digits, units and number words). Fonts are bundled (Nunito + Tajawal), so nothing is downloaded at runtime.
- `flutter_local_notifications` (scheduled by the OS), `workmanager` (Android background), `window_manager` + `tray_manager` + `launch_at_startup` (Windows)

```
lib/
  main.dart, app.dart, globals.dart, theme.dart, models.dart
  i18n.dart  EN/AR strings, dates, units
  core/      units.dart (parsing, conversion), dictionary.dart (EN⇄AR), emoji.dart
  data/      github.dart (API), store.dart (state + 3-way merge sync), translator.dart, settings.dart
  services/  notifications.dart, background.dart (Android), desktop.dart (Windows tray)
  ui/        today, plan, recipes, recipe_detail, recipe_editor, pantry, shopping, settings, setup, sheets, kit
tool/        setup.ps1, make_icons.mjs
test/        parser, merge and full-screen render tests (EN + AR)
```

## Setup (one time)

1. **Install Flutter** (stable). See https://docs.flutter.dev/get-started/install/windows. You can also clone it:
   `git clone -b stable https://github.com/flutter/flutter.git D:\Development\SDKs\flutter`
   and add `D:\Development\SDKs\flutter\bin` to PATH.
2. **For Android**, install Android Studio (it brings the SDK), then run `flutter doctor --android-licenses`.
   For Windows, Visual Studio with "Desktop development with C++" is needed. You already have VS 2026.
   Windows builds with plugins also need **Developer Mode** turned on: Settings → System → For developers → Developer Mode.
3. From this folder, run:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\setup.ps1
   ```
4. Run it:
   ```powershell
   flutter run -d windows
   flutter build apk --release      # install build\app\outputs\flutter-apk\app-release.apk on phones
   ```

## GitHub (the "database")

1. Create a **private** repo, e.g. `clementine-data`. You can skip this step: the app tries to create it, but that only works if the token is allowed to.
2. Create a **fine-grained token**: github.com → Settings → Developer settings → Fine-grained tokens.
   - Repository access: *Only select repositories* → `clementine-data`
   - Permissions: **Contents: Read and write**
3. In the app, choose **Start fresh**, then paste the token and enter `you/clementine-data`.
4. For other family devices: open **Settings → Invite family** to copy a code, send it privately, and they choose **Join family** and paste it.

> 🔐 The invite code contains the token. Because the token can only touch this one repo,
> the worst a leak can do is read or edit your pantry. If that happens, revoke the token on GitHub and use
> **Settings → Replace GitHub token**.

## Installing on family devices

The latest version is always on this repo's **Releases** page.

- **Android phones**: download `clementine-android.apk` and open it. Android asks once to "allow installs from this source".
- **Windows PC**: download `clementine-windows.zip`, extract it to a folder you can write to (e.g. `%LOCALAPPDATA%\Clementine`, *not* Program Files), then run `clementine.exe`. In Settings, turn on **Start with Windows**.

## Updates (one source for the whole family)

Each app checks this repo's latest GitHub Release when it opens, when it comes back to the foreground, every few hours from the Windows tray, and from the Android background worker.
- When a newer version exists, a banner appears in the app, plus one notification per version.
- On Android, tapping **Update now** downloads the APK and opens Android's install screen.
- On Windows, tapping **Update & restart** downloads the zip, replaces the app folder and restarts.

### Making a release (maintainer)

1. Bump `version:` in `pubspec.yaml` (e.g. `1.2.0+3`; raise **both** numbers).
2. Commit and push.
3. Optionally write `dist/NOTES.md` with what changed (it is shown in the app's update sheet).
4. Run `powershell -ExecutionPolicy Bypass -File tool\release.ps1` to build and check, then run it again with `-Publish` to create the GitHub release.

> 🔑 **Android signing key.** Updates install over the old version only if they are signed with the **same key**.
> The key lives outside git, in `%USERPROFILE%\.clementine\` (`clementine-release.jks` and `key.properties`). A copy of
> `key.properties` sits in `android\key.properties`, and it is gitignored. **Back that folder up** (e.g. to a USB stick or a password manager).
> If it is lost, every phone has to uninstall and reinstall once.

## Notes

- Android 13+ asks for notification permission the first time you connect.
  Some phones (Xiaomi, Huawei, Samsung) need battery optimisation turned off for Clementine so background syncs run reliably.
- Reminders are scheduled 14 days ahead and refreshed whenever data changes, the app opens, or a background sync runs.
