/*
    SPDX-License-Identifier: GPL-2.0-or-later
*/

const pipState = new Map();
const pipOrder = [];

function readBoolConfig(key, fallback) {
    const val = readConfig(key, fallback);
    if (typeof val === "boolean") {
        return val;
    }
    if (typeof val === "string") {
        return val.toLowerCase() === "true";
    }
    return Boolean(val);
}

function readIntConfig(key, fallback, minVal, maxVal) {
    const parsed = parseInt(readConfig(key, fallback), 10);
    if (!isFinite(parsed)) {
        return fallback;
    }
    return Math.max(minVal, Math.min(maxVal, parsed));
}

function getConfig() {
    return {
        corner: readIntConfig("Corner", 3, 0, 3), // 0: TL, 1: TR, 2: BL, 3: BR
        widthPercent: readIntConfig("WidthPercent", 25, 10, 60),
        margin: readIntConfig("Margin", 24, 0, 200),
        hideBorder: readBoolConfig("HideBorder", true),
        allDesktops: readBoolConfig("AllDesktops", true),
        skipPager: readBoolConfig("SkipPager", true),
        skipTaskbar: readBoolConfig("SkipTaskbar", false)
    };
}

function isEligible(win) {
    if (!win || !win.managed || win.deleted) {
        return false;
    }
    if (win.desktopWindow || win.dock || win.toolbar || win.menu ||
        win.popupWindow || win.utility || win.splash ||
        win.notification || win.onScreenDisplay || win.specialWindow) {
        return false;
    }
    return win.moveable && win.resizeable;
}

function computePipGeometry(win, cfg) {
    const area = workspace.clientArea(KWin.PlacementArea, win);
    let width = Math.round(area.width * (cfg.widthPercent / 100));
    let height = Math.round((width * 9) / 16);

    if (win.minSize) {
        if (win.minSize.width > 0) {
            width = Math.max(width, Math.ceil(win.minSize.width));
        }
        if (win.minSize.height > 0) {
            height = Math.max(height, Math.ceil(win.minSize.height));
        }
    }

    width = Math.min(width, Math.max(100, Math.round(area.width - cfg.margin * 2)));
    height = Math.min(height, Math.max(100, Math.round(area.height - cfg.margin * 2)));

    const isRight = cfg.corner === 1 || cfg.corner === 3;
    const isBottom = cfg.corner === 2 || cfg.corner === 3;

    const x = isRight
        ? Math.round(area.x + area.width - width - cfg.margin)
        : Math.round(area.x + cfg.margin);
    const y = isBottom
        ? Math.round(area.y + area.height - height - cfg.margin)
        : Math.round(area.y + cfg.margin);

    return { x, y, width, height };
}

function removeTracking(win) {
    pipState.delete(win);
    const idx = pipOrder.indexOf(win);
    if (idx !== -1) {
        pipOrder.splice(idx, 1);
    }
}

function enterPip(win) {
    const cfg = getConfig();
    const geom = win.frameGeometry;

    pipState.set(win, {
        frameGeometry: {
            x: geom.x,
            y: geom.y,
            width: geom.width,
            height: geom.height
        },
        fullScreen: win.fullScreen,
        maximizeMode: win.maximizeMode,
        keepAbove: win.keepAbove,
        noBorder: win.noBorder,
        onAllDesktops: win.onAllDesktops,
        skipPager: win.skipPager,
        skipTaskbar: win.skipTaskbar
    });
    pipOrder.push(win);

    if (win.tile) {
        win.tile = null;
    }
    if (win.fullScreen) {
        win.fullScreen = false;
    }
    if (win.maximizeMode !== 0) {
        win.setMaximize(false, false);
    }

    win.keepAbove = true;
    win.noBorder = cfg.hideBorder;
    if (cfg.allDesktops) {
        win.onAllDesktops = true;
    }
    if (cfg.skipPager) {
        win.skipPager = true;
    }
    if (cfg.skipTaskbar) {
        win.skipTaskbar = true;
    }

    win.frameGeometry = computePipGeometry(win, cfg);
}

function exitPip(win) {
    const saved = pipState.get(win);
    if (!saved) {
        return;
    }
    removeTracking(win);

    win.keepAbove = saved.keepAbove;
    win.noBorder = saved.noBorder;
    win.onAllDesktops = saved.onAllDesktops;
    win.skipPager = saved.skipPager;
    win.skipTaskbar = saved.skipTaskbar;

    if (saved.fullScreen) {
        win.fullScreen = true;
    } else if (saved.maximizeMode !== 0) {
        const vertically = (saved.maximizeMode & 1) !== 0;
        const horizontally = (saved.maximizeMode & 2) !== 0;
        win.setMaximize(vertically, horizontally);
    } else {
        win.frameGeometry = saved.frameGeometry;
    }
}

function toggleActivePip() {
    const win = workspace.activeWindow;
    if (!win) {
        return;
    }
    if (pipState.has(win)) {
        exitPip(win);
        return;
    }
    if (!isEligible(win)) {
        return;
    }
    enterPip(win);
}

function restoreLastPip() {
    while (pipOrder.length > 0) {
        const win = pipOrder[pipOrder.length - 1];
        if (!win || win.deleted || !pipState.has(win)) {
            pipOrder.pop();
            continue;
        }
        exitPip(win);
        workspace.activeWindow = win;
        return;
    }
}

workspace.windowRemoved.connect((win) => {
    if (pipState.has(win)) {
        removeTracking(win);
    }
});

registerShortcut(
    "PiPToggle",
    "Picture-in-Picture: Toggle Active Window",
    "Meta+Shift+P",
    toggleActivePip
);

registerShortcut(
    "PiPRestoreLast",
    "Picture-in-Picture: Restore Last PiP Window",
    "",
    restoreLastPip
);
