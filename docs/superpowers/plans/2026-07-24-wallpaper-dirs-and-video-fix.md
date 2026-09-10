# Wallpaper Dirs & Video Fix Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Port Caelestia's configurable wallpaper directory system and fix video wallpaper playback.

**Architecture:** Add `wallpaper-dirs.json` config file with FileView watcher, IPC handlers for dir management, and dynamic quick dirs in the selector. Fix video end-of-media handling.

**Tech Stack:** QML, Quickshell, Qt Multimedia

## Global Constraints

- Follow existing code patterns in the dots-hyprland shell
- Use `pragma Singleton` and `pragma ComponentBehavior: Bound` where existing code uses them
- Maintain backward compatibility with existing config

---

### Task 1: Add Dir Config Properties to Wallpapers.qml

**Files:**
- Modify: `services/Wallpapers.qml`

**Interfaces:**
- Produces: `dirsConfigPath`, `wallpaperDirEntries`, `effectiveDirs`, `effectiveAbsDirs`

- [ ] **Step 1: Add dir config properties after existing properties**

```qml
// After line 32 (thumbnailGenerationProgress property)
readonly property string dirsConfigPath: `${FileUtils.trimFileProtocol(Directories.config)}/wallpaper-dirs.json`
property list<string> wallpaperDirs: []
property var wallpaperDirEntries: []
readonly property list<string> effectiveDirs: {
    const env = Quickshell.env("CAELESTIA_WALLPAPERS_DIR");
    if (env)
        return [env];
    return wallpaperDirEntries.filter(e => e.enabled !== false).map(e => e.path);
}
readonly property list<string> effectiveAbsDirs: effectiveDirs.map(d => FileUtils.trimFileProtocol(Qt.resolvedUrl(d.replace(/~|(\$({?)HOME(}?))+/, Directories.home))))
```

- [ ] **Step 2: Add dir management functions after existing functions**

```qml
// After line 184 (navigateForward function)
function setWallpaperDirs(dirs): void {
    const entries = dirs.map(d => typeof d === "string" ? { path: d, enabled: true } : d);
    wallpaperDirEntries = entries;
    wallpaperDirs = entries.map(e => e.path);
    const data = JSON.stringify({ dirs: entries }, null, 2);
    dirsConfigFile.setText(data);
}

function toggleDir(index: int): void {
    const entries = [...wallpaperDirEntries];
    entries[index] = { path: entries[index].path, enabled: !entries[index].enabled };
    setWallpaperDirs(entries);
}
```

- [ ] **Step 3: Commit**

```bash
git add services/Wallpapers.qml
git commit -m "feat: add wallpaper dir config properties and management functions"
```

---

### Task 2: Add FileView for Config Loading

**Files:**
- Modify: `services/Wallpapers.qml`

**Interfaces:**
- Consumes: `dirsConfigPath` from Task 1
- Produces: Config loaded into `wallpaperDirEntries`

- [ ] **Step 1: Add FileView after the IpcHandler (around line 250)**

```qml
// After IpcHandler block
FileView {
    id: dirsConfigFile

    path: root.dirsConfigPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
        try {
            const data = JSON.parse(text());
            const raw = data.dirs || ["~/Pictures/Wallpapers"];
            const entries = raw.map(d => typeof d === "string" ? { path: d, enabled: true } : d);
            root.wallpaperDirEntries = entries;
            root.wallpaperDirs = entries.map(e => e.path);
        } catch (e) {
            const entries = [{ path: "~/Pictures/Wallpapers", enabled: true }];
            root.wallpaperDirEntries = entries;
            root.wallpaperDirs = entries.map(e => e.path);
        }
    }
    onLoadFailed: {
        const entries = [{ path: "~/Pictures/Wallpapers", enabled: true }];
        root.wallpaperDirEntries = entries;
        root.wallpaperDirs = entries.map(e => e.path);
    }
}
```

- [ ] **Step 2: Commit**

```bash
git add services/Wallpapers.qml
git commit -m "feat: add FileView for wallpaper dirs config loading"
```

---

### Task 3: Add IPC Handlers for Dir Management

**Files:**
- Modify: `services/Wallpapers.qml`

**Interfaces:**
- Consumes: `setWallpaperDirs` from Task 1
- Produces: IPC endpoints `dirs`, `addDir`, `removeDir`

- [ ] **Step 1: Add IPC handlers inside existing IpcHandler block**

```qml
// Inside IpcHandler { target: "wallpapers" } block, after existing functions
function dirs(): string {
    return root.wallpaperDirs.join("\n");
}

function addDir(dir: string): void {
    const entries = [...root.wallpaperDirEntries];
    if (!entries.find(e => e.path === dir))
        entries.push({ path: dir, enabled: true });
    root.setWallpaperDirs(entries);
}

function removeDir(dir: string): void {
    root.setWallpaperDirs(root.wallpaperDirEntries.filter(e => e.path !== dir));
}
```

- [ ] **Step 2: Commit**

```bash
git add services/Wallpapers.qml
git commit -m "feat: add IPC handlers for wallpaper dir management"
```

---

### Task 4: Update WallpaperSelectorContent.qml Dynamic Dirs

**Files:**
- Modify: `modules/ii/wallpaperSelector/WallpaperSelectorContent.qml`

**Interfaces:**
- Consumes: `Wallpapers.wallpaperDirEntries`

- [ ] **Step 1: Replace hardcoded model (lines 166-208) with dynamic model**

```qml
// Replace the entire model array with:
model: Wallpapers.wallpaperDirEntries
```

- [ ] **Step 2: Update delegate to use modelData properly**

```qml
// Update the delegate's modelData reference (line 211) - should already work
// But update the toggled binding (line 218) to use path comparison:
toggled: Wallpapers.effectiveAbsDirs.includes(FileUtils.trimFileProtocol(Qt.resolvedUrl(modelData.path)))
```

- [ ] **Step 3: Update onClicked to use modelData.path (line 216)**

```qml
// Should already be: onClicked: Wallpapers.setDirectory(quickDirButton.modelData.path)
// No change needed
```

- [ ] **Step 4: Commit**

```bash
git add modules/ii/wallpaperSelector/WallpaperSelectorContent.qml
git commit -m "feat: use dynamic dir list in wallpaper selector"
```

---

### Task 5: Fix Video Wallpaper End-of-Media

**Files:**
- Modify: `modules/ii/background/WallpaperVideo.qml`

**Interfaces:**
- Consumes: `Wallpapers.advance()` from existing service

- [ ] **Step 1: Add onMediaStatusChanged handler inside MediaPlayer block**

```qml
// Inside MediaPlayer { id: player } block, after loops property (line 40)
onMediaStatusChanged: {
    if (mediaStatus === MediaPlayer.EndOfMedia) {
        if (!Wallpapers.advance()) {
            player.position = 0;
            player.play();
        }
    }
}
```

- [ ] **Step 2: Commit**

```bash
git add modules/ii/background/WallpaperVideo.qml
git commit -m "fix: advance to next wallpaper when video ends"
```

---

### Task 6: Create Default Config File

**Files:**
- Create: `~/.config/quickshell/ii/wallpaper-dirs.json`

**Interfaces:**
- None (standalone config file)

- [ ] **Step 1: Create default config file**

```json
{
  "dirs": [
    { "path": "~/Pictures/Wallpapers", "enabled": true }
  ]
}
```

- [ ] **Step 2: Commit**

```bash
git add ~/.config/quickshell/ii/wallpaper-dirs.json
git commit -m "feat: add default wallpaper dirs config"
```

---

## Self-Review

1. **Spec coverage:** All requirements covered - config file, FileView, IPC handlers, dynamic UI, video fix
2. **Placeholder scan:** No TBD/TODO found
3. **Type consistency:** All property names and function signatures match between tasks
