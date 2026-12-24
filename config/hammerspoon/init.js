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

function resolveTarget(id) {
  const app = hs.application.matchingBundleID(id);
  if (!app?.isRunning) return null;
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

function withTargets(ids, ready) {
  pendingTimer?.stop();
  pendingTimer = undefined;
  const current = ++request;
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
      console.warn(`Hyper: could not open ${missing}`);
      return;
    }

    waitUntil(() => {
      const targets = ids.map(resolveTarget);
      return targets.every(Boolean) ? targets : null;
    }, ready, 10, 0.05, () => console.warn(`Hyper: no window for ${ids.join(", ")}`));
  }).catch((error) => {
    if (current === request) console.error(`Hyper: ${error}`);
  });
}

function hideOthers(ids) {
  for (const app of hs.application.runningApplications()) {
    if (app.kind === "standard" && app.bundleID && !ids.includes(app.bundleID) && !app.isHidden) {
      app.hide();
    }
  }
}

function place(win, frame) {
  const current = win.frame;
  if (current && ["x", "y", "w", "h"].every((key) => current[key] === frame[key])) return;
  if (!win.moveAndResize(frame, 0)) console.warn(`Hyper: could not resize window ${win.id}`);
}

function arrange(ids, split) {
  // Capture the focused display before a missing app is opened.
  const splitFrame = split ? hs.screen.main()?.frame : null;
  withTargets(ids, ([left, right]) => {
    if (right) {
      left.app.unhide();
      right.app.unhide();
    }
    if (left.win.isMinimized) left.win.isMinimized = false;
    if (right?.win.isMinimized) right.win.isMinimized = false;
    // App-level activation can raise a different window than the one we resize.
    if (!(left.app.isActive && left.win.isFocused) && !left.win.focus()) {
      console.warn(`Hyper: could not focus window ${ids[0]}`);
      return;
    }

    if (right && splitFrame) {
      const { x, y, w, h } = splitFrame;
      const leftWidth = Math.round(w * split.ratio);
      place(left.win, new HSRect(x, y, leftWidth, h));
      place(right.win, new HSRect(x + leftWidth, y, w - leftWidth, h));
    } else if (!right) {
      const frame = left.win.screen?.frame;
      if (frame) place(left.win, frame);
    }

    // Hiding the previous app before macOS transfers focus can fail silently.
    waitUntil(() => left.app.isActive, () => hideOthers(ids), 0.5, 0.005,
      () => console.warn(`Hyper: ${ids[0]} did not become frontmost`));
  });
}

// nix-darwin remaps Right Option to F19. Hold it to enter the Hyper layer.
const hyper = hs.hotkey.createModal();
hyper.bind([], "h", () => openTimewarrior());
for (const [key, id] of Object.entries(apps)) {
  hyper.bind([], key, () => arrange([id]));
}
for (const [key, split] of Object.entries(splits)) {
  hyper.bind([], key, () => arrange([split.left, split.right], split));
}
if (!hs.hotkey.bind([], "f19", () => hyper.enter(), () => hyper.exit())) {
  console.error("Hyper: could not bind F19");
}

let opening = false;
let pendingReport;
async function openTimewarrior(view) {
  if (opening) {
    if (view) pendingReport = view;
    return;
  }
  opening = true;
  const dir = hs.fs.homeDirectory() + "/.config";
  const script = dir + "/rex/dashboard.lua";
  const run = (...args) => hs.task.runAsync(dir + "/Hammerspoon2/rex",
    ["--autostart=false", "do", ...args], { timeout: 5 });
  const show = (...args) => run("-s", "quick-terminal", script, ...(view ? ["view=" + view] : []), ...args);
  try {
    // Toggling Quick Terminal while Rex is hidden also raises its main window.
    const rex = hs.application.matchingBundleID(apps.t);
    // Menu items select a report, whereas Hyper-H always toggles.
    const visible = view && rex && !rex.isHidden && rex.allWindows.some(win =>
      win.isVisible && !win.isStandard && win.title?.endsWith(" - quick-terminal"));
    if (rex?.isHidden) rex.unhide();
    try {
      await show(...(visible ? ["opened=true"] : []));
    } catch (error) {
      // Only bootstrap a missing session. Preserve the original error otherwise.
      const result = await run("--all", script, "bootstrap=true");
      if (result.stdout.trim() !== "created") throw error;
      await show("opened=true");
    }
  } catch (error) {
    console.warn("Timewarrior: " + (error.stderr || error));
  } finally {
    opening = false;
    if (pendingReport) {
      const next = pendingReport;
      pendingReport = undefined;
      return openTimewarrior(next);
    }
  }
}

require("./timewarrior.js")(openTimewarrior);
