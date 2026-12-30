# Development

Requires Rust 1.99, pinned in `rust-toolchain.toml`. With [rustup](https://rustup.rs), the right toolchain is
picked up automatically.

## macOS

```sh
cargo build --release
scripts/bundle-macos.sh            # → target/bundle/ZMK Battery.app
open "target/bundle/ZMK Battery.app"
```

Run the app as a bundle: macOS only asks for Bluetooth permission for apps with an `Info.plist`.

## Linux

Install the dependencies:

```sh
# Arch
sudo pacman -S --needed base-devel rustup gtk3 libayatana-appindicator dbus
# Debian/Ubuntu
sudo apt install libgtk-3-dev libayatana-appindicator3-dev libdbus-1-dev libxdo-dev pkg-config
# Fedora
sudo dnf install gtk3-devel libayatana-appindicator-gtk3-devel dbus-devel libxdo-devel pkgconf
```

Then build and run:

```sh
cargo build --release
./target/release/zmk-battery-applet
```

Running the applet also requires BlueZ and a compatible tray; see [Linux setup](README.md#linux-setup) in the README.

## Checks

CI runs these on every push to `main` and on pull requests:

```sh
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
```
