# Network for Omarchy

A fork of Omarchy's built-in `omarchy.network` bar widget (`clonedFrom: "omarchy.network"`) adding a pinned `Wi-Fi Settings…` footer button in the dropdown popup that opens a full theme-synced standalone `Wi-Fi Settings` window.

## Features

- **Pinned `Wi-Fi Settings…` footer:** Matches macOS-style dropdown footer ergonomics, navigable by mouse and keyboard.
- **Standalone `Wi-Fi Settings` window:** Shares live NetworkManager state, scanner lifecycle, search/filtering (`/`), rescan (`r`), QR code, speed test, and inline password prompts with the bar popup.
- **Adaptive close button:** Automatically hides the header `✕` close button while the window is floating in Hyprland, showing it only when tiled (`Esc` always closes).
- **IPC support:** `omarchy-shell omarchy.network openWindow | closeWindow | toggleWindow`.

## Installation

Replaces `omarchy.network` in-place while preserving your existing bar position:

```bash
omarchy plugin add https://github.com/thejestersmask/omarchy-network.git --enable --yes
```

### Optional Hyprland Rule (Float & Center Window)

Add to `~/.config/hypr/hyprland.lua` to keep the standalone settings window floating and centered:

```lua
o.window(
  { class = "^org\\.quickshell$", title = "^Wi-Fi Settings$" },
  { float = true, center = true, size = { 620, 660 } }
)
```

## License

[MIT](LICENSE)
