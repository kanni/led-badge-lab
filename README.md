# LED Lab for iPhone and iPad

The LED function lab as an app that sends its patterns straight to a Bluetooth LED badge (44 x 11). It works offline. It sends patterns only and never changes the badge's firmware.

Needs iOS 16 or later. The code was written without a Mac, so the first build may need a fix. If it fails, the log under **Actions** says why.

## 1. Build it on GitHub

1. Put the contents of this folder at the top level of a GitHub repository, with `main` as the main branch. The hidden `.github` folder must be included. If your upload leaves it out, use **Add file > Create new file**, name it `.github/workflows/build-ipa.yml` and paste the content.
2. A push to `main` starts a build. You can also open **Actions > Build IPA > Run workflow**.
3. When it is done, the file `LEDFunctionLab-unsigned.ipa` is under **Releases > Latest build**. Each build replaces it.

In a private repository, builds use up your included Actions minutes, and macOS minutes count for more than Linux ones. Changes to the README alone do not start a build.

## 2. Install it with siboot

The IPA is unsigned, so iOS will not open it directly. [siboot](https://github.com/FrizzleM/siboot) signs it with your own Apple Account and installs it, on the iPhone itself.

1. In Safari, sign in to GitHub, open the repository's **Releases** page and download `LEDFunctionLab-unsigned.ipa`. It lands in Files, under Downloads.
2. Set up siboot as its own page describes, including Developer Mode and its Loopback connection. Then type `siboot` in a-Shell.
3. On the **Install** tab, choose the IPA from Files and tap **Install**.
4. The first time, trust your Apple Account in **Settings > General > VPN & Device Management**.

siboot can also install from a link, but only if anyone can open that link. For a private repository, use Files.

With a free Apple Account the app stops opening after 7 days. Refresh it before then under **My apps** in siboot, which keeps its data. To update, install the new IPA the same way without deleting the app. iOS allows three apps signed with a free account at a time.

siboot asks for your Apple Account password. Only enter it in siboot from the official `FrizzleM/siboot` repository.

**Other ways:** SideStore, AltStore and Sideloadly can install the same IPA, also with the 7 day limit.

## 3. Send a pattern

1. Turn the badge on and briefly press its top button, so that it shows the Bluetooth symbol.
2. In the app, choose **Patterns** or **3D**, pick a preset and tap **Send to badge**. The first time, allow Bluetooth.
3. Keep the app open until it says "All packets sent." How long it takes depends on the connection. Without pauses, a full animation should need well under half a minute.

This replaces every message on the badge. If the app finds more than one badge, or is not sure it is one, it asks you to choose.

If no badge is found, press the top button again, hold the badge close, and close other apps that may be connected to it. If the badge shows garbled frames, tap **Save** beside the send button and set **Sending** to **Careful**. Do not raise the 8192 byte limit in `BadgePacket.swift`: a larger upload can permanently damage the badge.

## Build on a Mac instead

With Xcode and [Homebrew](https://brew.sh): `brew install xcodegen`, then `bash scripts/build_ipa.sh` for the IPA. To run it from Xcode, use `xcodegen generate`, open `LEDFunctionLab.xcodeproj`, choose your team under **Signing & Capabilities**, change the bundle identifier to one of your own, and press Run.

## Use a newer version of the web page

`python3 scripts/patch_web.py path/to/index.html` rebuilds the copy in the app. It stops with a message if the page changed in a way it cannot handle. `python3 web-tests/test_page.py` then checks the result (needs Playwright).
