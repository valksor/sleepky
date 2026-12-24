# Changelog

Every release of Sleepky, newest first. Each entry links the commit that added its changelog fragment, and names an outside contributor when that can be shown safely. The release workflow writes this file. Changes that no release has shipped yet are in `changelog/` and not here.

## 0.1.2 - 2026-12-24

### Features

- [`d61d044`](https://github.com/valksor/sleepky/commit/d61d0444d78244e5e8818a63b9aee0af4b10175a) - Each release now also has a disk image. Open it and drag Sleepky to Applications to install the app.

### Improvements

- [`7b6b749`](https://github.com/valksor/sleepky/commit/7b6b749e7c182d84004a555a5c71f1e89c78842d) - The menu bar now shows the Sleepky pillow while the keyboard is on, and still shows a lock while it is off. The app icon is the same pillow without its white tile, and recent versions of macOS put a grey tile of their own behind it.
- [`278440b`](https://github.com/valksor/sleepky/commit/278440b81d05bfa5cad1b98ad5a88080fbac0d9e) - Opening Sleepky again while the keyboard is on now shows its panel. Before, nothing visible happened.

### Fixes

- [`e6e8757`](https://github.com/valksor/sleepky/commit/e6e87579ebe21df8445c16c8bb327d9eec99492e) - A click outside the panel now closes it. Before, only a click on the menu bar icon did.

### Chores

- [`5d035df`](https://github.com/valksor/sleepky/commit/5d035df23725eee94314febc94c96822a1634327) - The wait for Apple's approval of a release also runs on our own Mac, so it no longer waits for a hosted macOS runner.
- [`0a473f5`](https://github.com/valksor/sleepky/commit/0a473f510126c389e4a5642cb7eba6080cfc75c8) - The README now shows a picture of the panel.
- [`5ee7255`](https://github.com/valksor/sleepky/commit/5ee7255f7542452510d49c56f6d115d326138c18) - The app no longer contains the folder paths of the computer that built it.

## 0.1.1 - 2026-12-24

### Features

- [`23199d8`](https://github.com/valksor/sleepky/commit/23199d8de0846cb98784a0ed7470dc2a6ce42111) - Sleepky turns the keyboard of your Mac off from the menu bar, so you can clean it without typing. The keyboard turns on again when you switch it on, after 10 minutes, or when the Mac sleeps or locks.

### Chores

- [`9ad39e7`](https://github.com/valksor/sleepky/commit/9ad39e7bedcfcc3f8783d518c4b61bcd9639aa3f) - Pushes to master are tested and built on our own Mac, so a release no longer waits for a hosted macOS runner. Pull requests still use hosted runners.
