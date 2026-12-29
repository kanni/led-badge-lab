# Third-party software in LED Badge Flasher

LED Badge Flasher itself is under the MIT License of this repository (see `LICENSE` at the top of the repository).

## wchisp

Release builds of the app carry **wchisp 0.3.0**, the tool that talks to the badge's bootloader over USB. It sits at `Contents/Resources/wchisp` inside the app.

- wchisp is a separate program. The app starts it as a child process and reads what it prints. No wchisp code is part of the app's own program.
- It is an unmodified build of the published source, made with `cargo install wchisp --version 0.3.0 --locked` (see `scripts/build_mac.sh`).
- wchisp is licensed under the **GNU General Public License, version 2**. The full text is in `wchisp-LICENSE.txt` next to the tool.
- Its source code:
  - https://crates.io/crates/wchisp/0.3.0
  - https://github.com/ch32-rs/wchisp
- The release that offers the app also offers `wchisp-0.3.0-source.crate`, the same source package that the tool was built from. It is a gzip-compressed tar archive.

wchisp is written by Andelf and the ch32-rs contributors. It comes with no warranty.

The wchisp program also contains the libraries it was built with, among them libusb (GNU Lesser General Public License 2.1, https://github.com/libusb/libusb) and Rust crates under the MIT and Apache 2.0 licences. Their exact versions are listed in the `Cargo.lock` file inside the wchisp source package, and cargo downloads their sources from crates.io.

You may replace the bundled tool with your own build of wchisp. If the app finds no tool inside itself, it uses a wchisp installed in `~/.cargo/bin`, `/opt/homebrew/bin` or `/usr/local/bin`.
