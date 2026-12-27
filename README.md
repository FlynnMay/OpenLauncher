# OpenLauncher

A home screen for Android TV and Google TV that you lay out yourself, from a
browser.

It shows your apps and the TV's inputs as cards, arranged the way you like,
with folders, sidebars, a clock, the weather and what is playing. The TV
serves an editor on your network: open it on a phone or computer and the
changes appear on the TV as you make them.

**Early access.** This is version 0.x. Expect rough edges, and changes that
break things between releases. It is developed against one TCL Google TV;
other devices may behave differently. It is installed by sideloading and is
not on the Play Store.

## What it does

On the TV:

- Lists installed apps with their TV banners, and the TV's inputs (HDMI
  ports, tuner) as cards beside them.
- Everything on screen is a node, and nodes hold other nodes. A node gets its
  behaviour from modules you switch on: a layout (flow, grid, row, column or
  free), scrolling, a place and size, styling, focus, triggers, variables and
  docking. A section is a node with a layout and a heading.
- Visual nodes: text, pictures, icons and meters, plus a clock, the weather
  (from Open-Meteo), now playing, and widgets from installed apps.
- Screens: you can make several and choose which one the launcher starts on,
  or have it start on the last one you used.
- Folders and sidebars dock: they open over the home screen.
- Prefabs: a node you saved to reuse, with variables that each use can set.
  The app card, the clock and the others are prefabs you can edit, and you
  can go back to the original.
- Templates: text, pictures and many settings can read values, such as
  `{{source.label}}`, and a node can be shown or hidden by an expression.
- Actions on a press, a hold or on focus: open an app, switch input, control
  playback, show or hide a folder or sidebar, set a variable, or call a web
  address.
- A menu on holding OK, with Open, App info, Uninstall and Remove, which you
  can change.
- Styling for anything: fills and gradients, borders, corners, padding, text.
- Packs: folders of apps, inputs, prefabs, screens, fonts and icons that add
  to the launcher (see [Packs](#packs)). The Material Symbols icons and the
  launcher's own apps, inputs and prefabs are packs.
- Wallpaper as pictures or looping video, one or several in turn.
- Other apps' notifications, shown in a corner of the screen.
- Takes over the remote's Home button.
- Updates itself from this repository's releases.

From a phone or computer:

- The editor is the launcher itself running in the browser, showing what the
  TV shows, with editing on top. It also has undo and redo (kept across a
  restart of the TV), a tree of everything on screen, and managers for
  uploaded files and packs.
- Three modes: **Edit** changes the layout, **Test** works like the TV with the
  keyboard as the remote, and **Remote** is a remote for the TV: pressing a
  card opens that app on the TV.
- The editor never changes anything itself. Each change is sent to the host as
  an edit, which applies it, saves it and tells every client.

## Requirements

- A TV or box running Android 8.0 or later (API 26), 32- or 64-bit ARM.
- A way to sideload an APK, such as ADB.

## Install

1. Download `openlauncher-<version>.apk` from
   [Releases](https://github.com/FlynnMay/OpenLauncher/releases).
2. Install it on the TV:

   ```bash
   adb connect <tv-address>:5555
   adb install openlauncher-<version>.apk
   ```

3. Open OpenLauncher from the TV's app list.
4. Open **Settings** on its home screen and allow what you want under
   **Permissions**.

### Permissions

OpenLauncher asks for nothing by itself. Each permission is a row in
**Settings → Permissions**: it says whether it is allowed, and pressing it
opens the TV's own screen for it, where you turn OpenLauncher on.

| Permission | What it is for | The TV's screen |
|---|---|---|
| Home button | The remote's Home button opens OpenLauncher. | Accessibility |
| Notifications | Notifications from other apps, and what is playing. | Notification access |

Google TV does not let you choose a different home app. OpenLauncher uses an
accessibility service to catch the Home button and to replace the stock home
screen when it appears. To undo it, turn the service off on the same screen.

Widgets from other apps need the TV's say too. Where the TV has a question
for it, it is asked the first time a widget is placed.

#### When the TV has no screen for it

Some TVs leave these screens out, or do not list sideloaded apps on them.
Each can be allowed from a computer instead, with USB debugging on:

```bash
# Home button: lets OpenLauncher switch its own service on and off. Then
# press Home button in Settings.
adb shell pm grant com.maypoint.openlauncher android.permission.WRITE_SECURE_SETTINGS

# Notifications
adb shell cmd notification allow_listener com.maypoint.openlauncher/com.maypoint.openlauncher.NotificationService

# Widgets from other apps
adb shell appwidget grantbind --package com.maypoint.openlauncher --user 0
```

On Android 13 and later, a TV may grey out these switches for an app
installed from a file until you choose **Allow restricted settings** on the
app's info screen. Installing with `adb install` avoids that.

## Updates

OpenLauncher checks this repository for a newer release shortly after it
starts and once a day.

| Setting | What happens |
|---|---|
| Notify (default) | A notice appears on the TV. Install from **Settings → Updates**. |
| Install | The update installs itself once the launcher is on screen and the remote has been left alone for five minutes. |
| Off | Nothing is checked. **Settings → Updates** still checks when pressed. |

The setting is in the editor, under **Updates**, where you can also check and
install from the browser.

Updates are installed by the TV's own installer. Depending on the Android
version it installs straight away or asks you first, and the first time it
may ask you to allow OpenLauncher to install apps. The download is checked
against the size and hash the release states, and only a newer copy of
OpenLauncher signed with the same key is installed. The launcher opens again
when it is done.

Updating from 0.1.0, which installed through the TV's debugging service,
works where its automatic setup had been run. Otherwise install the new
release the way you installed the first one; `adb install -r` keeps your
layout.

## Customising

Open **Settings** on the home screen and choose **Customise from your
phone**. Scan the QR code, or type the address it shows, on a device
connected to the same network. The page asks for the **pairing code** the TV
is showing; enter it once and that browser stays paired.

The page shows your TV screen as it is and follows changes made on either
side. A switch at the top chooses between **Edit**, **Test** and **Remote**.

In Edit, drag things from the list onto the screen, drag them to move them,
and select one to change its settings. With nothing selected, the panel holds
the launcher's own settings: wallpapers, screens and the startup screen,
values, prefabs, packs, the hold-OK menu, notifications and updates.

In Test, the page behaves like the TV: click, or use the arrow keys and
Enter. In Remote, it drives the TV.

## Packs

A pack is a folder, or a `.zip` of one, that adds things to the launcher
without changing the app. It can hold:

- nodes for apps, inputs and values (the clock, the weather),
- prefabs and screens,
- sources, which fetch data from the TV or from a web address, and generators,
  which turn a source into one node per item,
- variables the user fills in, including secrets such as a token, and the
  sign in a source uses,
- fonts, icon sets and pictures.

The launcher's own apps, inputs, clock, weather and menu prefabs are in the
built in **System** pack, and the Material Symbols icons are in the
**Material** pack. They differ from a pack you add only in that they cannot
be deleted; edits you make are kept apart and can be reverted.

Packs are managed in the editor under **Packs**: install a `.zip`, fill in a
pack's variables, see why a pack failed to load, and remove one. The weather
card picks its own place, and falls back to the System pack's when left
empty.

Pack files are JSON (comments are allowed) and each names a schema in
`schemas/` in its `$schema` line, for autocomplete and checking in an editor.

## Security

The editor needs a pairing code. The code exists only while **Customise from
your phone** is open on the TV, changes each time, and pairing locks for a
growing time after five wrong tries. A paired browser keeps a cookie (for up
to 400 days), and the TV's API needs it; paired browsers are listed in the
editor under **Devices**, where one can be removed. Requests whose `Host` is
not the TV's own address are refused.

The connection is plain HTTP, so anyone who can watch your network traffic
could read it or take the cookie. Use it on a network you trust.

The page is only reachable while OpenLauncher is on screen.

## Known limitations

- Some TVs (TCL among them) do not start the Home button service at boot.
  With the `WRITE_SECURE_SETTINGS` grant above, OpenLauncher reconnects it
  when opened after a restart; without it, switch the service off and on in
  the TV's settings.
- An app cannot force stop another. **App info** in the menu opens the TV's
  screen that can.
- While the Home button is taken over, long-pressing Home does not open the
  Google TV dashboard.
- The layout can only be edited from the editor, not on the TV.
- Notifications are only shown while OpenLauncher is on screen.
- Widgets from other apps are shown but cannot be selected with the remote,
  and ones that need their own setup screen are not supported.
- A layout saved by a newer release is not read by an older one.

## Building from source

Needs Flutter 3.47 or later and the Android SDK.

```bash
flutter pub get
tool/build_for_release.sh
adb install -r apps/tv/build/app/outputs/flutter-apk/app-release.apk
```

`tool/build_for_release.sh` zips the built-in packs, builds the editor for
the web, then builds one APK for 32- and 64-bit ARM. `tool/build_for_dev.sh`
does the same as a debug build for 32-bit ARM.

### Signing

A build is signed with the key described in `apps/tv/android/key.properties`, which
is not kept in git:

```properties
storeFile=/absolute/path/to/your.jks
storePassword=...
keyAlias=...
keyPassword=...
```

Without that file the Android debug key is used. Android only installs an
update signed with the same key as what is installed, so a build of your own
cannot replace an official release, or the other way round, without
uninstalling first.

### Releasing

1. Set the version in `apps/tv/pubspec.yaml` and in
   `packages/domain/lib/save/app_version.dart`. A test holds them equal.
2. Commit, then tag it and push the tag:

   ```bash
   git tag v0.2.0
   git push origin v0.2.0
   ```

`.github/workflows/release.yml` then runs the checks, builds, signs with the
key in the repository's secrets (`KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`,
`KEY_ALIAS`, `KEY_PASSWORD`) and publishes the release with its APK. Installed
launchers find it from there.

Versions are plain `X.Y.Z`. Publish releases as normal releases: one marked
as a pre-release is not seen by the launcher.

## Glossary

The words the code, the packs and the editor use, one meaning each. Issue #48
moves the code to these words; until it is done, older code may still use the
words in the last column.

### The tree

| Word | Meaning | Example | Replaces |
|---|---|---|---|
| Node | Anything in the launcher's tree; its modules decide what it shows and does. | `card-3`, `system:media` | entity, component |
| Module | One part of a node that adds a look or a behaviour, with fields the editor shows. | text, picture, layout, overlay, triggers | |
| Screen | A node at the top of what fills the display, which you can move between. | `home` | |
| Overlay | A node shown over the screen while its open variable is set, floating or docked to an edge. | sidebar, quick actions | dock |
| Prefab | A saved node tree that can be placed many times. | `system:app-card` | |
| Instance | A placed copy of a prefab that stores only what it changes. | `card-3` | |
| Variant | A named alternative version of a prefab. | `app-card@banner` | |
| Override | A change you make to something you didn't author, such as an instance or a pack node. | a renamed app, a custom icon | names, icon overrides |
| Pack | An installable bundle that is itself a node, holding nodes, prefabs, sources, generators, fields and assets. | system, material, homeassistant | |
| Generator | Makes one child node of its pack for each row a source returns. | apps: `os://apps` rows become app nodes | |
| Document | The whole file the host keeps, everything you changed: a shared library plus each client's screens. | | save, config, launcher config |

### Values

| Word | Meaning | Example | Replaces |
|---|---|---|---|
| Variable | A named value on a node, with an access level; runtime variables are never saved. | `launcher.wallpaperEvery`, `sidebar.open` | node data, setting, runtime vars |
| Address | The path to a node or a value inside it. | `pack:node/child#module.field` | |
| Expression | A small formula inside double braces. | `{{row.banner ? 'banner' : 'icon'}}` | |
| Template | Text that contains expressions. | `Now: {{system:media.title}}` | |
| Resolver | The one piece of code that turns an address into its current value. | | value provider, scope lookups, node value provider |
| Source | Where values or rows come from: the web, the device (`os://`) or the launcher (`launcher://`). | `os://apps`, `https://…/api/states` | endpoint, feed |
| Field | The typed description of a value, which decides the input the editor shows for it. | a colour, a location, a choice | field spec, premade field |

### Doing

| Word | Meaning | Example | Replaces |
|---|---|---|---|
| Trigger | An event on a node that runs a list of steps. | press, hold, focus, blur, reveal, hide | |
| Action | A named list of steps a node offers to others. | open, info, uninstall | |
| Step | One thing to do: run a node's action, or call an operation. | `{"do": "open", "node": "{{self.app}}"}` | act |
| Operation | Something the launcher itself can do, at an `os://` or `launcher://` address. | `os://apps/launch` | |
| Handle | A grip on one place in the document, found by address; each call changes the document at once. | `doc.find('card-3#text').set('size', 18)` | slice |
| Edit | What a document's handles did: the only way to change it, sent and undone as one step. | | command, edit slice |
| Slice edit | The part of an edit done at one place in the document. | | |
| History | The list of edits that undo and redo walk through. | | command log |

### Running it

| Word | Meaning | Example | Replaces |
|---|---|---|---|
| Host | The program that keeps the document, packs and secrets, takes every edit and tells each client. | inside the TV app, or on a PC, Pi or Docker | server, config server |
| Client | Anything that shows or edits the launcher and connects to a host. | Lounge TV, a phone, a VIDAA page, the editor | |
| Link | How a client reaches its host: local when the host is in the same app, network otherwise. | | TV API, TV link |
| Protocol | The messages a link carries, such as edits, revisions, device reports and fetches. | | |
| Pairing | The one time step that lets a client talk to a host and gives it a name. | | |
| Device report | What a client tells its host about its device, so the editor can preview it. | installed apps, TV inputs, permissions | |

### The code

| Word | Meaning | Example | Replaces |
|---|---|---|---|
| Domain | The package of plain Dart rules and data shapes, with no Flutter. | | |
| Engine | The Flutter package every client runs: nodes, packs and areas, without knowing what device it's on or where its host is. | | |
| Kernel | The part of the engine every area relies on: host link, node registry, resolver, actions, operations, sources and runtime variables. | | |
| Area | One launcher feature in its own folder, registered by a single file. | overlays, apps, screens | operations manager |
| Service | The code in an area that does what its operations declare. | | |
| Capability | Something a device may offer, written as an interface. | Apps, Inputs, NowPlaying | launcher platform |
| Adapter | One way to provide capabilities: Android, or fake for tests. | | |
| App | A thin program that picks areas, adapters and a link, then starts the engine or the host. | tv, editor, host, phone, vidaa | |
| Module view | The widget code that draws one module. | | drawer |
| Form | The editor panel for one module, generated from its fields unless it needs custom work. | | module editor, settings |

Words that are not used: entity, component, endpoint, feed, act, command,
config, setting, pack setting, dock, drawer, media, platform, node data,
operations manager, kind, server, remote adapter, save. **Layout** means only
the module that arranges children (cells, line, free); the saved screens are
part of the document. **Scope** stays inside the resolver.

## A host of its own

The TV keeps its screens, packs and settings itself, and needs nothing else.
The same host can also run on a PC, a Pi or in Docker, with the TV connected
to it. A TV can then be reset without losing anything.

```bash
docker build -t openlauncher-host -f apps/host/Dockerfile .
docker run -p 8080:8080 -v openlauncher:/data openlauncher-host --name my-pc
```

Without Docker, build the packs and the editor first, then run it:

```bash
dart run tool/build_packs.dart
tool/build_editor.sh release
dart run apps/host/bin/host.dart ~/openlauncher --assets apps/tv/assets
```

It prints its address and a pairing code. On the TV, open Settings, then Host,
and enter both. The editor is at the same address. `--name` is a name the host
is reached by when that is not one of its own addresses, as in Docker.

Every TV connected to one host shows the same screens for now.

## Development

```bash
dart analyze
dart test test
(cd packages/domain && dart test)
(cd packages/engine && flutter test)
(cd packages/links && flutter test)
(cd apps/editor && flutter test)
(cd apps/tv && flutter test)
```

```
apps/
  tv/          the TV launcher, with a host inside it; android/ has the Kotlin
  editor/      the web editor
  host/        the host on its own
packages/
  domain/      plain Dart: nodes, modules, fields, variables, templates,
               styles, packs, edits, and saves with their migrations
  protocol/    plain Dart: what a host and its clients tell each other
  host/        plain Dart: keeps the document, packs, secrets and files, takes
               every edit, fetches from the web, and serves the API
  capabilities/  what a device may offer, as interfaces
  engine/      what every client runs: kernel/ (node registry, resolver,
               actions, operations, sources), areas/ (one folder for each
               feature) and view/ (what is drawn)
  links/       how a client reaches its host: in the same app, or by network
  adapters/    a device behind those interfaces: android, and fake for tests
  testing/     what the tests of several packages share
packs/         the built in packs, as folders: material (icons) and system
               (the apps, inputs and prefabs the launcher starts with)
schemas/       JSON Schemas for pack files, made by tool/build_schemas.dart;
               a pack file names one in `$schema` for autocomplete and checks
tool/          build scripts
test/          the walls between the packages
```

A package may only use the ones below it, and `domain`, `protocol`, `host` and
`capabilities` never use Flutter. `test/architecture/package_walls_test.dart`
holds both.

A feature is an `Area`: its operations, its sources, what runs beside it, what
it adds to the device report and what it draws over the app, registered by one
file in `engine/lib/areas/`. The kernel never names an area. An
app lists the areas it runs. Nothing outside the domain and the host looks
inside a pack: use `Pack` and `Packs`.

After editing the bridge to Kotlin, make it again:

```bash
cd packages/adapters/android
dart run pigeon --input pigeons/launcher_api.dart
```

The saved document carries a format version (`v`) and the release that wrote
it (`app`). To change the saved format, add a rule to the newest step in
`packages/domain/lib/save/migration.dart`, or a new step with a higher
`saveVersion` once that step's release is out.

Debug builds are very slow on the 32-bit x86 Android TV emulator. Use a
release build there.

## Licence

No licence has been chosen yet, so for now all rights are reserved.
