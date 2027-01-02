hs.ipc.start();

const apps = {
  t: "com.superlogical.rex",
  b: "com.apple.Safari",
  // e: "com.microsoft.Outlook",
  e: "com.apple.mail",
  m: "com.apple.MobileSMS",
  a: "com.openai.codex",
  d: "com.hnc.Discord",
  p: "info.sioyek.sioyek",
  v: "com.microsoft.teams2",
  // f: "net.ankiweb.anki",
  c: "com.apple.iCal",
  r: "com.apple.reminders",
  g: "com.apple.Safari.WebApp.84A4B68F-5EF2-4BD8-AE52-65B41EAFC9CA", // GitHub
};

const splits = {
  n: { left: apps.t, right: "net.imput.helium", ratio: 0.6 },
};

let pendingTimer;
let request = 0;

const { trace, warn, flushLog } = require("./hyper-log.js")(hs);

trace("config loaded");

function resolveTarget(id) {
  const app = hs.application.matchingBundleID(id);
  if (!app?.isRunning) return null;
  // Avoid enumerating every window via Accessibility on each Hyper press.
  const focused = app.focusedWindow;
  if (focused?.isStandard) return { app, win: focused };
  const main = app.mainWindow;
  const win = main?.isStandard ? main : app.allWindows.find((win) => win.isStandard);
  return win ? { app, win } : null;
}

function waitUntil(check, ready, timeout, interval, onTimeout) {
  const deadline = hs.timer.absoluteTime() + timeout * 1e9;
  function tick() {
    pendingTimer = undefined;
    const value = check();
    if (value) ready(value);
    else if (hs.timer.absoluteTime() >= deadline) onTimeout();
    else pendingTimer = hs.timer.doAfter(interval, tick);
  }
  tick();
}

function cancelLayout() {
  pendingTimer?.stop();
  pendingTimer = undefined;
  request++;
}

function withTargets(ids, ready) {
  cancelLayout();
  const current = request;
  const targets = ids.map(resolveTarget);
  if (targets.every(Boolean)) {
    ready(targets);
    return;
  }

  Promise.all(ids.map((id, index) =>
    targets[index] ? true : hs.application.launchOrFocus(id),
  )).then((opened) => {
    if (current !== request) return;
    const missing = ids.find((_, index) => !opened[index]);
    if (missing) {
      warn(`could not open ${missing}`);
      return;
    }

    waitUntil(() => {
      const targets = ids.map(resolveTarget);
      return targets.every(Boolean) ? targets : null;
    }, ready, 10, 0.05, () => warn(`no window for ${ids.join(", ")}`));
  }).catch((error) => {
    if (current === request) {
      trace(`launch failed ${ids.join(", ")}`);
      console.error(`Hyper: ${error}`);
    }
  });
}

// Leave one point on screen so macOS keeps the workspace on this display.
// Rex clamps the title bar up to 40 points above the bottom edge.
function parked(frame, screen) {
  return frame && Math.abs(frame.x + frame.w - screen.x - 1) < 1 &&
    frame.y >= screen.y + screen.h - 64 && frame.y < screen.y + screen.h;
}

function parkRex(app) {
  const screens = hs.screen.all();
  if (screens.length !== 1) return false;
  const windows = app.allWindows.filter(win => win.isStandard && !win.isMinimized);
  if (windows.length !== 1 || windows[0].isFullscreen) return false;
  const [win] = windows;
  const screen = screens[0].frame;
  const frame = win.frame;
  if (!screen || !frame) return false;
  if (parked(frame, screen)) return true;
  const corner = new HSRect(screen.x + 1 - frame.w, screen.y + screen.h - 1, frame.w, frame.h);
  const ok = win.moveAndResize(corner, 0) && parked(win.frame, screen);
  trace(`park Rex window=${win.id} ok=${ok}`);
  return ok;
}

// Recover even after a crash, when there is no saved window reference.
function recoverRex() {
  const app = hs.application.matchingBundleID(apps.t);
  for (const win of app?.allWindows ?? []) {
    if (!win.isStandard || win.isMinimized) continue;
    const screen = win.screen?.frame;
    if (screen && parked(win.frame, screen)) place(win, screen, apps.t);
  }
}
recoverRex();
hs.onShutdown = () => {
  recoverRex();
  flushLog();
};

const dashboard = require("./dashboard.js")(hs, apps.t);

function openTracker(view) {
  cancelLayout();
  return dashboard(view);
}

function hideOthers(ids) {
  // Parking only moves the standard window, not the floating panel.
  dashboard("dismiss");
  for (const app of hs.application.runningApplications()) {
    if (app.kind === "standard" && app.bundleID && !ids.includes(app.bundleID) && !app.isHidden) {
      if (app.bundleID === apps.t && parkRex(app)) continue;
      app.hide();
    }
  }
}

function place(win, frame, id) {
  const current = win.frame;
  if (current && ["x", "y", "w", "h"].every((key) => current[key] === frame[key])) return;
  if (!win.moveAndResize(frame, 0)) warn(`could not resize ${id} window=${win.id} from=${current?.x},${current?.y}`);
  else trace(`resized ${id} window=${win.id}`);
}

function arrange(ids, split) {
  // Capture the focused display before a missing app is opened.
  const splitFrame = split ? hs.screen.main()?.frame : null;
  withTargets(ids, ([left, right]) => {
    trace(`target ${ids[0]} window=${left.win.id}` + (right ? ` + ${ids[1]} window=${right.win.id}` : ""));
    if (right) {
      left.app.unhide();
      right.app.unhide();
    }
    if (left.win.isMinimized) left.win.isMinimized = false;
    if (right?.win.isMinimized) right.win.isMinimized = false;
    // App-level activation can raise a different window than the one we resize.
    if (!(left.app.isActive && left.win.isFocused) && !left.win.focus()) {
      warn(`could not focus ${ids[0]} window=${left.win.id}`);
      return;
    }

    if (right && splitFrame) {
      const { x, y, w, h } = splitFrame;
      const leftWidth = Math.round(w * split.ratio);
      place(left.win, new HSRect(x, y, leftWidth, h), ids[0]);
      place(right.win, new HSRect(x + leftWidth, y, w - leftWidth, h), ids[1]);
    } else if (!right) {
      const frame = left.win.screen?.frame;
      if (frame) place(left.win, frame, ids[0]);
      else warn(`no screen for ${ids[0]} window=${left.win.id}`);
    }

    // Hiding the previous app before macOS transfers focus can fail silently.
    waitUntil(() => left.app.isActive, () => {
      trace(`frontmost ${ids[0]} window=${left.win.id} focused=${left.win.isFocused}`);
      hideOthers(ids);
    }, 0.5, 0.005, () => warn(`${ids[0]} did not become frontmost; active=${hs.application.frontmost()?.bundleID}`));
  });
}

// nix-darwin remaps Right Option to F19. Hold it to enter the Hyper layer.
const hyper = hs.hotkey.createModal();
function bind(key, action) {
  hyper.bind([], key, () => {
    trace(`Hyper-${key} from=${hs.application.frontmost()?.bundleID}`);
    return action();
  });
}
bind("w", () => openTracker());
for (const [key, id] of Object.entries(apps)) {
  bind(key, () => arrange([id]));
}
for (const [key, split] of Object.entries(splits)) {
  bind(key, () => arrange([split.left, split.right], split));
}
if (!hs.hotkey.bind([], "f19", () => { hyper.enter(); trace("F19 down"); }, () => { hyper.exit(); trace("F19 up"); })) {
  warn("could not bind F19");
}

require("./tracker.js")(openTracker);
