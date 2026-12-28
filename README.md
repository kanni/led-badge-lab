# LED Lab for iPhone and iPad

Makes looping animations and still images for a 44 x 11 Bluetooth LED badge and sends them straight to it. Choose a flowing pattern, a spinning 3D wireframe or a text in one of 18 pixel fonts, change it step by step, then tap **Send to Badge**. It works offline. It sends pictures and text only and never changes the badge's firmware.

Version 3 is a native SwiftUI app. Needs iOS 17 or later. It installs over versions 1 and 2 and takes over the designs you kept there.

## 1. Build it on GitHub

1. A push to `main` starts a build. You can also open **Actions > Build IPA > Run workflow**.
2. The build runs the unit tests first, then makes the IPA.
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
2. In the app, choose **Patterns**, **3D** or **Text** at the top, pick a preset and tap **Send to Badge**. The first time, allow Bluetooth.
3. Keep the app open until it says "All packets sent."

This replaces every message on the badge. If the app finds more than one badge, or is not sure it is one, it asks you to choose.

If no badge is found, press the top button again, hold the badge close, and close other apps that may be connected to it. If the badge shows garbled frames, open the **More** menu (the circle with three dots) and set **Sending** to **Careful**.

The same menu keeps a design, shares it as a Badge Magic file, and copies it for the web badge editor. **My Designs**, at the top left, holds what you kept.

For text, the four tiny fonts are 5 LEDs high, so they also fit on two lines or at double height. **Scroll** lets the badge move the text itself, so it can be up to 200 characters long. The other movements are animations of at most 40 frames. Common emoji such as ❤️ and ⭐ turn into small symbols.

Do not raise the 8192 byte limit in `BadgePacket.swift`: a larger upload can permanently damage the badge.

## Build on a Mac instead

With Xcode and [Homebrew](https://brew.sh): `brew install xcodegen`, then `bash scripts/build_ipa.sh` for the IPA. To run it from Xcode, use `xcodegen generate`, open `LEDFunctionLab.xcodeproj`, choose your team under **Signing & Capabilities**, change the bundle identifier to one of your own, and press Run.

## For developers

- `App/Sources/Engine` draws the frames and writes the badge formats. It uses Foundation only.
- `Tests` compares it with golden data in `Tests/Fixtures`, which was exported from the web version's JavaScript: every frame of every preset, 300 further designs, formulas, and the bytes sent to the badge. Run the tests with **Product > Test** in Xcode.
- `scripts/make_fonts.py` makes `FontData.swift` from open fonts. Their licences are in `App/FontLicenses.txt`, which the app shows under **Font > Font Licenses**.
- `App/Sources/Bluetooth` finds the badge and sends the data.
- A development build opened with `-demo <screen>` shows one screen with fixed content. `scripts/screenshots.sh` uses this to take simulator screenshots.
