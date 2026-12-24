# xxMac

[简体中文](README_zh-CN.md) | English

xxMac is a lightweight, native macOS productivity toolkit built with SwiftUI + AppKit. Launch apps, arrange windows, search your clipboard, manage tasks, and automate everyday actions from your menu bar or a global hotkey.

The status menu uses color-coded SF Symbols for Launcher, Clipboard History, Todo, LockJob, Input Sources, Settings, and Quit.

**macOS 13+** · Desktop widgets on macOS 14+ · English / 简体中文 / 繁體中文

[Quick Start](#quick-start) · [Default Hotkeys](#default-hotkeys) · [System Permissions](#system-permissions)

## At a Glance

<p align="center">
  <img src="docs/images/feature-overview-en.png" width="960" alt="xxMac feature overview: launcher, clipboard, Todo, window management, snippets, shortcuts, browser search, calendar, Finder tools, LockJob and recommendations">
</p>

## Feature Reference

<details>
<summary>Expand the complete feature reference</summary>

| Capability | Description | Similar / Alternative |
| --- | --- | --- |
| Recommendations | A three-column catalog in the settings window. Select Recommendations, choose a remotely defined category such as Tools or Websites, then browse entries in a tiled or list layout and open their links. The catalog loads from a configurable Cloudflare-hosted HTTPS JSON file; entry icons can use HTTPS image URLs. | - |
| Launcher | Open a translucent overlay with a global hotkey to search apps, run window commands, and pick clipboard history. The panel reacts immediately after hotkey modifiers are released so rapid first-character input is preserved, and closes as soon as an app launch is submitted without waiting for the target app to finish starting. Supports recent action history, keyboard paging, custom background color, opacity, content size, and window width/height. The panel can be dragged by its background and remembers its last position. | Alfred / Spotlight |
| Launcher Calculator | Type arithmetic expressions such as `4+8`, `(2+3)*4`, or `-3.5/2` directly in the launcher search field to see live results, then press Return to copy the result. | Alfred Calculator / Spotlight |
| App Quick Launch | Bind independent hotkeys to selected apps. Supports launch, activate, hide, and toggle behavior. Uses the shared global hotkey registration with an Accessibility-authorized event listener fallback when Carbon events are unavailable. Recording temporarily pauses app hotkeys and restores them afterward. | Thor |
| Input Sources [opt-in] | Automatically switch input sources per app, website, or browser address bar. Supports remembered app choices, a non-activating indicator, direct/cycling shortcuts, and quick rules from the status menu. | Input Source Pro |
| Window Management | Quickly move the current window to the left/right half, top/bottom half, four corners, center, maximize, resize, or move it across displays. Direction actions always select the corresponding half, including when starting from a corner; size is applied before the final position to avoid resize-induced displacement. Requires authorization in System Settings > Privacy & Security > Accessibility; after repackaging or moving the app, remove the old app authorization and add the current app again. | ShiftIt |
| Finder Quick Look | Select a Spring Boot `.imports` file in Finder and press Space to read it as text. | macOS Quick Look |
| Finder Unlock for Editing | Right-click a locked or read-only file you own, such as an attachment copied from WeChat, and choose **Unlock for Editing**. | macOS Finder |
| Extensions | Install, enable, or remove signed local extension packages under Settings > Extensions. Extensions can provide settings and launcher actions. | — |
| Finder Paste Operations | Press `Command + Shift + V` outside Finder to paste paths for files or folders copied in Finder. With the optional Image to File or Text to File switches enabled under Clipboard > Paste Operations, the same hotkey in Finder saves a raw clipboard image as PNG or plain text as a UTF-8 file in the current folder. Copied files are ignored while Finder is frontmost, so they are never converted or typed back into Finder. | Copy Path / Path Finder |
| Chinese Calendar | Provides a top-right status bar entry, with Chinese lunar calendar, holidays, solar terms, week numbers, and configurable status bar icon styles. An empty day uses a compact placeholder; a fixed-height, independently scrolling Todo list below the month grid shows tasks due on the selected day (today by default), with quick add, complete/reopen, move to tomorrow, and an Open Todo shortcut. Date dots indicate pending tasks. Use arrow keys to move by day/week, ⌘←/→ to change months, and the pin button or ⌘P to keep the popover open. Click the year/month heading to open two scrolling wheels and confirm a jump to another month (1900–2100). In Simplified and Traditional Chinese, click the status bar calendar’s almanac summary for a date card, full activity lists and traditional details. Settings > Calendar > Almanac shares the selected date with Month and also supports direct date selection. The almanac uses bundled offline data. Lunar dates are calculated automatically by the system; festival rules and solar-term/New Year’s Eve tables are bundled resources. Annual holidays and compensatory workdays are configured separately in `Resources/calendar_holidays.json` (`1` = workday, `2` = holiday), following the government’s annual announcement; missing years do not receive inferred holiday arrangements. | CalendarX |
| Shortcut Capture | Records which app receives a shortcut, helping locate shortcut conflicts. | Shortcut Detective |
| Todo | Open an independent resizable window for local tasks. It includes a dedicated 2 x 2 Eisenhower matrix, fixed All/Today/status views, user-defined lists in the sidebar, card and list layouts, and an expandable three-column Todo/In Progress/Completed board. Lists can be created, renamed, and deleted; deleting a list keeps its tasks and makes them unassigned. Tasks support title, notes, list selection, direct four-color quadrant selection, minute-precision deadline, search, editing, archive/permanent delete, status rollback, and drag-and-drop ordering across quadrants or status columns. Task title font size is configurable under Settings > Todo > General. Completed tasks stay visible in their quadrant with strikethrough styling. | Microsoft To Do / TickTick / Trello |
| Todo Desktop Widget | On macOS 14 or later, add the medium or large xxMac Todo widget from the desktop's Edit Widgets gallery. It includes every incomplete, unarchived task. Settings > Todo > Widget provides a 9–13 pt font size, with 10–7 tasks per medium page or 25–18 per large page depending on the selected font size, ordered by Today (overdue and due today), In Progress, then Todo. Use the header arrows to browse every page, complete a task directly from the widget, or click elsewhere to open the Todo window. Use Show Desktop, including F11 when configured for that action, to view it on the desktop. | WidgetKit / TickTick Widget |
| Clipboard History [disabled by default] | Records text and image clipboard items, persists them with SQLite, and supports search, preview, paste-back, favorites, and pinned favorites. Search matches both prefixes and middle substrings, including OCR text and literal symbols. Searching from History merges matching Favorites into the results and removes duplicate records. The panel opens on History, the second tab, by default. Use Tab / Shift+Tab to switch between Favorites, History, Text History, Image History, and Snippets. Text History shows and searches only copied text, excluding images and their OCR results. Selecting Image History writes `img` into the search field and shows only images. Press Command+Space on a selected image to enlarge its original in an app-managed screen-level preview; plain Space remains available for extending the search query. The preview supports trackpad pinch-to-zoom and panning. At 1x, drag the image to move the preview anywhere on screen; when zoomed in, drag or scroll to inspect the image. Press Command+Space or Escape to close only the image preview and keep the clipboard panel open. Command+Return favorites the selected History, Text History, or Image History item. Command+Delete removes the selected item from the current History, Text History, Image History, or Favorites list; a favorited item removed from History remains available in Favorites. In Favorites, the red star removes an item from Favorites and the pin button pins or unpins it within the Favorites list. Favorited records are protected from automatic and manual history cleanup until removed from Favorites. Large text previews show only the first part while paste-back keeps the full content; images above the configured threshold get thumbnail previews; local OCR is enabled by default and stores recognized image text as searchable metadata. | Clipboard manager |
| Snippets | Provides Alfred-style snippet categories, entries, and keyword search. Open the search panel with a global hotkey, select an entry on the left, preview it on the right, then press Return to type it into the frontmost app and copy it to the system clipboard. | Alfred Snippets |
| Quick Shortcut Search | Trigger web searches from the launcher with custom keywords and URL templates. Typing an exact keyword keeps matching apps visible; adding a space enters shortcut-only mode. Shortcuts can also be pinned into launcher results for Google, Baidu, and similar search entries. | Alfred Web Search |
| Quick Shortcut Scripts | Run local command scripts from launcher keywords. Scripts support no-input, `{query}` single-argument, and `argv` multi-argument modes. They run after input remains stable for about 400 ms, so continuous typing only executes the latest pending input. Complex scripts can live under the configuration folder's `quick/` directory. | Alfred Workflows |
| Browser Search | Use `bm` to search bookmarks and `bh` to search history in the current Chrome/Edge profile. The browser and both keywords are configurable under Search > Browser Search. | Alfred Browser Bookmarks |
| Update Checks | Check GitHub Releases manually or automatically on a daily, weekly, or monthly schedule from About. The GitHub Releases URL shown in About is clickable and opens in the default browser. Automatic checks default to weekly and stay silent; when an update is available, the red launcher button opens the Sparkle installer. Enable “Automatically install updates and restart” in About to download signed updates, replace the installed app, and immediately relaunch. The installation switch defaults to off. | Sparkle |
| LockJob | Cover all displays and prevent system sleep while Claude, Codex, builds, downloads, and SSH sessions continue running. Shows the time and a random Cloudflare message or locked custom text, and supports Touch ID or local password unlock. | Screen cover |
| Localization | Includes resource structure for Simplified Chinese, Traditional Chinese, and English. | - |
| Charge Only | Enable the bundled Charge Only extension under Settings > Extensions. With the built-in screen active, turn on Charge Only to temporarily disconnect one external display while keeping USB-C power. The switch starts off. Turn it off to restore the display. Choose the xxMac icon’s right-click menu (default) or left-click calendar panel in the extension’s settings. | — |

</details>

## Screenshots

<p align="center">
  <img src="docs/images/003.png" width="49%" alt="">
  <img src="docs/images/004.png" width="49%" alt="">
</p>

<p align="center">
  <img src="docs/images/005.png" width="49%" alt="">
  <img src="docs/images/006.png" width="49%" alt="">
</p>

<p align="center">
  <img src="docs/images/007.png" width="49%" alt="">
  <img src="docs/images/008.png" width="49%" alt="">
</p>

<p align="center">
  <img src="docs/images/009.png" width="49%" alt="">
  <img src="docs/images/010.png" width="49%" alt="">
</p>

<p align="center">
  <img src="docs/images/image.png" width="45%" alt="">
</p>

## 友情链接
- [亚洲规模最大的大模型 API 网关之一，全球规模仅次于 OpenRouter](https://www.orcarouter.ai/ref/ref_d47b119eebf4f9e2efd8)也长期提供免费模型使用

## Input Sources

Open **Settings > Input Sources** to configure automatic switching, app rules, website rules, indicators, and shortcuts. Automatic switching and indicator triggers default to off.

- App rules display the app icon, name, policy, and source in a compact single row. They can select a fixed source, remember manual choices, or keep the current source. Fixed rules run on context changes and do not repeatedly override a manual selection.
- Website and address bar rules support Chrome, Edge, and Safari and require Accessibility permission. Priority is address bar > first matching website rule > app rule > default policy. Match an exact domain, domain and subdomains, or a URL prefix with a path boundary. Missing permissions or an unreadable URL fall back to app rules; unavailable input sources keep the current source and show a warning.
- The address bar applies its input source once each time it gains focus. Any manual choice stays in effect while the address bar remains focused. Returning to the page reapplies the page rule, or restores the previous source when no rule specifies one. Browser queries run in the background, only while rules need the frontmost supported browser. Stale replies are discarded.
- Indicators can appear on input-source changes, app switches, or a left-button hold. They use a white rounded panel with dark text and an outlined checkmark circle (green by default). Customize pointer/fixed-screen position, checkmark color, size, abbreviation, and duration. They do not take focus or block clicks. Automatic indicators are suppressed inside xxMac windows; the explicit Preview Indicator button remains available. The indicator reports the system input source; internal Chinese/English modes in third-party IMEs may not be exposed.
- Record a shortcut and select one source for direct switching or several to cycle in selection order. Internal shortcut conflicts preserve the previous binding. The status menu provides pause, manual source selection, and quick app/website rules. Pause affects automatic switching only.
- The existing launcher English preference remains under General > Language and takes priority while the launcher is open. Modifier-only shortcuts, punctuation replacement, per-app function-key modes, persistent caret indicators, and terminal-program rules are outside this version.

## Default Hotkeys

| Hotkey | Action |
| --- | --- |
| `Control + Option + Space` | Open or close the launcher |
| `Control + Option + Command + ←/→/↑/↓` | Move the current window to the left/right/top/bottom half |
| `Control + Option + Command + 1/2/3/4` | Move the current window to one of the four corners |
| `Control + Option + Command + C` | Center the current window |
| `Control + Option + Command + M` | Maximize the current window |
| `Control + Option + Command + F` | Toggle fullscreen |
| `Control + Option + Command + =/-` | Enlarge or shrink the window |
| `Control + Option + Command + N/P` | Move to the next/previous display |
| `Control + Option + Command + L` | LockJob: cover the displays and keep work running |
| `Control + Option + Command + X` | Open Snippets search |
| `Command + Shift + V` | Paste copied Finder paths, or run enabled image/text-to-file operations in Finder |
| `Command + Option + T` | Open or close the independent Todo window |

All of these hotkeys can be changed in the settings window. xxMac checks window, common, app-launch, clipboard, and Snippets hotkeys together and rejects duplicate combinations inside the app. Launcher text keywords use a separate conflict namespace.

After searching for an app, use `Up`/`Down` or `Page Up`/`Page Down` to select a result, then press `Return` to open it. Arithmetic expressions such as `4+8` and `(2+3)*4` show a live result that can be copied with `Return`. Holding `Command` changes the selected app action to `Reveal in Finder`. Holding `Option` changes it to `Copy Name`, which copies the displayed app name with `Return`; when both are held, `Command` takes precedence. The launcher records recently executed apps, window commands, quick shortcuts, browser bookmarks/history results, and calculator results, keeping up to 100 entries by default; this can be adjusted or cleared under Search > General. With an empty query, pinned quick shortcuts remain visible, and pressing a direction key switches the result list to recent action history while showing the selected action's complete input in the search field. Both web-search shortcuts and command-script shortcuts are included; command scripts are recorded only when the debounced execution actually starts, so canceled intermediate input is not stored. Browser bookmark/history searches such as `bm liba` are also saved when the launcher closes, even if no result was opened; selecting that history entry restores the search. Opening a browser result separately records its URL for replay. Clipboard history and Snippets are never added to launcher action history.

Browser Search initially selects Chrome or Microsoft Edge from the macOS default browser and can then be overridden in settings. xxMac uses the most recently used profile recorded in Chromium `Local State`; this release does not merge profiles or expose profile selection. Type `bm query` for bookmarks or `bh query` for history, or enter only the keyword for unfiltered candidates. Both keywords are configurable and cannot duplicate each other or an enabled Quick Shortcut. Return always opens the result in the browser selected in xxMac.

While an input method is composing text in Launcher, arrow keys select its candidates. After confirming the text, arrow keys select Launcher results again.

## Quick Start

Requirements:

1. macOS 13 or later.
2. Xcode Command Line Tools or Xcode.
3. A Swift 5.9-compatible toolchain.

Run in development:

```bash
swift build
swift run xxMac
```

Bundle as an `.app`:

```bash
make build
# Equivalent: bash bundle_app.sh
```

`make build` asks whether to include Intel support. Press Return, enter `n`, or wait 30 seconds to build for the current Mac only. Enter `y` for a Universal 2 app (Apple silicon and Intel). Set `INCLUDE_INTEL=1` or `0` to skip this question. Packaging requires full Xcode for the Todo widget. The script checks the bundled Mach-O binaries before signing.

After bundling, the script asks whether to replace `/Applications/xxMac.app` and requires an explicit `y/yes` or `n/no`. Returns queued during the build, blank lines, and invalid answers do not skip confirmation. End-of-input (EOF) safely skips installation. Enter `y` or `yes` to close the running xxMac, replace the installed app, re-register the Todo widget extension, restart the widget service and Notification Center to refresh available sizes, and reopen xxMac automatically. Use `INSTALL_TO_APPLICATIONS=1 bash bundle_app.sh` to explicitly skip the prompt and replace it automatically.

Build both release disk images:

```bash
make publish
# Alias: make deploy
# Equivalent: bash publish_dmg.sh
```

The release script first prints the current version recorded in `Sources/xxMac/Info.plist`, then prompts for the release version. The version is written back to `CFBundleShortVersionString` and `CFBundleVersion`, the latest update date is written to `XXLastUpdated`, and the release build automatically includes both architectures. It creates `xxMac-VERSION.dmg` (Universal 2) and `xxMac-VERSION-intel.dmg` (Intel only).

After entering the version, choose whether to publish a GitHub Release. When enabled, the script checks `gh auth status`, prompts for a release title, and opens a temporary Markdown file in `${VISUAL:-${EDITOR:-vi}}`. After the editor exits, the script previews the release notes; enter `e` to edit again, `y` to accept them, or `n` to cancel GitHub publishing while continuing the local DMG build. Set `EDITOR='code --wait'` to use VS Code. The script builds and verifies both DMGs, generates the signed update ZIP and `appcast.xml`, then shows all four assets in the final summary before uploading them together with `gh release create`. Update generation failure stops publishing. Run `gh auth login -h github.com` first when authentication has expired. The script does not run `git commit` or `git push`; if the numeric release tag does not already exist, GitHub creates it from the latest default branch.

`bundle_app.sh` and `publish_dmg.sh` use the fixed signing identity `qbmiller` by default and do not fall back to ad-hoc signing. This helps macOS associate Accessibility permission with a stable app identity and reduces the need to remove and re-add authorization after rebuilding. Set the `SIGNING_IDENTITY` environment variable to temporarily use another certificate.

If you do not have a developer account, macOS may mark the app as quarantined after it is copied to `/Applications`, preventing it from opening. Clear the quarantine attribute before launching:

```bash
xattr -cr /Applications/xxMac.app
open /Applications/xxMac.app
```

To sign with a developer certificate:

```bash
SIGNING_IDENTITY="Apple Development: Your Name (TEAMID)" bash bundle_app.sh
```

## Automatic Update Releases

Sparkle 2.10.1 is pinned to its official SwiftPM binary archive and SHA-256 checksum in `Package.swift`. `bundle_app.sh` embeds and signs the framework, XPC services, and installer helpers. The embedded public Ed25519 key verifies update archives independently of local code signing. The matching private key is stored in the macOS login Keychain under Sparkle account `xxMac`; never commit or ship it.

Run `make publish` or `make deploy` and enter the new version, edit the release notes, and confirm publishing. The command automatically creates both DMGs plus a shared Universal 2 update archive `.build/update-release/xxMac-VERSION.zip` and `appcast.xml` (signed with the `xxMac` Keychain account), and uploads all four assets to the same GitHub Release. No separate update-generation command or manual attachment upload is needed. If you decline publishing, all assets remain local. With `SKIP_BUILD=1`, supply a Universal 2 app matching the release version and build number.

`make prepare-update` remains available for generating only the signed ZIP and feed locally, without publishing. The feed defaults to `https://github.com/qbmiller/xxMac/releases/latest/download/appcast.xml`; archive URLs use the specific version tag. Set `RELEASE_TAG` if the tag differs from the app version. Keep uploading the same feed asset name on every new release.

`SPARKLE_TOOLS_DIR` can override the bundled tools directory. `SPARKLE_KEY_ACCOUNT` selects another Keychain account, and `SPARKLE_PRIVATE_KEY_FILE` selects an externally stored private key instead. `SPARKLE_DOWNLOAD_URL_PREFIX` changes archive hosting. To use another key or feed, rebuild with `SPARKLE_PUBLIC_ED_KEY` and `SPARKLE_FEED_URL`. Back up the signing key securely using the official `generate_keys` tool before moving to another build machine; changing the key without a migration breaks updates for already installed apps.

About retains the existing check schedule and offers a separate automatic-install switch (off by default). When enabled, a scheduled check finding a newer release triggers Sparkle download, signature verification, replacement, and immediate restart. Turning checks off prevents further automatic downloads and immediate restarts. An update already queued by Sparkle can still install when the app next quits. Manual installation remains available through About or the red launcher button. The system can request authorization for protected installation paths. Install a version with this updater manually once before relying on future automatic updates. A successful local build does not publish the feed; download/install/relaunch must also be validated with two different versions in a release environment.

## System Permissions

After the first launch, grant permissions in System Settings > Privacy & Security:

1. Accessibility: required for window management, global hotkeys, and simulated paste.
2. Automation: required for Finder image/text-to-file paste operations and may also be used by app activation, reopening windows, and clipboard paste-back flows. xxMac checks existing Finder permission first, then requests it only when needed from General > Permissions or the first Finder conversion. If it was denied, enable System Settings > Privacy & Security > Automation > xxMac > Finder.

You can check Accessibility authorization under xxMac > General > Permission Settings and use Get Accessibility Permission to open the corresponding macOS settings page.

If window control, global hotkeys, or clipboard paste-back stop working after repackaging, first check whether the app authorized in the system Accessibility list is the `xxMac.app` at the current path. macOS Accessibility authorization is affected by the app path and signing state, so repackaging or moving the app may require removing the old authorization and adding it again.

## Extensions

After installing the bundled app, select an `.imports` file such as `org.springframework.boot.autoconfigure.AutoConfiguration.imports` in Finder and press **Space**. If needed, enable **xxMac Spring Imports** in **System Settings → General → Login Items & Extensions → Quick Look**. On older macOS versions, search System Settings for Extensions.

Open **xxMac Settings → Extensions → Extension Center** to search by name or feature and switch between grid and list views. Extension Center stays at the top of the second column. Select an installed extension below it to configure it. Disabling keeps the entry and its settings. Uninstalling removes the entry. Reinstall bundled extensions from the center or select the original package again for a local extension. Enable it after installation.

Enable **Finder Unlock for Editing** in Extension Center. Some macOS versions label this switch **File Provider** in **System Settings → General → Login Items & Extensions → xxMac**. Right-click a locked or read-only regular file you own and choose **Unlock for Editing**. xxMac clears the Finder lock and restores your write permission as needed. The menu item is hidden for editable files.

Add suffixes such as `.conf, .properties, .config.json` in **xxMac Settings → Extensions → Spring Imports Quick Look** and save. Right-click a matching file in Finder and choose **Services → Preview Text with xxMac**. If the service is hidden, enable it in **System Settings → Keyboard → Keyboard Shortcuts → Services**. The suffix list is stored in `preferences.json` and travels with configuration exports and folder migrations.

In **xxMac Settings → Extensions**, install a local `.xxmacplugin` package signed by the same signing team or identity as xxMac, then enable it. Installed extensions and their enabled state are local to this Mac and are outside configuration folder migration and export. See [extension development](docs/extensions.md) for the package format and API.

## Configuration and Data

- Input source rules, shortcuts, indicator settings, and remembered manual app choices are stored under `InputSourceSettings` and `InputSourceAppMemory` in `preferences.json`. Both are included in configuration export/import and directory migration. Website URLs are inspected transiently; browsing history and typed content are not stored.

- The default configuration folder is `~/Library/Application Support/xxMac`, and it can be changed from General > Configuration. Changing it moves the current preferences, app index cache, clipboard SQLite database, Todo SQLite database, and image cache to the new folder, then removes xxMac data from the old folder.
- The Recommendations page always fetches [`https://cf.xiaomi318.com/xxmac/xxmac.json`](https://cf.xiaomi318.com/xxmac/xxmac.json) when opened and on manual refresh. The last successful response is cached as `recommendations.json` in the configuration folder for offline use. If the remote request fails, the last saved catalog stays visible.
- The repository's [`xxmac.json`](xxmac.json) is the source file uploaded to the `blog` R2 bucket as `xxmac/xxmac.json`. It includes Status Trio, Neat Download Manager, Qingjian, V2EX, and Linux.do. Each category has `id`, `title`, optional SF Symbol `symbol`, and `items`; each item has `id`, `title`, `description`, `url`, and optional HTTPS `iconURL`. To change the catalog later, edit this file and run `make syncjson`; the app needs no rebuild. The command reads the existing `[cfr2]` credentials from `~/.config/rclone/rclone.conf`, installs `boto3` in an ignored `.build/syncjson-venv` on first use, uploads the file, and verifies the stored R2 object.
- LockJob loads [`https://cf.xiaomi318.com/xxmac/lockjob.json`](https://cf.xiaomi318.com/xxmac/lockjob.json) at most once every 7 days after a successful fetch and caches it as `lockjob-messages.json` in the configuration folder. LockJob > Screen Customization previews one cached message; its shuffle button picks another, and Update JSON bypasses the fetch interval. Each time the cover opens, it picks a random message from the cache. Lock Custom Text makes the cover always show the custom text instead. With no cached messages, the custom text is used. Edit the repository's [`lockjob.json`](lockjob.json) array and run `make sync-lockjob` to publish it to the `blog` R2 bucket without rebuilding the app. The cache, preview message, custom text, and lock setting move with the configuration folder.
- The top-right status bar entry is shown by default. If the icon disappears or you want to hide it, use General > Configuration > Show in top-right status bar. The same area includes status bar diagnostics and a Refresh/Recreate button to confirm whether the `NSStatusItem` exists, is visible, and is attached to the system status bar.
- The configuration folder can be local or managed by a sync service such as iCloud Drive or Dropbox, as long as files stay available offline. Avoid system folders, the app bundle, and temporary removable drives.
- Hotkey settings, app quick-launch settings, launcher appearance, overall scale, text size, launcher action history, language preferences (including the off-by-default English input option when opening Launcher), application search and excluded paths, quick shortcuts, browser search, Snippets, calendar preferences, and update-check state are stored in `preferences.json` inside the configuration folder. When enabled, the input option switches to the macOS ABC English input source as Launcher opens. Update checking stores `UpdateCheckFrequency`, `UpdateLastSuccessfulCheck`, and `UpdateAvailableVersion`; `UpdateAutomaticInstallation` stores the installation opt-in. The first-run interval is weekly. Update preferences are included in configuration export/import. Sparkle manages downloads outside the configuration folder, so they do not migrate with it. Launcher action history stores metadata for apps, window commands, quick shortcuts, browser searches and opened bookmark/history URLs, and calculator results; it excludes clipboard history and Snippets. It keeps up to 100 entries by default and can be configured under Search > General. Calendar status bar display defaults to the calendar icon and can be changed to the App icon. First-run defaults are centralized in `Sources/xxMac/AppDefaultSettings.swift`, where comments can document each default switch.
- Finder paste-operation switches and their independent daily image/text counters are stored in `preferences.json`. Both conversion switches default to off. Generated files stay in the selected Finder folder, are not copied into the xxMac configuration directory, and are not included by Export Configuration.
- macOS manages the Finder Unlock extension’s enabled state. The extension passes a one-time request through `~/Library/Application Support/xxMac/FinderUnlock/`. The host deletes the request after reading it and verifies file identity before changing permissions.
- xxMac creates `quick/` inside the configuration folder for complex quick shortcut scripts. Command scripts receive `XXMAC_HOME` for the configuration folder and `XXMAC_QUICK_HOME` for `quick/`, for example `python "$XXMAC_QUICK_HOME/xxx/a.py" {query}`. Web-search shortcut favicons are cached in `quick_icons/` for the settings list and launcher results; deleting a shortcut or changing its website removes the corresponding cached icon.
- App search covers `/Applications`, `/System/Applications`, and `/System/Library/CoreServices` by default, with support for custom search paths. Search > Excluded Paths accepts user-selected directories and omits applications in those directories and all of their descendants from launcher results. Index rebuilds use macOS Spotlight to discover applications first and automatically fall back to directory scanning when Spotlight is unavailable or returns no usable results. The app index cache is stored as `app-search-index.json` in the configuration folder and is validated against existing app bundles before use, so deleted apps, excluded paths, and transient `.app.installing` paths are filtered out. New apps added to these search folders are appended to the existing index, and removed apps are pruned without rebuilding the whole index; Index Applications under General > Configuration performs a manual rebuild. Chinese app names are indexed by original text, full pinyin, and pinyin initials; English app names are also indexed by word initials.
- Browser bookmarks and history remain in Chrome/Edge's own directories and are read locally and read-only. History search creates a uniquely named system-temporary copy and removes it immediately after the query; browser data is not written, exported, or migrated into the xxMac configuration folder.
- The clipboard database, original image cache, and thumbnail cache are stored as `clipboard.db`, `clipboard_images/`, and `clipboard_thumbnails/` inside the configuration folder. Clipboard favorite, favorite-pin, and history visibility state is stored in `clipboard.db`; removing an item from Favorites keeps the underlying history record and clears its favorite pin when the item is still visible in History.
- Calendar Todo uses the same `todo.db` as the Todo window; it creates no duplicate data or extra files. Undated and archived tasks are excluded, and completed tasks are hidden by default. Quick-added tasks are due at 18:00 on the selected day; edit precise times in Todo. Deferring moves the task to tomorrow relative to the action date, preserving its deadline time. Completed-task visibility, selected date, and popover pin state are session-only.
- Todo tasks, custom lists, and task-list assignments are stored locally in `todo.db` inside the configuration folder. The database and its SQLite sidecar files move when the configuration folder changes. Regenerable widget snapshots, widget appearance settings, page state, and pending completion actions stay in `~/Library/Application Support/xxMac/Widget/` and do not move with the configuration folder. The Widget sandbox is granted access only to that dedicated directory. Todo does not implement iCloud or CloudKit sync.
- To add the desktop widget on macOS 14 or later, right-click the desktop, choose Edit Widgets, search for xxMac Todo, and add the medium or large widget. Right-click an existing widget and choose Large to make it taller and show more tasks; macOS controls the fixed widget sizes. Its placement is managed by macOS and is independent of the Todo app window.
- Clipboard history records every non-empty text value that reaches the system clipboard. If a browser or password manager allows a password to be copied to the system clipboard, it will be recorded too. If the page or app does not actually write to the system clipboard, xxMac cannot capture it.
- Export Configuration only exports configurable settings. It does not export Todo tasks, `todo.db`, clipboard history, `clipboard.db`, image cache, thumbnail cache, quick-shortcut favicon cache, or app index cache; use the configuration folder switch for a full migration.
- Image and text conversion use separate daily sequences such as `20260825-001.png` and `20260825-001.json`. Each sequence resets to `001` on a new day and can also be reset under Clipboard > Paste Operations. xxMac does not scan the target folder to restore a counter and never overwrites an existing file; a collision adds a Unix timestamp. Images are always encoded as PNG. Text detection supports JSON, plist, XML, YAML (`.yml`), TOML, INI, and ENV; text without a reliable match is saved without an extension.
- General > Configuration includes a Quit Application button at the bottom and asks for confirmation before quitting.
- The maximum clipboard history count, image cache limit, and clipboard text preview font size can be configured in Clipboard General. Defaults are 1000 items, 500 MB, and 16 pt.
- Image thumbnails are generated only when an image exceeds the configured threshold. The default threshold is 5 MB and can be changed in Clipboard General.
- Image OCR is enabled by default. xxMac uses macOS Vision locally on this Mac and does not upload images. Recognized text is stored in `clipboard.db` as image metadata for clipboard search; Export Configuration does not export OCR history metadata.
- In the settings window, the first column is tool categories with color-coded icons and a current-plan indicator, the second column is feature items, and the third column contains detailed configuration. All users currently see Free; the indicator can switch to VIP after paid membership is introduced.

## Directory Structure

```text
xxMac/
├── Package.swift
├── README.md
├── README_zh-CN.md
├── PACKAGING_GUIDE.md
├── bundle_app.sh
├── publish_dmg.sh
├── Resources/
│   ├── AppIcon.icns
│   ├── *.lproj/
│   └── calendar_*.json
├── Sources/xxMac/
│   ├── xxMac.swift
│   ├── Managers/
│   ├── Models/
│   ├── ViewModels/
│   └── Views/
└── docs/
    └── ARCHITECTURE.md
```

## Common Commands

```bash
swift build
swift run xxMac
bash bundle_app.sh
bash publish_dmg.sh
VERSION=0.0.1 bash publish_dmg.sh
xattr -cr /Applications/xxMac.app
log stream --style compact --predicate 'process == "xxMac"'
codesign -v xxMac.app
```

## Documentation

- `docs/ARCHITECTURE.md`: Project architecture, module responsibilities, runtime flow, data configuration, and future task map.
- `PACKAGING_GUIDE.md`: Packaging, signing, permissions, logging, and hotkey troubleshooting.
