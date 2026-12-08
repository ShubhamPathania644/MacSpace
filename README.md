<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Support/Icon/logo-dark.png">
    <img src="Support/Icon/logo-light.png" alt="MacSpace logo" width="128">
  </picture>
</p>

# MacSpace

A native macOS storage utility (SwiftUI, macOS 14+, Apple Silicon and Intel). It shows what
macOS reports as **System Data** and helps you clean it up safely. The design follows the MacSpace
prototype: every action that was simulated there is real here.

## Install

Works on any Mac running **macOS 14 (Sonoma) or newer**, Apple Silicon or Intel.

### Option 1: one command (quickest)

Open **Terminal** (press ⌘ Space, type `Terminal`, press Return), paste this line and press Return:

```bash
curl -fsSL https://github.com/ShubhamPathania644/MacSpace/releases/latest/download/MacSpace.zip -o /tmp/MacSpace.zip && rm -rf /Applications/MacSpace.app && ditto -xk /tmp/MacSpace.zip /Applications && rm /tmp/MacSpace.zip && open /Applications/MacSpace.app
```

It downloads the latest version, puts **MacSpace.app** in your Applications folder (replacing an
older copy if there is one) and opens it. Run the same line again later to update.

### Option 2: download manually

1. Download **[MacSpace.zip](https://github.com/ShubhamPathania644/MacSpace/releases/latest/download/MacSpace.zip)**
   (or pick a version on the [Releases page](https://github.com/ShubhamPathania644/MacSpace/releases)).
2. Double-click the zip to unpack it, then drag **MacSpace.app** into your **Applications** folder.
3. Open MacSpace. The first time, macOS blocks it because the app isn't signed with a paid
   Apple Developer certificate. To allow it, do one of these (you only need to do it once):
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to MacSpace.
   - Or run this in Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/MacSpace.app
     ```

### After installing

Recommended: give MacSpace **Full Disk Access** so the scan can see everything. Go to
**System Settings → Privacy & Security → Full Disk Access** and turn on MacSpace (the app's
Settings page has a button that opens this screen). See [Full Disk Access](#full-disk-access) for details.

Settings and cleanup history are stored separately on each Mac.

### Uninstall

Drag **MacSpace.app** from Applications to the Trash. To also remove its settings and history:

```bash
rm -rf ~/Library/Application\ Support/MacSpace
defaults delete app.macspace.MacSpace
```

## Build from source

If you'd rather not run a downloaded app, build it yourself; a self-built app opens without the warning.
You need the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/ShubhamPathania644/MacSpace.git
cd MacSpace
./build.sh
cp -R build/MacSpace.app /Applications/
```

## Build & run (development)

Only the Xcode Command Line Tools are needed (`xcode-select --install`).

```bash
./build.sh                                 # → build/MacSpace.app
open build/MacSpace.app
cp -R build/MacSpace.app /Applications/    # optional
```

Read-only terminal tools (they never delete anything):

```bash
build/MacSpace.app/Contents/MacOS/MacSpace --report [--all] [--duplicates]
build/MacSpace.app/Contents/MacOS/MacSpace --find-duplicates <folder>
build/MacSpace.app/Contents/MacOS/MacSpace --snapshot <folder>   # PNG of every screen
```

## Screens

| Screen | What it does |
|---|---|
| Overview | Disk usage bar (macOS / System Data / Applications / Documents / Photos / Other / Available), storage insights, quick actions, **Scan My Mac** |
| System Data Analyzer | Every System Data category with size, location and safety label. Search and filter by safety, size and date. Expand a row to pick items. Protected items are locked |
| Storage Analyzer | Treemap of the disk. Double-click to drill into folders; breadcrumb, search, sort, Reveal in Finder, Move to Trash |
| Application Cleanup | Installed apps with app size, related data and last-used date. Pick the app and/or its related files to remove them. Also lists leftovers of apps you already deleted |
| Cache Cleaner | Cache groups per browser (Safari, Chrome, Firefox, Edge, Brave, Arc), Electron app caches, other app caches, developer tools, temp folders. Cookies, passwords and profiles are never included |
| Large Files | Files and packages ≥ 500 MB / 1 GB / 5 GB in your home folder, plus device backups |
| Duplicate Finder | Groups files with identical contents (size → first/last 64 KB → SHA-256), ignores hard links, suggests which copy to keep, never lets you select every copy |
| Cleanup History | Every cleanup with size, item count and method, stored in `~/Library/Application Support/MacSpace/history.json` |
| Settings | Appearance (System/Light/Dark), safe-first ordering, hidden items, default removal method, duplicate minimum size, Full Disk Access status, device info |

Every cleanup goes through a review dialog: you see the items and the size, choose **Move to Trash**
(default, can be undone) or **Delete permanently**, and get a report with any failures.

## Safety rules

* Only paths inside your home folder and your own temporary folder are removed. The only exceptions are app bundles in `/Applications`, removed through Application Cleanup, and Time Machine snapshots. Both ask for your administrator password when macOS requires it.
* iCloud Drive, CloudStorage, Keychains, Mail, Messages, Photos, Safari data, Cookies, `.ssh` and `.gnupg` are never touched.
* Top-level folders such as `~/Library/Caches` or `~/Documents` are never removed themselves.
* Symlinks are not followed. A path whose parent folders resolve somewhere else is rejected.
* Apple apps and macOS files (`/System`, system logs, swap, macOS update snapshots) are display-only.
* Leftover detection is conservative: if any installed app from the same vendor exists, the folder is kept. Launch agents are flagged only when the program they start is missing.

## Full Disk Access

Grant it in System Settings › Privacy & Security › Full Disk Access so MacSpace can see the Trash,
Safari's cache and other apps' containers. The app is ad-hoc signed, so after a rebuild you may need
to remove it from that list and add it again.
