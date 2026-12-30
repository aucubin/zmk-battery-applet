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
sudo apt install libgtk-3-dev libayatana-appindicator3-dev libdbus-1-dev pkg-config
# Fedora
sudo dnf install gtk3-devel libayatana-appindicator-gtk3-devel dbus-devel pkgconf
```

Then build and run:

```sh
cargo build --release
./target/release/zmk-battery-applet
```

Running the applet also requires BlueZ and a compatible tray; see [Linux setup](README.md#linux-setup) in the README.

## Checks

CI runs these on every push to `main`, on version tags and on pull requests:

```sh
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
```

## Releasing

From an up-to-date `main` without uncommitted changes:

```sh
scripts/release.sh 0.2.0           # update Cargo.toml and Cargo.lock, commit and tag v0.2.0
scripts/release.sh --push 0.2.0    # the same, then push main and the tag
```

The two can also be run one after the other to check the commit before pushing it. `--push` also pushes any other
unpushed commits on `main`. Pushing the tag makes CI build and publish the GitHub release and update the Homebrew tap.

The script does not run the [checks](#checks) and ignores untracked files, so look at both first.

If something goes wrong:

- **The push is rejected** because `main` changed on `origin`: run `git pull --rebase`, then
  `scripts/release.sh --push --force 0.2.0`. `--force` moves the local tag to the rebased commit.
- **CI fails after the push:** rerun the failed jobs, or fix the problem and release a new version. Tags that are
  already on `origin` are never overwritten.
