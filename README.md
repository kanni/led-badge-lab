<p align="center"><img src="docs/icon-round.png" width="128" alt=""></p>

# LED Lab

**Animations, 3D shapes and text for a 44 x 11 Bluetooth LED badge, made on your iPhone or iPad.**

<p align="center">
  <img src="docs/patterns.gif" width="700" alt="Six moving patterns on LED badges">
</p>

LED Lab is a native SwiftUI app that works like a small instrument: the badge at the top, a display you draw on, a row of knobs and a few keys. Pick a starting point, shape it, stack up to four layers, and tap **Send**. It works offline, needs no account, and needs iOS 17 or later.

<p align="center">
  <img src="docs/screens/home.png" width="24%" alt="The first screen with a pattern">
  <img src="docs/screens/home3d.png" width="24%" alt="The first screen with a 3D cube">
  <img src="docs/screens/text.png" width="24%" alt="The first screen with a text">
  <img src="docs/screens/presets.png" width="24%" alt="All presets with moving previews">
</p>

## Features

### Patterns

Draw one wave with your finger and the app sweeps it over the badge as lines, rings, rays, a spiral and more. The display shows the wave, the field it makes, and the level above which the LEDs light. Five knobs set shape, size, amount, speed and angle; six keys add mirror, twist, ripple, pulse, invert and the output style.

Vortexes, plasma, kaleidoscopes and more: 26 presets, each built from up to six functions. Change the size, amount, speed and symmetry, or open a function and write your own formula. The signal scope shows how a formula turns into LEDs.

<p align="center">
  <img src="docs/screens/layer.png" width="24%" alt="One function of a pattern with its faders">
  <img src="docs/screens/scope.png" width="24%" alt="The signal scope">
</p>

### 3D shapes

<p align="center">
  <img src="docs/solids.gif" width="700" alt="A cube, a heart, a planet, a tunnel, a spring and a cube in front of a plasma">
</p>

22 shapes that spin, swing, tumble, bounce or fly towards you. Turn them by dragging, show up to five copies, and put a pattern behind them.

<p align="center">
  <img src="docs/screens/adjust3d.png" width="24%" alt="Turning a 3D shape by dragging">
  <img src="docs/screens/shapes.png" width="24%" alt="The 3D shapes">
</p>

### Text

<p align="center">
  <img src="docs/text.gif" width="700" alt="Text that scrolls, waves, types, blinks and shows on two lines">
</p>

- **18 pixel fonts** that fit 11 rows: tiny, monospaced, proportional and big.
- **Two lines** or **double height** with the tiny fonts, which are 5 LEDs high. **Double width** with every font.
- **Seven movements:** still, scroll, word by word, roll up, typewriter, wave and blink.
- Accents work, and common emoji such as ❤️ and ⭐ turn into small symbols.

**Scroll** lets the badge move the text itself, so it can be up to 200 characters long. The other movements are animations of at most 40 frames.

<p align="center">
  <img src="docs/screens/textTwo.png" width="24%" alt="Text on two lines">
  <img src="docs/screens/presetsText.png" width="24%" alt="The text styles">
</p>

### Custom firmware

A badge with the [lean firmware](https://github.com/kanni/led-badge-firmware) can do more, and the app uses it. Nothing changes for a badge with the firmware it came with.

- **Long animations:** up to 1395 frames in place of 40. Texts that type, roll or go word by word play to their end, and **Frames** under **MORE > Edit in Detail… > Time** goes all the way up.
- **Shades:** the **SHADES** key gives every LED of a pattern one of 16 levels of brightness, with soft edges in place of on and off. For a 3D shape, **BACKDROP** has a third state that dims the pattern behind it. An animation with shades holds up to 465 frames.
- **Live:** the **LIVE** key next to **TEXT** turns the badge into a small display that follows the phone. **START** connects, and the badge keeps following until **STOP**.
  - **Camera:** a frame on the picture marks the part the badge shows: drag to move it, pinch to zoom. Knobs set brightness, contrast and the number of shades (16, 4 or 2), keys flip the camera and freeze the picture.
  - **Subtitles:** the badge shows what you say, as a line of text that follows your voice. The app listens with the microphone the phone is using, so with earphones in it is theirs, and recognises speech on the device where your language allows it. Choose the font, the speed and the language; the line moves out after a few quiet seconds.
  - **Doom:** play Doom in the app, and the badge shows a strip of the game's picture as you play. LED Lab holds no game data, so the first time press **FILE** and choose a game file from the Files app: `DOOM1.WAD` of the shareware version, `DOOM.WAD` or `DOOM2.WAD` of a game you own, or the free [Freedoom](https://freedoom.github.io). You can also put the file into the **LED Lab** folder that the Files app shows under **On My iPhone**. The pad walks and turns, the keys fire, open doors, step aside and change the weapon, and **MENU**, **OK** and **YES** work the game's own menu. A game controller works too. The frame on the picture marks the strip for the badge, as with the camera. There is no sound. The game pauses when you leave the Live screen and goes on when you come back; to play another game file, close the app and open it again.

The app asks the badge which firmware it runs each time it connects, and follows the answer. **Settings > Badge** shows the choice and lets you change it by hand.

### Layers

A design is a pile of up to four layers, and each layer is a pattern, a 3D shape or a text with its own instrument. Pull the drawer out from under the badge to see the pile: tap a layer to play it, drag it by its grip to reorder, tap the eye to hide it, tap the blend word to switch between on top, add, cut and invert, and swipe it left to copy or delete it. So a text can run over a plasma, or a cube can cut its outline out of a pattern.

<p align="center">
  <img src="docs/screens/layers.png" width="24%" alt="Three layers in the drawer under the badge">
  <img src="docs/screens/library.png" width="24%" alt="The Library with all presets">
</p>

### And also

- A live preview that looks like the badge, with yellow, red, green, blue, purple or white LEDs. The color is for the preview only: the LEDs on the badge keep their own.
- 30 app icons to choose from: five designs in six colors.
- Random designs, undo, and redo by holding **Undo**.
- **My Designs** keeps up to 100 designs, which you can rename, share and open again.
- Export as a Badge Magic file.
- Dark mode, large text, VoiceOver, and a side by side layout on iPad.

<p align="center">
  <img src="docs/screens/settings.png" width="24%" alt="The settings with the LED color and the app icons">
</p>

<p align="center">
  <img src="docs/screens/ipad.png" width="70%" alt="LED Lab on an iPad">
</p>

## Install

The IPA is unsigned, so iOS will not open it directly. [siboot](https://github.com/FrizzleM/siboot) signs it with your own Apple Account and installs it, on the iPhone itself.

1. Set up siboot 2.6 or later as its own page describes, including Developer Mode and its Loopback connection.
2. Copy this command, paste it in a-Shell and press Return. siboot opens with LED Lab ready to sign:

   ```
   siboot install https://github.com/kanni/led-badge-lab/releases/download/latest-build/LEDFunctionLab-unsigned.ipa
   ```

3. Follow siboot's page to sign in and install.
4. The first time, trust your Apple Account in **Settings > General > VPN & Device Management**.

You can also download the IPA from [the latest build](https://github.com/kanni/led-badge-lab/releases/tag/latest-build) in Safari, type `siboot` in a-Shell, and choose the file on the **Install** tab.

With a free Apple Account the app stops opening after 7 days. Refresh it before then under **My apps** in siboot, which keeps its data. To update, install the new IPA the same way without deleting the app. iOS allows three apps signed with a free account at a time.

siboot asks for your Apple Account password. Only enter it in siboot from the official `FrizzleM/siboot` repository.

**Follow new builds:** Add this source in **AltStore Classic → Sources** or **siboot → Tools → Sources**:

```text
https://kanni.github.io/led-badge-lab/altstore.json
```

Install LED Lab from the source. AltStore detects new builds automatically and offers them under **My Apps**. Refreshing a signature alone does not install an update.

**Other ways:** SideStore and Sideloadly can install the same IPA, also with the 7 day limit.

## Send to the badge

1. Turn the badge on and briefly press its top button, so that it shows the Bluetooth symbol.
2. In the app, make a design on the **Create** tab or pick one in the **Library**, and press **SEND** in the middle of the tab bar. The first time, allow Bluetooth.
3. Keep the app open until it says "All packets sent."

This replaces every message on the badge. The app sends pictures and text only and never changes the badge's firmware. If the app finds more than one badge, or is not sure it is one, it asks you to choose.

If no badge is found, press the top button again, hold the badge close, and close other apps that may be connected to it. If the badge shows garbled frames, open the **Settings** tab and set **Sending** to **Careful**.

**Keep** and **Share**, in the frame of the badge, keep a design, share it as a Badge Magic file, and copy it for the web badge editor. **My Designs**, in the **Library** tab, holds what you kept.

## Flash firmware from a Mac

<p align="center"><img src="docs/mac/icon.png" width="96" alt=""></p>

**LED Badge Flasher** is a small Mac app that puts a firmware file (`.bin`) on the badge over USB. It is separate from LED Lab and needs macOS 14 or later.

<p align="center">
  <img src="docs/mac/ready.png" width="32%" alt="LED Badge Flasher with a firmware file chosen and a badge connected">
  <img src="docs/mac/flashing.png" width="32%" alt="LED Badge Flasher writing the firmware, with a progress bar on the drawn badge">
  <img src="docs/mac/done.png" width="32%" alt="LED Badge Flasher after a flash: the drawn badge shows DONE">
</p>

**Get it:** download `LEDBadgeFlasher-mac.zip` from [the latest build](https://github.com/kanni/led-badge-lab/releases/tag/latest-build), open the zip and move the app to your Applications folder.

**First launch:** the app is not notarized by Apple, so macOS will not open it with a double click the first time. On macOS 15 and later, try to open it once, then go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. On macOS 14, right-click the app and choose **Open**.

**Flash:**

1. Choose the `.bin` file for your board, or drop it on the window. The firmware files are in the releases of [led-badge-firmware](https://github.com/kanni/led-badge-firmware/releases): one for the USB-C badge, one for the Micro USB badge.
2. Press **Flash Badge**.
3. Put the badge into flashing mode. The app waits for it, does the rest and says when it is done.
   - **A badge that already has the custom firmware:** hold **KEY2**, the key next to the USB port, for 3 seconds.
   - **A badge with the firmware it came with:** see below.

#### The first time: getting the badge into flashing mode

The firmware the badge came with has no flashing mode, so KEY2 held for 3
seconds does nothing yet. The chip only starts its bootloader when it powers
up with KEY2 held down, and with the battery soldered on it never powers
down. The board is inside the case, which you have to open. There are two
ways:

1. **Disconnect the battery.** Unsolder one battery wire, hold KEY2 (the key
   next to the USB port) and plug in the USB cable. This is the reliable way,
   and it needs a soldering iron.
2. **Bridge the capacitor C3.** Plug in the USB cable, hold KEY2, and touch
   both ends of C3 for a moment with metal tweezers or a piece of wire. C3
   sits on the power rail of the board: bridging it makes the voltage dip far
   enough that the chip restarts, sees KEY2 held, and starts its bootloader.
   No soldering, but it may take a few tries.

![Where C3 is: next to KEY1 on the Micro USB board, next to the RESET pads on the USB-C board](docs/c3.jpg)

*C3 on the Micro USB board (left) and on the USB-C board (right). Photos from the [FOSSASIA Badge Magic firmware](https://github.com/fossasia/badgemagic-firmware).*

Touch C3 only. The board is live, and bridging the parts next to it can
damage it for good.

When it has worked, a single LED near the middle of the display lights up and
the badge is on USB as `4348:55e0` for about ten seconds. Flash within that
time. Once this firmware is on the badge you never need this again: KEY2 held
for 3 seconds does it.


Connect one badge only, and use a USB cable that carries data. Many cables that come with small gadgets only charge, and the Mac then never sees the badge.

Flashing replaces the badge's firmware. Only use a file that was made for your board.

**Build it yourself:** on a Mac with Xcode and XcodeGen, run `bash scripts/build_mac.sh`. The result is `build/LEDBadgeFlasher-mac.zip`. The app does the flashing with the tool [wchisp](https://github.com/ch32-rs/wchisp), and the script builds it into the app if [Rust](https://rustup.rs) is installed. Without Rust the app is built without the tool and uses a wchisp that you installed yourself, for example with `cargo install wchisp`.

## Build it yourself

**On GitHub:** a push to `main` that changes the app (`App/`, `Tests/`, `project.yml` or `scripts/build_ipa.sh`) puts `LEDFunctionLab-unsigned.ipa` under **Releases > Latest build**. If a work branch has already built and tested the same app files (see **For developers**), that IPA is used. Otherwise the app is tested and built again. In both cases the **Build IPA** run number becomes the patch version (for example, run 42 turns `3.3` into `3.3.42`), so clients that only compare app versions can see updates. You can also open **Actions > Build IPA > Run workflow**. Other changes, such as the README, the web page, the Mac app or the workflows, do not start a build. In a private repository, builds use up your included Actions minutes.

**GitHub Pages:** Set **Settings → Pages → Source** to **GitHub Actions**. The **Publish homepage and app source** workflow publishes `docs/` with `altstore.json` generated from the latest released IPA after successful main builds and homepage changes. Run it manually to publish an existing release without rebuilding.

**On a Mac:** with Xcode and [Homebrew](https://brew.sh): `brew install xcodegen`, then `bash scripts/build_ipa.sh` for the IPA. To run it from Xcode, use `xcodegen generate`, open `LEDFunctionLab.xcodeproj`, choose your team under **Signing & Capabilities**, change the bundle identifier to one of your own, and press Run.

## For developers

- `App/Sources/Engine` draws the frames and writes the badge formats. It uses Foundation only.
- `Tests` compares it with golden data in `Tests/Fixtures`, which was exported from the web version's JavaScript: every frame of every preset, 300 further designs, formulas, and the bytes sent to the badge. Run the tests with **Product > Test** in Xcode.
- `scripts/make_fonts.py` makes `FontData.swift` from open fonts. Their licences are in `App/FontLicenses.txt`, which the app shows under **Font > Font Licenses**.
- `design/icons` holds the programs that draw the app icons, and `scripts/install_icons.py` puts the finished pictures into the app.
- `App/Sources/Bluetooth` finds the badge and sends the data.
- `App/Sources/App/Features.swift` lists the tabs, and `App/Sources/Create/Kinds` the kinds of layer; a tab or a kind is added or left out there.
- `App/Sources/Components` holds the keys, lamps, faders, displays, the tab bar and the top bar that the screens are built from; `-demo components` shows them all on one screen. No screen uses system lists, sliders or switches.
- `design/wireframes` draws quick wireframes of screens from a short description in `screens.py`: `python3 wire.py out && node render.js out/sheet.html out/sheet.png`.
- A push to a `claude/...` branch that changes the app starts **Branch preview**: it builds and tests the app, takes the simulator screenshots, and puts the IPA and the screenshots in the `branch-preview` prerelease. Merge such a branch into `main` without further changes to the app files and **Build IPA** reuses that tested IPA instead of building again.
- The Mac app compiles the files of `Components` that `Mac/project.yml` lists, so those must also build for macOS.
- `App/Doom` holds the Doom engine, in C, and `LabDoom.c`, which runs it on its own thread and hands its pictures to `App/Sources/Live/DoomFeed.swift`. The engine can not be started twice in one run of the app.
- Do not raise the 8192 byte limit in `BadgePacket.swift`: a larger upload can permanently damage the badge.
- A development build opened with `-demo <screen>` shows one screen with fixed content. `scripts/screenshots.sh` uses this to take simulator screenshots.

## License and credits

The code is under the [MIT License](LICENSE). The fonts in `App/Sources/Engine/FontData.swift` are not: seven are under the SIL Open Font License, seven under the permissive notice of Adobe and Digital, and four are in the public domain. Keep `App/FontLicenses.txt` with any copy of them.

The fonts are bitmaps made from Tiny5, Micro 5, Silkscreen, Bitcount, Press Start 2P, Jersey 10, Terminus and the X Window System fonts. Their authors and licences are in [App/FontLicenses.txt](App/FontLicenses.txt).

The Doom engine in `App/Doom/engine` is [doomgeneric](https://github.com/ozkl/doomgeneric), which is under the GNU General Public License 2. With it inside, the app as a whole, and so the IPA, is passed on under that licence; the source is this repository. [App/Doom/DoomLicense.txt](App/Doom/DoomLicense.txt) has the licence and what was changed. The app holds no game data. Doom is a trademark of id Software, and LED Lab is not connected to id Software.

LED Badge Flasher for the Mac carries the separate program wchisp, which is under the GNU General Public License 2. Its source and licence are named in [Mac/THIRD-PARTY.md](Mac/THIRD-PARTY.md).

LED Lab is an independent project. It is not connected to any badge maker or to Badge Magic.
