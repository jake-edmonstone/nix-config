const assert = require("node:assert/strict");
const test = require("node:test");
const { spawnSync } = require("node:child_process");
const setupTimewarrior = require("../config/hammerspoon/timewarrior.js");

function loadConfig(hs, context) {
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
    if (name === "./timewarrior.js") return context.setup ?? (() => {});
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
  assert.deepEqual(warnings, ["Timewarrior: existing session failed", "Timewarrior: bootstrap failed"]);
});

test("Timewarrior follows data changes and wake without polling", async (t) => {
  let wake, change, read, reads = 0, watching = false, starts = 0;
  const timers = new Set();
  const dir = "/test/.local/share/timewarrior/data";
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
      homeDirectory: () => "/test",
      createPathWatcher: path => ({
        setCallback(fn) {
          assert.equal(path, dir);
          change = flag => fn([flag ? dir : dir + "/2026-12.data"], [flag ? [flag] : []]);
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
    task: { runAsync: (path, args, options) => {
      reads++;
      assert.equal(path, "/test/.config/Hammerspoon2/timew");
      assert.equal(options.timeout, 5);
      assert.deepEqual(args, ["export", "@1"]);
      return read();
    } },
  };
  t.after(() => { delete global.hs; });
  function tick(delay, result) {
    const timer = [...timers].find(timer => timer.delay === delay);
    assert(timer);
    timer.stop();
    read = typeof result === "function" ? result : () => ({ stdout: JSON.stringify(result) });
    return timer.fn();
  }

  setupTimewarrior(key => key);
  assert.deepEqual(item.menu.map(entry => entry.fn()), ["day", "week", "month"]);
  const empty = process.env.TEST_TIMEW_HOME ? checkTimewarrior(process.env.TEST_TIMEW_HOME) : {
    exitCode: 255, stderr: "ID '@1' does not correspond to any tracking.\n",
  };
  await tick(0.2, () => Promise.reject(empty));
  assert(!item.visible && !timers.size);
  change();
  const task = "An unusually long research project";
  const start = "20261221T230000Z";
  await tick(0.2, [{ start, tags: ["task:" + task] }]);
  assert(item.visible && item.title.endsWith("…  26h 12m"));
  assert.equal(item.tooltip, task + "  26h 12m");
  now += 30000;
  await tick(30);
  assert.equal(reads, 2);
  assert.equal(item.tooltip, task + "  26h 13m");

  t.mock.method(console, "warn", () => {});
  change();
  await tick(0.2, () => Promise.reject(new Error("busy")));
  assert(item.visible);
  await tick(2, [{ start, tags: ["task:Writing", "subtask:A"] }]);
  assert.equal(item.title, "task:Writing, subtask:A  26h 13m");

  let finish;
  change();
  const reading = tick(0.2, () => new Promise(resolve => { finish = resolve; }));
  change();
  change();
  assert.equal(timers.size, 1);
  finish({ stdout: "[]" });
  await reading;
  assert(item.visible);
  await tick(0.2, [{ start, end: "20261223T011300Z" }]);
  assert(!item.visible && !timers.size);
  wake();
  await tick(0.2, [{ start: "20261223T001300Z", tags: ["task:Study notes"] }]);
  assert(item.visible && item.title === "Study notes  1h");

  for (const flag of ["mustScanSubDirs", "userDropped", "kernelDropped", "rootChanged"]) {
    change(flag);
    await tick(0.2, [{ start, tags: ["task:a, b"] }]);
    assert(item.title.startsWith('"a, b"  '));
  }
  assert(watching && starts === 2);
  change();
  const failure = () => Promise.reject({ exitCode: 255, stderr: "Cannot read database" });
  await tick(0.2, failure);
  await tick(2, failure);
  assert(item.visible);
  await tick(4, failure);
  assert(!item.visible && timers.size === 1);
  await tick(8, [{ start, tags: ["a", "b"] }]);
  assert(item.visible && item.title.startsWith("a, b  "));
});

// The Nix check runs the actual Home Manager activation in a disposable HOME.
function checkTimewarrior(home) {
  const env = { PATH: process.env.PATH, HOME: home, TZ: "UTC" };
  const run = (...args) => spawnSync("timew", args, { env, encoding: "utf8", timeout: 5000 });
  function timew(...args) {
    const result = run(...args);
    assert.equal(result.status, 0, result.stderr || result.stdout);
    return result.stdout;
  }
  assert.deepEqual(JSON.parse(timew("export")), []);
  const empty = run("export", "@1");
  assert.equal(empty.status, 255);
  timew("start", "2025-01-15T10:00:00", "task:today");
  timew("start", "2025-01-15T11:00:00", "legacy", "notes");
  timew("stop", "2025-01-15T12:00:00");
  const [first, second] = JSON.parse(timew("export"));
  assert.deepEqual(first.tags, ["task:today"]);
  assert.equal(first.end, second.start);
  assert.equal(second.end, "20250115T120000Z");
  timew("annotate", "@1", "example");
  timew("continue", "@1");
  const [active] = JSON.parse(timew("export", "@1"));
  assert.deepEqual(active.tags, ["legacy", "notes"]);
  assert.equal(active.annotation, "example");
  assert(!active.end);
  return { exitCode: empty.status, stderr: empty.stderr };
}
