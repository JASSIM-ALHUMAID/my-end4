pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common

Item {
    id: root

    property string source
    property real targetWidth: width
    property real targetHeight: height

    property string transitionType: "fade"
    property int transitionDuration: 1000
    property int waveCount: 0
    property int stripeCount: 0
    property int honeycombSize: 1
    property color fillColor: "#000000"
    property string transitionOverride: ""
    property string transitionInterrupt: "freeze"
    property string transitionInterruptReplay: "same"
    property string transitionEasing: "inOutCubic"
    property string fillMode: "cover"

    property Item current: one
    property bool completed: false

    property bool transitioning: false
    property bool stopping: false
    property bool redirecting: false
    property bool redirectPending: false
    property bool reversed: false
    property real transitionProgress: 0
    property Item outgoingSlot
    property Item incomingSlot
    property bool fromFrozen: false
    property var frozenGrab
    property string activeTransitionType: ""
    property string queuedReplayType: ""
    property point transitionCentre: Qt.point(0.5, 0.5)
    property vector4d transitionParams: Qt.vector4d(0, 0, 0, 0)

    readonly property bool hasTransition: transitionType !== "none" && transitionType.length > 0 && transitionDuration > 0

    readonly property list<string> transitionTypes: ["fade", "wipe", "grow", "outer", "wave", "diagonal", "stripes", "zoom", "honeycomb", "iris", "pixelate"]

    readonly property int imageFillMode: {
        switch (fillMode) {
        case "fit": return Image.PreserveAspectFit;
        case "stretch": return Image.Stretch;
        case "center": return Image.Pad;
        case "tile": return Image.Tile;
        default: return Image.PreserveAspectCrop;
        }
    }

    readonly property var shaderMap: ({
            "fade": "transitions/wp_fade.frag.qsb",
            "wipe": "transitions/wp_wipe.frag.qsb",
            "grow": "transitions/wp_disc.frag.qsb",
            "outer": "transitions/wp_disc.frag.qsb",
            "wave": "transitions/wp_wave.frag.qsb",
            "diagonal": "transitions/wp_diagonal.frag.qsb",
            "stripes": "transitions/wp_stripes.frag.qsb",
            "zoom": "transitions/wp_zoom.frag.qsb",
            "honeycomb": "transitions/wp_honeycomb.frag.qsb",
            "iris": "transitions/wp_iris.frag.qsb",
            "pixelate": "transitions/wp_pixelate.frag.qsb"
        })

    function baseOf(type: string): string {
        const i = type.indexOf("-");
        if (i < 0)
            return type;
        const b = type.slice(0, i);
        return ["wipe", "grow", "outer", "diagonal", "stripes", "wave"].includes(b) ? b : type;
    }

    function shaderFor(type: string): url {
        return Qt.resolvedUrl(shaderMap[baseOf(type)] ?? shaderMap["fade"]);
    }

    function resolveTransitionType(): string {
        const raw = transitionOverride !== "" ? transitionOverride : transitionType;
        if (raw === "none" || raw === "")
            return "none";
        if (raw === "random")
            return transitionTypes[Math.floor(Math.random() * transitionTypes.length)];
        const types = raw.split(",").map(t => t.trim());
        if (types.length === 1)
            return types[0];
        return types[Math.floor(Math.random() * types.length)];
    }

    function randomizeParams(type: string): void {
        const base = baseOf(type);
        const suffix = type.length > base.length ? type.slice(base.length + 1) : "";
        const edgeCentre = {
            "left": Qt.point(0, 0.5),
            "right": Qt.point(1, 0.5),
            "top": Qt.point(0.5, 0),
            "bottom": Qt.point(0.5, 1)
        };
        const randomCentre = () => Qt.point(Math.random(), Math.random());

        let centre = Qt.point(0.5, 0.5);
        let params = Qt.vector4d(0, 0, 0, 0);

        switch (base) {
        case "wipe": {
            const dirs = {
                "left": 0,
                "right": 1,
                "top": 2,
                "bottom": 3
            };
            params.x = suffix in dirs ? dirs[suffix] : Math.floor(Math.random() * 4);
            params.y = 0.1;
            break;
        }
        case "grow":
            centre = edgeCentre[suffix] ?? randomCentre();
            params.y = 0.1;
            break;
        case "outer":
            params.x = 1;
            params.y = 0.1;
            centre = edgeCentre[suffix] ?? randomCentre();
            break;
        case "wave": {
            const angles = {
                "left": 0,
                "right": Math.PI,
                "top": Math.PI / 2,
                "bottom": Math.PI * 1.5,
                "tl": Math.PI / 4,
                "tr": Math.PI * 0.75,
                "br": Math.PI * 1.25,
                "bl": Math.PI * 1.75
            };
            const keys = Object.keys(angles);
            const angle = suffix in angles ? angles[suffix] : angles[keys[Math.floor(Math.random() * keys.length)]];
            const waves = waveCount > 0 ? Math.min(8, waveCount) : 1 + Math.floor(Math.random() * 8);
            params = Qt.vector4d(0.16 / waves, 1 / waves, 0, angle);
            break;
        }
        case "diagonal": {
            const corners = {
                "tl": 0,
                "tr": 1,
                "bl": 2,
                "br": 3
            };
            params.x = suffix in corners ? corners[suffix] : Math.floor(Math.random() * 4);
            break;
        }
        case "stripes": {
            const angles = {
                "top": 0,
                "bottom": Math.PI,
                "left": Math.PI / 2,
                "right": Math.PI * 1.5
            };
            const angle = suffix in angles ? angles[suffix] : Math.random() * 2 * Math.PI;
            const count = stripeCount > 0 ? Math.max(2, Math.min(24, stripeCount)) : Math.round(Math.random() * 20 + 4);
            params = Qt.vector4d(count, angle, 0.1, 0);
            break;
        }
        case "honeycomb": {
            centre = randomCentre();
            const bands = [[0.012, 0.03], [0.02, 0.06], [0.05, 0.12], [0.1, 0.2]];
            const band = bands[Math.max(0, Math.min(3, honeycombSize))];
            params.x = band[0] + Math.random() * (band[1] - band[0]);
            break;
        }
        case "iris":
            centre = Qt.point(0.5, 0.5);
            params.x = 0.1;
            break;
        case "pixelate":
            params = Qt.vector4d(0.1, 0, root.width, root.height);
            break;
        }

        transitionCentre = centre;
        transitionParams = params;
    }

    function runAnim(from: real, to: real): void {
        if (transitionAnim.running) {
            redirecting = true;
            transitionAnim.stop();
            redirecting = false;
        }
        transitionAnim.from = from;
        transitionAnim.to = to;
        transitionAnim.duration = transitionDuration * Math.abs(to - from);
        toSource.scheduleUpdate();
        transitionAnim.start();
    }

    function startTransition(outgoing: Item, incoming: Item, type: string, fromItem: Item): void {
        outgoingSlot = outgoing;
        incomingSlot = incoming;
        activeTransitionType = type;
        randomizeParams(type);
        reversed = false;
        transitioning = true;
        transitionProgress = 0;
        incomingSlot.update();

        if (fromItem) {
            fromFrozen = true;
        } else {
            fromFrozen = false;
            fromSource.sourceItem = outgoing;
            fromSource.sourceRect = Qt.rect(0, 0, outgoing?.width ?? 0, outgoing?.height ?? 0);
            fromSource.scheduleUpdate();
        }

        if (incomingSlot.slotReady)
            runAnim(0, 1);
    }

    function cancelRedirect(): void {
        redirectPending = false;
        redirectTimer.stop();
    }

    function finishTransition(): void {
        cancelRedirect();
        if (reversed && outgoingSlot) {
            current = outgoingSlot;
            if (incomingSlot)
                incomingSlot.path = "";
        } else if (incomingSlot) {
            current = incomingSlot;
            if (outgoingSlot)
                outgoingSlot.path = "";
        }
        queuedReplayType = source && source !== current.path && transitionInterruptReplay !== "new" ? activeTransitionType : "";
        transitioning = false;
        transitionProgress = 0;
        reversed = false;
        outgoingSlot = null;
        incomingSlot = null;
        activeTransitionType = "";
        fromSource.sourceItem = null;
        fromFrozen = false;
        frozenImage.source = "";
        frozenGrab = null;

        if (source && source !== current.path)
            Qt.callLater(() => applySourceChange());
    }

    function stopAnim(): void {
        stopping = true;
        transitionAnim.stop();
        stopping = false;
    }

    function applySourceChange(): void {
        if (!hasTransition || !completed) {
            if (current === one)
                two.update();
            else
                one.update();
            return;
        }

        if (!transitioning) {
            if (source && source !== current.path) {
                const type = queuedReplayType !== "" ? queuedReplayType : resolveTransitionType();
                queuedReplayType = "";
                startTransition(current, current === one ? two : one, type, null);
            }
            return;
        }

        if (!incomingSlot || !outgoingSlot)
            return;

        if (!source) {
            redirecting = true;
            transitionAnim.stop();
            redirecting = false;
            finishTransition();
        } else if (source === outgoingSlot.path) {
            cancelRedirect();
            reversed = true;
            runAnim(transitionProgress, 0);
        } else if (source === incomingSlot.path) {
            cancelRedirect();
            if (reversed) {
                reversed = false;
                runAnim(transitionProgress, 1);
            }
        } else if (transitionInterrupt === "reverse") {
            cancelRedirect();
            reversed = true;
            runAnim(transitionProgress, 0);
        } else if (!redirectPending) {
            redirectPending = true;
            if (transitionAnim.running)
                transitionAnim.pause();
            if (compositeEffect.grabToImage(result => {
                if (!root.redirectPending)
                    return;
                root.frozenGrab = result;
                frozenImage.source = result.url;
                root.finalizeRedirect();
            })) {
                redirectTimer.restart();
            } else {
                finalizeRedirect();
            }
        }
    }

    function finalizeRedirect(): void {
        cancelRedirect();

        if (!transitioning) {
            applySourceChange();
            return;
        }

        const savedOutgoing = outgoingSlot;
        const savedType = transitionInterruptReplay === "new" ? resolveTransitionType() : activeTransitionType;
        redirecting = true;
        transitionAnim.stop();
        redirecting = false;

        const frozen = frozenImage.status === Image.Ready && frozenImage.source != "" ? frozenImage : null;
        startTransition(savedOutgoing, savedOutgoing === one ? two : one, savedType, frozen);
    }

    onSourceChanged: applySourceChange()

    Component.onCompleted: {
        if (source)
            Qt.callLater(() => {
                one.update();
                completed = true;
            });
        else
            completed = true;
    }

    Slot {
        id: one
    }

    Slot {
        id: two
    }

    Item {
        anchors.fill: parent
        visible: root.transitioning
        z: 10

        ShaderEffectSource {
            id: fromSource

            anchors.fill: parent
            live: false
            visible: false
        }

        Image {
            id: frozenImage

            anchors.fill: parent
            visible: false
            asynchronous: false
            cache: false
            fillMode: Image.Stretch
        }

        ShaderEffectSource {
            id: toSource

            anchors.fill: parent
            sourceItem: root.incomingSlot
            live: root.incomingSlot && Images.isValidVideoByName(root.incomingSlot.path)
            visible: false
        }

        ShaderEffect {
            id: compositeEffect

            readonly property variant fromTex: root.fromFrozen ? frozenImage : fromSource
            readonly property variant toTex: toSource
            readonly property real progress: root.transitionProgress
            readonly property real aspectRatio: height > 0 ? width / height : 1
            readonly property point centre: root.transitionCentre
            readonly property vector4d params: root.transitionParams
            readonly property vector4d fillColor: Qt.vector4d(root.fillColor.r, root.fillColor.g, root.fillColor.b, root.fillColor.a)

            anchors.fill: parent
            blending: false
            fragmentShader: root.shaderFor(root.activeTransitionType)
        }

        NumberAnimation {
            id: transitionAnim

            target: root
            property: "transitionProgress"
            easing.type: {
                switch (root.transitionEasing) {
                case "outCubic": return Easing.OutCubic;
                case "outExpo": return Easing.OutExpo;
                case "linear": return Easing.Linear;
                case "inCubic": return Easing.InCubic;
                default: return Easing.InOutCubic;
                }
            }

            onRunningChanged: {
                if (!running && root.transitioning && !root.redirecting)
                    root.finishTransition();
            }
        }

        Timer {
            id: redirectTimer

            interval: 250

            onTriggered: {
                if (root.redirectPending)
                    root.finalizeRedirect();
            }
        }
    }

    component Slot: Item {
        id: slot

        property string path
        property bool slotReady: false
        readonly property bool itemReady: loader.item && loader.item.ready

        function update(): void {
            if (path === root.source) {
                slotReady = itemReady;
                if (slotReady && !root.transitioning)
                    root.current = slot;
            } else {
                slotReady = false;
                path = root.source;
                if (itemReady)
                    slotReady = true;
            }
        }

        anchors.fill: parent
        z: root.current === slot ? 1 : 0

        opacity: {
            if (root.transitioning) {
                if (root.incomingSlot === slot || root.outgoingSlot === slot)
                    return 1;
            }
            return root.current === slot ? 1 : 0
        }

        onPathChanged: {
            slotReady = false;
            if (!path)
                loader.setSource("");
            else if (Images.isValidVideoByName(path))
                loader.setSource("WallpaperVideo.qml", { "path": path });
            else if (Images.isAnimatedImageByName(path))
                loader.setSource("WallpaperAnimated.qml", { "path": path, "fillMode": root.imageFillMode });
            else
                loader.setSource("WallpaperImage.qml", { "source": "file://" + path, "fillMode": root.imageFillMode });
        }

        onItemReadyChanged: {
            if (itemReady) {
                slotReady = true;
                if (!root.hasTransition) {
                    root.current = slot;
                } else if (root.transitioning && root.incomingSlot === slot && !transitionAnim.running) {
                    root.runAnim(0, 1);
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            visible: slot.path.length > 0 && !["cover", "stretch"].includes(root.fillMode)
            color: root.fillColor
        }

        Loader {
            id: loader

            anchors.fill: parent
            asynchronous: true

            onStatusChanged: {
                if (status === Loader.Error && slot.path && Images.isValidVideoByName(slot.path)) {
                    console.warn("Wallpaper: failed to load video player (is QtMultimedia installed?), falling back to static image");
                    loader.setSource("WallpaperImage.qml", {
                        "source": "file://" + slot.path,
                        "fillMode": root.imageFillMode
                    });
                }
            }
        }

        Connections {
            target: loader.item
            ignoreUnknownSignals: true

            function onDecodeFailed(): void {
                console.warn("Wallpaper: no video frames decoded for " + slot.path + " (unsupported codec?), falling back to static image");
                loader.setSource("WallpaperImage.qml", {
                    "source": "file://" + slot.path,
                    "fillMode": root.imageFillMode
                });
            }
        }
    }
}
