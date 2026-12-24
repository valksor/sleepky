# Changelog

Every release of Sleepky, newest first. Each entry links the commit that added its changelog fragment, and names an outside contributor when that can be shown safely. The release workflow writes this file. Changes that no release has shipped yet are in `changelog/` and not here.

## 0.1.1 - 2026-12-24

### Features

- [`23199d8`](https://github.com/valksor/sleepky/commit/23199d8de0846cb98784a0ed7470dc2a6ce42111) - Sleepky turns the keyboard of your Mac off from the menu bar, so you can clean it without typing. The keyboard turns on again when you switch it on, after 10 minutes, or when the Mac sleeps or locks.

### Chores

- [`9ad39e7`](https://github.com/valksor/sleepky/commit/9ad39e7bedcfcc3f8783d518c4b61bcd9639aa3f) - Pushes to master are tested and built on our own Mac, so a release no longer waits for a hosted macOS runner. Pull requests still use hosted runners.
