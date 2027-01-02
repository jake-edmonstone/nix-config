const { DatabaseSync } = require("node:sqlite");

module.exports = function setupTracker(openTracker, dir = require("./tracker-dir.js")) {
  const path = `${dir}/tracker.sqlite3`;
  const item = hs.menubar.create(true);
  item.setMenu([
    { title: "Today", fn: () => openTracker("day") },
    { title: "This week", fn: () => openTracker("week") },
    { title: "This month", fn: () => openTracker("month") },
  ]);

  let minute;
  function display(interval) {
    if (!interval) {
      minute?.stop();
      item.hide();
      return;
    }
    const start = interval.started * 1000;
    const task = interval.task;
    const chars = Array.from(task);
    const label = chars.length > 24 ? chars.slice(0, 23).join("") + "…" : task;
    function tick() {
      const ms = Math.max(0, Date.now() - start);
      const hours = Math.floor(ms / 3600000);
      const minutes = Math.floor(ms / 60000) % 60;
      const elapsed = !hours ? `${minutes}m` : minutes ? `${hours}h ${minutes}m` : `${hours}h`;
      item.title = `${label}  ${elapsed}`;
      item.setTooltip(`${task}  ${elapsed}`);
      item.show();
      // Wake only when the displayed minute changes, relative to the task start.
      minute = hs.timer.doAfter(60 - (ms % 60000) / 1000, tick);
    }
    minute?.stop();
    tick();
  }

  let timer;
  let scheduledDelay;
  let failures = 0;

  function schedule(delay) {
    // Don't let a stream of writes keep postponing the first read.
    if (timer && scheduledDelay <= delay) return;
    timer?.stop();
    scheduledDelay = delay;
    timer = hs.timer.doAfter(delay, refresh);
  }

  function currentInterval() {
    if (!hs.fs.attributes(path)) return null;
    // Never wait on a writer on Hammerspoon's event loop. Retry via the timer.
    const db = new DatabaseSync(path, { readOnly: true, timeout: 0 });
    try {
      return db.prepare("SELECT task, started FROM intervals WHERE stopped IS NULL").get();
    } finally {
      db.close();
    }
  }

  function refresh() {
    timer = undefined;
    try {
      display(currentInterval());
      failures = 0;
    } catch (error) {
      if (!failures) console.warn(`Tracker: ${error}`);
      failures += 1;
      if (failures === 3) display(null);
      schedule(Math.min(60, 2 ** failures));
    }
  }

  const rescan = new Set(["mustScanSubDirs", "userDropped", "kernelDropped", "rootChanged"]);
  const watcher = hs.fs.createPathWatcher(dir);
  watcher.setCallback((paths, flags) => {
    const changes = flags.flat();
    if (changes.includes("rootChanged")) {
      watcher.stop();
      watcher.start();
    }
    if (changes.some(flag => rescan.has(flag)) || paths.some(path => path.endsWith("/tracker.sqlite3"))) schedule(0.2);
  }).start();
  hs.power.on("systemDidWake", () => schedule(0.2));
  schedule(0.2);
};
