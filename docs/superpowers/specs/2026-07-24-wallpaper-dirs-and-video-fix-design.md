# Wallpaper Directory Selection & Video Fix Design

## Overview

Port Caelestia shell's configurable wallpaper directory system to dots-hyprland, and fix video wallpaper playback.

## Feature 1: Config-Based Directory Selection

### Goal
Replace hardcoded quick dirs in wallpaper selector with a configurable system matching Caelestia's `wallpaper-dirs.json`.

### Config File
Location: `~/.config/quickshell/ii/wallpaper-dirs.json`

```json
{
  "dirs": [
    { "path": "~/Pictures/Wallpapers", "enabled": true },
    { "path": "~/Pictures/Photos", "enabled": true }
  ]
}
```

### Service Changes (Wallpapers.qml)

Add properties:
- `dirsConfigPath`: Path to config file
- `wallpaperDirEntries`: List of `{path, enabled}` objects
- `effectiveDirs`: Computed list respecting env var and enabled state

Add functions:
- `setWallpaperDirs(dirs)`: Save dirs to config
- `toggleDir(index)`: Toggle enabled state of a dir

Add IPC handlers:
- `addDir(dir)`: Add a directory
- `removeDir(dir)`: Remove a directory
- `dirs()`: List all directories

Add FileView:
- Watch config file for changes
- Parse and load dirs on startup
- Fallback to `[{ path: "~/Pictures/Wallpapers", enabled: true }]` if file missing or invalid

### UI Changes (WallpaperSelectorContent.qml)

Replace hardcoded quick dirs model with dynamic model from `Wallpapers.wallpaperDirEntries`.

---

## Feature 2: Video Wallpaper Fix

### Problem
Videos stop at end instead of advancing to next wallpaper.

### Root Cause
Missing `onMediaStatusChanged` handler in `WallpaperVideo.qml`.

### Fix
Add handler:
```qml
onMediaStatusChanged: {
    if (mediaStatus === MediaPlayer.EndOfMedia) {
        if (!Wallpapers.advance()) {
            player.position = 0;
            player.play();
        }
    }
}
```

This tries to advance; if no more wallpapers, restarts current video.

---

## Files to Modify

1. `services/Wallpapers.qml` - Add dir config support
2. `modules/ii/wallpaperSelector/WallpaperSelectorContent.qml` - Dynamic dir list
3. `modules/ii/background/WallpaperVideo.qml` - Add end-of-media handler

## Files to Create

1. `~/.config/quickshell/ii/wallpaper-dirs.json` - Default config
