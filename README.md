# 🍊 Clementine

A cute little family kitchen app for **Windows and Android**: pantry, recipes, a meal calendar,
and a shopping list that fills itself in. All data lives in a **private GitHub repo**,
so it's free, needs no server, and syncs between everyone's devices.

## What it does

| Tab | What you do there |
| --- | --- |
| **Today** | See today's meals. Tap ✓ when you've cooked one and its ingredients come out of the pantry; say how many servings are left over and they go to the fridge for 3 days. **On the table** shows everyday items (yogurt, cheese, za'atar…) and leftovers: one tap uses a portion. Also shows what you can cook, what's coming up and which essentials need restocking. A small 🎤 lets you add things by voice. |
| **Plan** | A month calendar. Tap a day, then **+**, then a recipe (2 taps). **✨ Plan my week** fills the empty meals with suggestions based on what's at home, what expires soon and your favourites. Swap or drop any of them, then plan them all at once. Long-press or right-click a meal to skip it, move it, or remove it. |
| **Recipes** | Photos, ingredients, steps, tags. Filter by **Ready to cook**, meaning everything is already in the pantry. **Add recipes** (🔗 button) from a link, or by pasting or choosing a **JSON or CSV file**: recipes saved from websites, exported from other apps, or written by an AI. The window has a ready-made **AI prompt** to copy (in the app's language) with clear rules, so any AI chat answers in exactly the right format. Several recipes at once open a checklist, where ones you already have are unticked. On Android you can also share a recipe page to Clementine. In the editor, every ingredient and step has a drag handle to **reorder** it and a ✏️ that opens **one window for everything**: for an ingredient, its name and translation, picture, amount and unit (or *to taste*), and which **pantry item** it uses (handy when the recipe says *fresh basil leaves* and the pantry says *Basil*); for a step, its text. Delete lives inside that window, so nothing disappears by accident (and there's Undo). **Cook** opens a step-by-step view: the screen stays on, times in the steps become one-tap timers, and a **servings** control at the top (½, 1, 1½, 2, 3…) scales every amount in a form you can measure (½ cup, 225 g, 6 tsp → 2 tbsp). A planned meal's **Start cooking** opens it at that meal's servings. **Settings → Export all recipes as PDF** makes a neat recipe book: one page per recipe with its photo, ingredients and steps (saved to Downloads on Windows, opened right away). The ☑ button (or a long-press on a card) selects **many recipes at once**: select all, invert, then favourite, tag, set servings, export as JSON, remove photos or delete them together, with one Undo. **Photos** in that bar takes a pile of pictures (or a whole folder on Windows) and matches each to a recipe by its file name (`chicken_curry (2).jpg`, `ChickenCurry.png` and `كاري_الدجاج.jpg` all find *Chicken curry*); check the matches, then they are shrunk and uploaded in batches. |
| **Pantry** | One box does both search and add. Type `2 kg flour` and press Enter, or **scan a barcode** (Android). A new barcode asks once for name and pack size (product details come from Open Food Facts); after that every scan adds that pack size automatically. Give two products the same name, e.g. a 400 g and a 200 g ketchup both called *Ketchup*, and they become one item: 600 g of Ketchup. The hidden **Products linked** list at the bottom of the item shows and edits every barcode, original name and pack size. The ⚙ button on each row opens a quick **adjust** window (Empty / ¼ / ½ / ¾, a percentage slider, −/+ or type it); the ± toggle in the header switches every row to plain −/+ for fast edits. Items that run out move to a foldable **Out** group at the bottom. Removing an item (from its window, with confirmation; there's no swipe-to-delete) keeps its linked products, so scanning one of them, or adding the same name again, brings it back. Each item can have a photo or a preset picture, a best-before date, ⭐ **Always keep stocked** (with a restock level) and **On the table**. |
| **Shop** | Built automatically from the planned meals minus what's in the pantry, plus ⭐ essentials below their restock level, plus extras you add. Nothing is bought or added for you: tap an entry to set **how much** and **in which unit** to buy. For example, bread counted in pieces at home but bought as *3 packs*: say once that *1 pack = 5 pcs* and the app remembers it. Then tap **Add to pantry** (3 packs → +15 pcs). The circle just ticks it off as in the cart. **Go shopping** opens a big in-store checklist; **Done** puts the ticked entries into the pantry. |

**Multiple languages**: tap the 🌐 language button (on the first screen or in Settings) and pick a language from the little menu. Right-to-left languages flip the layout.
- You can type amounts and names in any supported language, for example `2 kg flour` or `half a kilo rice`.
- Food names are **stored once, in a common form**, so the family's pantry, recipes and shopping list always match. Each person sees them in their own language, whatever language they were typed in.
- Every name field (pantry item, recipe name, each ingredient) has a small 🌐 button. It opens a field for the same name in another language. Leave it empty and the app fills it in; type it yourself and the app learns the word for the whole family.
- Hundreds of common foods and dishes are built in. Names nobody has translated yet, for example ones typed offline, are translated online **before each push to GitHub** (pull → translate → push). Each translation is then saved on the item and added to the shared family dictionary.

**Offline first**: the app opens and works fully without internet, including the automatic shopping list in the supermarket. Changes are saved on the device right away. When the connection returns, the app pulls GitHub, merges and pushes, much like `git pull` and `git push`:
- An item changed on only one side takes that side's version.
- An item changed on both sides is merged field by field. Pantry amounts merge **additively**: if Mom used 200 g offline and Dad bought 1 kg, the result is +800 g.
- Deletions sync across devices.
- Recipe photos are downloaded ahead of time so they show offline too.

In **Settings → Meals we plan**, pick which meals you actually plan (e.g. only lunch). Planning, suggestions and reminders follow that choice.

**Android extras**: a home-screen widget (today's meals, shopping count, quick add and voice) and long-press app shortcuts (Add to pantry, Go shopping, Scan, Voice).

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

### 🤖 AI assistant access (MCP, Windows)

**Settings → Windows → AI assistant access (MCP)** (off by default) runs a small [MCP](https://modelcontextprotocol.io) server inside the app, so an AI assistant on the same PC can read and fix your data: list, create, update and delete recipes; read and correct pantry items; see and change the meal plan; read the shopping list and add to it; teach translations.
- It listens on `http://127.0.0.1:47231/mcp` only (this computer; the port can be changed) and needs a key. The key is never shown on screen; it comes inside the copied setup, so keep that private.
- **Copy setup for Claude Code** gives a command to paste in a terminal:
  `claude mcp add --transport http clementine http://127.0.0.1:47231/mcp --header "Authorization: Bearer <key>"`.
  **Copy JSON config** gives an `mcpServers` block for other apps that support HTTP servers. Apps that only start local programs (stdio) can reach it through a bridge such as `npx mcp-remote`.
- Every change goes through the app like a tap: it syncs to the family and shows a 🤖 message with **Undo**. Deleting marks things removed, as in the app.
- **Make a new key** cuts off every assistant set up with the old one. The server stops when the switch is off or the app quits.

## Tech

- **Flutter** (one Dart codebase, native on both platforms)
- **GitHub Contents API** used as the database: `data/pantry.json`, `recipes.json`, `plan.json`, `shopping.json`, and photos in `images/` (many photos at once go up as one commit per batch via the Git Data API)
- **Offline first**: a local JSON cache plus the last-seen GitHub version (the merge base). Changes push about 3 s after an edit, and the app syncs again whenever the connection comes back (`connectivity_plus`). Merging is 3-way, per item and per field.
- **Multilingual**: `core/dictionary.dart` (food words across languages, plus words the family has learned, synced in `data/dictionary.json`), `i18n.dart` (UI strings), and `core/units.dart` (parses digits, units and number words in each language). Fonts are bundled, so nothing is downloaded at runtime.
- `flutter_local_notifications` (scheduled by the OS), `workmanager` (Android background), `window_manager` + `tray_manager` + `launch_at_startup` (Windows)

```
lib/
  main.dart, app.dart, globals.dart, theme.dart, models.dart
  i18n.dart  UI strings, dates, units per language
  core/      units.dart (parsing, conversion), dictionary.dart (food translations), emoji.dart
  data/      github.dart (API), store.dart (state + 3-way merge sync), translator.dart, settings.dart
  services/  notifications.dart, background.dart (Android), desktop.dart (Windows tray), photo_match.dart (file name → recipe, photo shrinking),
             recipe_pdf.dart (recipe book PDF), mcp_server.dart (local MCP server for AI assistants)
  ui/        today, plan, recipes, recipe_detail, recipe_editor, pantry, shopping, settings, setup, sheets, kit
tool/        setup.ps1, make_icons.mjs
test/        parser, merge and full-screen render tests (every language)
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
