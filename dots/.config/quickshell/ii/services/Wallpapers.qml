import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import QtMultimedia
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg", "gif",
        "mp4", "webm", "mkv", "mov", "avi", "m4v"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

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

    // Video wallpaper support
    readonly property string videoFramesPath: `${FileUtils.trimFileProtocol(Directories.cache)}/wallpapers/frames`
    property var videoFrames: ({}) // Map of video path -> extracted frame path
    property list<string> frameQueue: []
    property string extractFrameScript: `mkdir -p "$(dirname "$2")"
if ! [ -f "$2" ]; then
    t="$2.$$.tmp"
    ffmpeg -y -loglevel error -ss 1 -i "$1" -frames:v 1 -c:v mjpeg -q:v 2 -f image2 "$t" 2> /dev/null
    [ -s "$t" ] || ffmpeg -y -loglevel error -i "$1" -frames:v 1 -c:v mjpeg -q:v 2 -f image2 "$t" || exit 1
    [ -s "$t" ] || exit 1
    mv -f "$t" "$2" || exit 1
fi`

    function videoFramePath(path: string): string {
        return `${videoFramesPath}/${Qt.md5(path)}.jpg`;
    }

    function ensureVideoFrame(path: string) {
        if (!Images.isValidVideoByName(path) || videoFrames[path] !== undefined || frameProc.activePath === path || frameQueue.includes(path))
            return;
        frameQueue.push(path);
        processFrameQueue();
    }

    function processFrameQueue(): void {
        if (frameProc.running || frameQueue.length === 0)
            return;
        frameProc.activePath = frameQueue.shift();
        frameProc.running = true;
    }

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light"]);
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        if (Images.isValidVideoByName(path))
            ensureVideoFrame(path);
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path]);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        function select(filePath, darkMode = Appearance.m3colors.darkmode) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, selectProc.darkMode);
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode) {
        selectProc.select(filePath, darkMode);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        if (folderModel.count === 0) return;
        const randomIndex = Math.floor(Math.random() * folderModel.count);
        const filePath = folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        root.select(filePath, darkMode);
    }

    function advance(): bool {
        const pool = Config.options.background.advancePool;
        const candidates = root.wallpapers.filter(w => {
            const isVideo = Images.isValidVideoByName(w);
            if (pool === "images")
                return !isVideo;
            if (pool === "videos")
                return isVideo;
            return true;
        });
        if (candidates.length === 0)
            return false;

        if (Config.options.background.advanceOrder === "next") {
            const sorted = candidates.slice().sort((a, b) => a.localeCompare(b));
            const idx = sorted.findIndex(w => w === root.actualCurrent);
            const pick = idx === -1 ? sorted[0] : sorted[(idx + 1) % sorted.length];
            if (pick === root.actualCurrent)
                return false;
            root.apply(pick);
            return true;
        }

        let choices = candidates;
        if (candidates.length > 1) {
            const withoutCurrent = candidates.filter(w => w !== root.actualCurrent);
            if (withoutCurrent.length > 0)
                choices = withoutCurrent;
        }
        const pick = choices[Math.floor(Math.random() * choices.length)];
        if (pick === root.actualCurrent)
            return false;
        root.apply(pick);
        return true;
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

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

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) root.wallpapers.push(path)
            }
        }
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }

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
    }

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

    // Video frame extraction for thumbnails/color generation
    Process {
        id: frameProc

        property string activePath

        command: ["sh", "-c", root.extractFrameScript, "sh", activePath, root.videoFramePath(activePath)]
        onExited: code => {
            const updated = Object.assign({}, root.videoFrames);
            updated[activePath] = code === 0 ? root.videoFramePath(activePath) : "";
            root.videoFrames = updated;
            activePath = "";
            root.processFrameQueue();
        }
    }

    // Audio playback for video wallpapers
    MediaPlayer {
        id: audioPlayer

        loops: MediaPlayer.Infinite

        audioOutput: AudioOutput {
            muted: !Config.options.background.videoAudio
        }
    }

    property string actualCurrent: Config.options.background.wallpaperPath

    onActualCurrentChanged: {
        if (Images.isValidVideoByName(actualCurrent)) {
            ensureVideoFrame(actualCurrent);
            audioPlayer.source = "file://" + actualCurrent;
            audioPlayer.play();
        } else {
            audioPlayer.stop();
            audioPlayer.source = "";
        }
        if (Config.options.background.rotationEnabled)
            rotationTimer.restart();
    }

    Timer {
        id: rotationTimer

        interval: Config.options.background.rotationIntervalMinutes * 60000
        repeat: true
        running: Config.options.background.rotationEnabled
        onTriggered: root.advance()
    }

    Component.onCompleted: {
        if (Images.isValidVideoByName(actualCurrent)) {
            ensureVideoFrame(actualCurrent);
            audioPlayer.source = "file://" + actualCurrent;
            audioPlayer.play();
        }
    }
}
