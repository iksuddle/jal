<h1 align="center">
  <img src="Resources/Jal.png" width="80" alt=""><br>
  Jal
</h1>

<p align="center">Just an App Launcher for macOS.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/jal-dark.png">
    <img src="docs/jal-light.png" width="704" alt="Jal showing six results for “ca” with Calendar selected">
  </picture>
</p>

## Usage

| Action | Shortcut |
| --- | --- |
| Show or hide Jal | ⌘ Space |
| Next / previous result | ↓ / ↑ or Ctrl+N / Ctrl+P |
| Open selected app | Return |
| Dismiss | Esc |
| Reset position | ⌘0 |
| Settings | ⌘, |

Drag the search icon to move Jal. It remembers its position until you quit.

Open **↩ → Settings** in the menu bar to change the shortcut or enable **Launch at login**.

## Build and run

Jal runs on macOS 14 or later. To build it, you’ll need Swift 6.2+, the macOS 26 SDK or newer, and Rust with Cargo.

```sh
make run
```
