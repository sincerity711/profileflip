<p align="center"><img src="../Resources/AppIcon.png" width="104" alt="My Profiles"></p>

<h1 align="center">My Profiles</h1>

<p align="center">A native Chrome and Edge profile switcher for macOS.<br>
<a href="../README.md">简体中文</a> · Preview 0.4.1 · Simplified Chinese interface</p>

![My Profiles with fictional accounts](preview.png)

Press **⌘K** to find a browser by email, username or website. Switch to a running window from the menu bar, or pin its **MP ·** shortcut to the Dock. Each environment uses the Default profile in a separate browser data directory. The app does not enumerate every built-in profile under one directory.

## Install from source

Use macOS 14 or later with Apple Command Line Tools and Chrome or Edge installed.

```sh
git clone https://github.com/sincerity711/my-profiles.git
cd my-profiles
Scripts/install.sh
```

The installer builds and signs the app locally. It opens the new app in `~/Applications` and preserves any existing installation. To build without installing, run `Scripts/build.sh`. Run `Scripts/test.sh` for local smoke tests.

## First launch

Review the discovered directories and select the ones to manage, or press **⌘N** to create an empty environment. You can import bookmarks and selected preferences once from the same browser. Removing an environment leaves its browser data in place. Press **⌥⌘Q** to quit the manager completely.

Each card previews up to three accounts. Select **历史** to review previous entries and use the trash button to remove an individual record. Deleting a record leaves browser cookies and website sessions intact.

## Privacy and limitations

My Profiles refreshes local hints for managed profiles using browser account information, site caches and cookie metadata. It does not read the password database or cookie values. Website changes and stale caches can produce incomplete or incorrect results. The label **身份待确认** means the site may have a session but the account identity is unknown. Check the website before acting.

Account labels are stored locally in an unencrypted SQLite database under `~/Library/Application Support/My Profiles/`. Choosing a Google destination sends the selected email to Google as an `authuser` parameter.

Running app icons are experimental. Pin only the generated **MP ·** shortcuts. Opening a browser clone directly can launch the main profile.
