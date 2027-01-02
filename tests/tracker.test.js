const assert = require("node:assert/strict");
const test = require("node:test");
const setupTracker = require("../config/hammerspoon/tracker.js");

function loadConfig(hs, context) {
  hs.ipc = { start() {} };
  hs.application.frontmost = () => ({ bundleID: "com.hnc.Discord" });
  const doAfter = hs.timer?.doAfter;
  hs.timer ??= {};
  hs.timer.doAfter = (seconds, fn) => {
    if (seconds !== 0.05) return doAfter(seconds, fn);
    context.flush = fn;
    return {};
  };
  hs.fs.attributes = () => ({ size: context.log?.length ?? 0 });
  hs.fs.read = () => context.log;
  hs.fs.append = (_, lines) => { context.log = (context.log ?? "") + lines; return true; };
  hs.fs.write = (_, lines) => { context.log = lines; return true; };
  const load = name => {
    if (name === "./hyper-log.js") return require("../config/hammerspoon/hyper-log.js");
    if (name === "./tracker.js") return context.setup ?? (() => {});
    assert.equal(name, "./dashboard.js");
    return require("../config/hammerspoon/dashboard.js");
  };
  Object.assign(context, { hs, require: load, console });
  require("node:vm").runInNewContext(require("node:fs").readFileSync("config/hammerspoon/init.js", "utf8"), context);
}

test("Rex parking, normal layouts, recovery and native hiding fallback", async () => {
  class HSRect {
    constructor(x, y, w, h) { Object.assign(this, { x, y, w, h }); }
  }
  const screen = { frame: new HSRect(0, 33, 1470, 923) };
  const screens = [screen];
  const corner = new HSRect(-1469, 916, 1470, 923);
  const win = {
    id: 5485, screen, frame: corner, isStandard: true, isFocused: true,
    moveAndResize(frame, duration) {
      assert.equal(duration, 0);
      this.frame = frame.y === 955 ? new HSRect(frame.x, 916, frame.w, frame.h) : frame;
      return true;
    },
  };
  const panel = { isStandard: false };
  let hides = 0;
  const app = {
    bundleID: "com.superlogical.rex", kind: "standard", allWindows: [panel, win],
    isRunning: true, isActive: true, focusedWindow: win, hide() { hides++; }, unhide() {},
  };
  const helium = { ...app, focusedWindow: { ...win } };
  const keys = {};
  let dismiss;
  const hs = {
    application: {
      matchingBundleID: id => id === app.bundleID ? app : helium,
      runningApplications: () => [app],
    },
    hotkey: { bind: () => true, createModal: () => ({ bind: (_, k, fn) => { keys[k] = fn; } }) },
    screen: { all: () => screens, main: () => screen },
    timer: {
      absoluteTime: () => 0,
      doAfter(seconds, fn) {
        assert.equal(seconds, 0.1);
        dismiss = fn;
        return { stop() { dismiss = undefined; } };
      },
    },
  };
  const requests = [];
  hs.fs = { homeDirectory: () => "/test" };
  hs.task = { runAsync: (_, args) => requests.push(args) };
  const ctx = { HSRect };
  loadConfig(hs, ctx);
  assert.deepEqual(win.frame, screen.frame);
  const away = () => ctx.hideOthers(["com.apple.Safari"]);
  away();
  away();
  assert.deepEqual(win.frame, corner);
  await new Promise(setImmediate);
  assert.equal(requests.length, 0);
  Object.assign(panel, { title: "Window 123 - quick-terminal", isVisible: true });
  keys.b();
  assert.equal(requests.length, 0);
  panel.isVisible = false;
  await dismiss();
  assert.equal(requests.length, 0, "native auto-hide must not reopen the panel");
  panel.isVisible = true;
  keys.b();
  await dismiss();
  assert(requests[0].includes("dismiss=true"));
  panel.isVisible = false;
  assert.equal(requests.length, 1);
  keys.t();
  assert.deepEqual(win.frame, screen.frame);
  ctx.flush();
  assert.match(ctx.log, /Hyper-t from=com.hnc.Discord/);
  assert.match(ctx.log, /frontmost com.superlogical.rex window=5485 focused=true/);
  away();
  keys.n();
  assert.deepEqual(win.frame, new HSRect(0, 33, 882, 923));
  away();
  hs.onShutdown("reload");
  assert.deepEqual(win.frame, screen.frame);
  assert.equal(hides, 0);
  screens.push(screen);
  away();
  screens.pop();
  app.allWindows.push({ ...win });
  away();
  app.allWindows.pop();
  win.moveAndResize = () => false;
  away();
  assert.equal(hides, 3);
  ctx.log = "old entry\n".repeat(30000);
  win.frame = corner;
  keys.t();
  ctx.flush();
  assert(ctx.log.length < 256 * 1024);
  assert.match(ctx.log, /could not resize com.superlogical.rex window=5485/);
});

test("a slow app launch cannot dismiss a newer Hyper-W request", async () => {
  const keys = {};
  let finish, lookups = 0, launches = 0;
  const hs = {
    application: {
      matchingBundleID(id) {
        if (id === "com.apple.Safari") lookups++;
        return null;
      },
      launchOrFocus: () => new Promise(resolve => { finish = resolve; }),
    },
    fs: { homeDirectory: () => "/test" },
    hotkey: { bind: () => true, createModal: () => ({ bind(_, k, fn) { keys[k] = fn; } }) },
    task: { runAsync() { launches++; } },
  };
  loadConfig(hs, {});
  keys.b();
  await keys.w();
  finish(true);
  await new Promise(setImmediate);
  assert.equal(launches, 1);
  assert.equal(lookups, 1);
});

test("launcher toggles only for Hyper-W or hidden panels and keeps the latest report", async () => {
  let launch, hyper, finish;
  const requests = [];
  const panel = { title: "Window 123 - quick-terminal", isVisible: true, isStandard: false };
  const app = { allWindows: [panel], isHidden: false, unhide() { this.isHidden = false; } };
  const hs = {
    application: { matchingBundleID: () => app },
    hotkey: {
      bind: () => true,
      createModal: () => ({ bind(_, key, fn) { if (key === "w") hyper = fn; } }),
    },
    fs: { homeDirectory: () => "/test" },
    task: { runAsync(path, args) {
      assert.equal(path, "/test/.config/Hammerspoon2/rex");
      requests.push(args);
      if (requests.length === 1) return new Promise(resolve => { finish = resolve; });
      if (args.includes("bootstrap=true")) return { stdout: "created\n" };
      if (args.includes("view=week") && !args.includes("opened=true")) throw new Error("missing");
      return { stdout: "" };
    } },
  };
  loadConfig(hs, { setup: fn => { launch = fn; } });
  const first = launch("day");
  await launch("week");
  await launch("month");
  finish();
  await first;
  assert.equal(requests.length, 2);
  assert(requests[0].includes("opened=true") && requests[1].includes("view=month"));
  await hyper();
  assert(!requests[2].includes("opened=true"));
  app.isHidden = true;
  await launch("week");
  assert(!app.isHidden && requests[4].includes("bootstrap=true"));
  assert(requests[5].includes("opened=true") && requests[5].includes("view=week"));
});

test("rapid layout changes, auto-hide and repeated toggles are serialized", async () => {
  const panel = { title: "Rex - quick-terminal", isVisible: true, isStandard: false };
  let finish;
  let timer;
  const requests = [];
  const launch = require("../config/hammerspoon/dashboard.js")({
    application: { matchingBundleID: () => ({ allWindows: [panel] }) },
    timer: { doAfter(_, fn) {
      timer = fn;
      return { stop() { timer = undefined; } };
    } },
    fs: { homeDirectory: () => "/test" },
    task: { runAsync(_, args) {
      requests.push(args);
      if (requests.length === 1) return new Promise(resolve => { finish = resolve; });
    } },
  }, "rex");
  async function burst(actions, visible = true) {
    requests.length = 0;
    panel.isVisible = true;
    const first = launch("week");
    for (const action of actions) await launch(action);
    assert.equal(requests.length, 1);
    const fire = timer;
    timer = undefined;
    if (actions.at(-1) !== "dismiss") assert.equal(fire, undefined);
    await fire?.();
    panel.isVisible = visible;
    finish();
    await first;
    return requests.slice(1);
  }
  const [dismiss] = await burst(["day", "dismiss"]);
  assert(dismiss.includes("dismiss=true"));
  assert.deepEqual(await burst(["dismiss"], false), []);
  const [report] = await burst(["dismiss", "month"]);
  assert(report.includes("view=month") && report.includes("opened=true"));
  const [reopen] = await burst(["dismiss", "toggle"]);
  assert.equal(reopen.at(-1), "/test/.config/rex/dashboard.lua");
  assert.deepEqual(await burst(["toggle", "toggle"]), []);
  const [toggle] = await burst(["toggle", "toggle", "toggle"]);
  assert.equal(toggle.at(-1), "/test/.config/rex/dashboard.lua");
});

test("failed opens and bootstrap errors release the launcher", async t => {
  const warnings = [];
  t.mock.method(console, "warn", message => warnings.push(message));
  const launch = require("../config/hammerspoon/dashboard.js")({
    application: { matchingBundleID: () => null },
    fs: { homeDirectory: () => "/test" },
    task: { runAsync(_, args) {
      if (!args.includes("bootstrap=true")) throw { stderr: "existing session failed" };
      if (!warnings.length) return { stdout: "" };
      throw { stderr: "bootstrap failed" };
    } },
  }, "rex");
  await launch("month");
  await launch();
  assert.deepEqual(warnings, ["Tracker: existing session failed", "Tracker: bootstrap failed"]);
});

test("Tracker follows data changes and wake without polling", (t) => {
  const fs = require("node:fs");
  const { DatabaseSync } = require("node:sqlite");
  let wake, change, reads = 0, watching = false, starts = 0;
  const timers = new Set();
  const dir = fs.mkdtempSync(require("node:os").tmpdir() + "/tracker-menu-");
  const path = dir + "/tracker.sqlite3";
  let db;
  t.after(() => {
    db?.close();
    require("node:child_process").execFileSync("trash", [dir]);
  });
  let now = Date.parse("2026-12-23T01:12:30Z");
  t.mock.method(Date, "now", () => now);
  const item = {
    setMenu(menu) { this.menu = menu; },
    setTooltip(text) { this.tooltip = text; },
    show() { this.visible = true; },
    hide() { this.visible = false; },
  };
  global.hs = {
    menubar: { create: () => item },
    power: { on: (_, fn) => { wake = fn; } },
    fs: {
      attributes(file) { reads++; return fs.existsSync(file) ? {} : null; },
      createPathWatcher: path => ({
        setCallback(fn) {
          assert.equal(path, dir);
          change = flag => fn([flag ? dir : dir + "/tracker.sqlite3"], [flag ? [flag] : []]);
          return this;
        },
        start() { assert(!watching); watching = true; starts++; },
        stop() { watching = false; },
      }),
    },
    timer: {
      doAfter(delay, fn) {
        const timer = { delay, fn, stop() { timers.delete(this); } };
        timers.add(timer);
        return timer;
      },
    },
  };
  t.after(() => { delete global.hs; });
  function tick(delay) {
    const timer = [...timers].find(timer => timer.delay === delay);
    assert(timer);
    timer.stop();
    timer.fn();
  }

  setupTracker(key => key, dir);
  assert.deepEqual(item.menu.map(entry => entry.fn()), ["day", "week", "month"]);
  tick(0.2);
  assert(!fs.existsSync(path));
  db = new DatabaseSync(path);
  db.exec("CREATE TABLE intervals(task TEXT, started INTEGER, stopped INTEGER)");
  const start = db.prepare("INSERT INTO intervals(task, started) VALUES (?, ?)");
  change();
  tick(0.2);
  assert(!item.visible && !timers.size);
  change();
  const task = "An unusually long research project";
  const started = Date.parse("2026-12-21T23:00:00Z") / 1000;
  start.run(task, started);
  tick(0.2);
  assert(item.visible && item.title.endsWith("…  26h 12m"));
  assert.equal(item.tooltip, task + "  26h 12m");
  now += 30000;
  tick(30);
  assert.equal(reads, 3);
  assert.equal(item.tooltip, task + "  26h 13m");

  t.mock.method(console, "warn", () => {});
  change();
  db.exec("BEGIN EXCLUSIVE");
  tick(0.2);
  assert(item.visible);
  db.exec("UPDATE intervals SET task='Writing:A'; COMMIT");
  tick(2);
  assert.equal(item.title, "Writing:A  26h 13m");

  change();
  const first = [...timers].find(timer => timer.delay === 0.2);
  change();
  assert(timers.has(first));
  db.exec("UPDATE intervals SET task='Updated'");
  tick(0.2);
  assert(item.title.startsWith("Updated  "));
  db.prepare("UPDATE intervals SET stopped=?").run(now / 1000);
  change();
  tick(0.2);
  assert(!item.visible && !timers.size);
  start.run("Study notes", now / 1000 - 3600);
  wake();
  tick(0.2);
  assert(item.visible && item.title === "Study notes  1h");

  db.exec("UPDATE intervals SET task='a, b' WHERE stopped IS NULL");
  for (const flag of ["mustScanSubDirs", "userDropped", "kernelDropped", "rootChanged"]) {
    change(flag);
    tick(0.2);
    assert(item.title.startsWith("a, b  "));
  }
  assert(watching && starts === 2);
  change();
  db.exec("BEGIN EXCLUSIVE");
  tick(0.2);
  tick(2);
  assert(item.visible);
  tick(4);
  assert(!item.visible && timers.size === 1);
  db.exec("ROLLBACK");
  tick(8);
  assert(item.visible && item.title.startsWith("a, b  "));
});
