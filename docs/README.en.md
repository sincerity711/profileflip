<p align="center"><img src="../Resources/AppIcon.png" width="104" alt="My Profiles"></p>

<h1 align="center">ProfileFlip</h1>

<p align="center">A native Chrome and Edge profile switcher for macOS.<br>
<a href="../README.md#english">Project home</a> · <a href="USAGE.md">中文手册</a> · Preview 0.6.0 · English and Simplified Chinese</p>

![My Profiles with fictional accounts](preview-en.png)

Press **⌘K** to find a browser by email, username or website. Switch to a running window from the menu bar, or pin its **MP ·** shortcut to the Dock. Each environment uses the Default profile in a separate browser data directory. The app does not enumerate every built-in profile under one directory.

## Install from source

Use macOS 14 or later with Apple Command Line Tools and Chrome or Edge installed.

```sh
git clone https://github.com/sincerity711/profileflip.git
cd profileflip
Scripts/install.sh
```

The installer builds and signs ProfileFlip locally. The app appears as `~/Applications/My Profiles.app` on your Mac. Existing installations are preserved. To build without installing, run `Scripts/build.sh`. Run `Scripts/test.sh` for local smoke tests.

## Update an existing installation

Run `Scripts/build.sh` from the updated source directory. Press **⌥⌘Q** to quit My Profiles, then use Finder to replace the installed app with `.build/My Profiles.app`. If you move the manager, choose **Edit Name or Icon** from each profile’s menu and click **Save** to refresh its shortcut.

## First launch

The interface follows macOS by default. Press **⌘,** or click the gear in the sidebar. In **Settings → Language** (设置 → 语言), choose **System Default**, **English** or **简体中文**. The change takes effect immediately and is remembered on this Mac. It leaves profile names, shortcuts and website content unchanged.

<img align="right" src="editor-en.png" width="345" alt="New Profile with browser, name, badge and color options">

Review the discovered directories and select the ones to manage, or press **⌘N** to create an empty environment. You can import bookmarks and selected preferences once from the same browser. Removing an environment leaves its browser data in place. Press **⌥⌘Q** to quit the manager completely.

Each card previews up to three accounts. Select its title to see all entries read from the browser.

Use **⌘W** to close the window or **⌘Q** to keep My Profiles in the menu bar. Select a profile there to open it or bring its window forward.

<br clear="right">

## Find and switch accounts

Open **Account Index** or press **⌘K** to search by email, username, website, domain, or profile name. My Profiles refreshes managed profiles at launch, after you add a profile, when its browser opens or quits, and about every two minutes. Refreshing does not launch a browser or contact the sites.

| Label | What it means |
| --- | --- |
| Chrome account | Chrome lists this Google email locally. A website may have signed out since then. |
| Local session | The site has a local session marker. An email or username from the site’s cache may be out of date. |
| Identity unknown | A session may exist, but no single account could be identified. Open the website to check. |

For Google accounts, choose **Open as…** to open Gmail, Gemini, Google Account, or Google Drive. Confirm the active account on the page.

## Import bookmarks and extensions

After adding a browser’s main profile, you can copy HTTP and HTTPS bookmarks, bookmarks bar settings, and Home button preferences when creating another profile in the same browser. Bookmark URLs may contain private parameters.

For an existing profile, open its details and choose **Import from** under **Extensions**. Select the extensions, click **Open Store Pages**, and confirm each installation in the destination browser. The importer skips duplicate extension IDs and leaves extension settings and private data in the source profile.

## Privacy and limitations

My Profiles refreshes local hints for managed profiles using browser account information, site caches and cookie metadata. It does not read the password database or cookie values. Website changes and stale caches can produce incomplete or incorrect results. A locked database or missing file permission can temporarily hide entries.

Account results and extension lists live only in memory. Each refresh replaces the previous results. The manager ignores old labels and saves only launcher configuration to SQLite. Choosing a Google destination sends the selected email to Google as an `authuser` parameter.

Launcher configuration lives in `~/Library/Application Support/My Profiles/profiles.sqlite`. New browser directories are under `~/Library/Application Support/Chrome Profiles/` or `~/Library/Application Support/Edge Profiles/`. Keep these files and screenshots containing real email addresses private.

Running app icons are experimental. Pin only the generated **MP ·** shortcuts. Opening a browser clone directly can launch the main profile.
