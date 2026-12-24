module.exports = function setupTimewarrior(openTimewarrior) {
  const home = hs.fs.homeDirectory();
  const dir = `${home}/.local/share/timewarrior/data`;
  const item = hs.menubar.create(true);
  item.setMenu([
    { title: "Today", fn: () => openTimewarrior("day") },
    { title: "This week", fn: () => openTimewarrior("week") },
    { title: "This month", fn: () => openTimewarrior("month") },
  ]);

  let minute;
  function display(interval) {
    if (!interval || interval.end) {
      minute?.stop();
      item.hide();
      return;
    }
    const start = Date.parse(interval.start.replace(
      /^(\d{4})(\d\d)(\d\d)T(\d\d)(\d\d)(\d\d)Z$/, "$1-$2-$3T$4:$5:$6Z"
    ));
    if (!Number.isFinite(start)) throw new Error("Invalid Timewarrior start");
    const tags = interval.tags ?? [];
    const task = tags.map(tag => {
      const name = tags.length === 1 ? tag.replace(/^task:/, "") : tag;
      return /[",]/.test(name) ? JSON.stringify(name) : name;
    }).join(", ") || "Untagged";
    const chars = Array.from(task);
    const label = chars.length > 24 ? chars.slice(0, 23).join("") + "…" : task;
    function tick() {
      const ms = Math.max(0, Date.now() - start);
      const minutes = Math.floor(ms / 60000);
      const hours = Math.floor(minutes / 60);
      const elapsed = [hours && `${hours}h`, (!hours || minutes % 60) && `${minutes % 60}m`]
        .filter(Boolean).join(" ");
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
  let running = false;
  let pending = false;
  let failures = 0;

  // Coalesce filesystem events into at most one follow-up export while timew runs.
  function schedule(delay) {
    if (running) {
      pending = true;
      return;
    }
    timer?.stop();
    timer = hs.timer.doAfter(delay, refresh);
  }

  async function latestInterval() {
    // :active misses overnight intervals. @1 fails on an empty database.
    try {
      const result = await hs.task.runAsync(`${home}/.config/Hammerspoon2/timew`,
        ["export", "@1"], { timeout: 5 });
      return JSON.parse(result.stdout)[0];
    } catch (error) {
      if (error.exitCode === 255 && error.stderr?.includes("ID '@1' does not correspond to any tracking.")) return;
      throw error;
    }
  }

  async function refresh() {
    timer = undefined;
    running = true;
    let next;
    try {
      const latest = await latestInterval();
      if (!pending) display(latest);
      failures = 0;
    } catch (error) {
      if (!failures) console.warn(`Timewarrior: ${error}`);
      failures += 1;
      if (failures === 3) display(null);
      next = Math.min(60, 2 ** failures);
    } finally {
      running = false;
      if (pending) next = 0.2;
      pending = false;
      if (next) schedule(next);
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
    if (changes.some(flag => rescan.has(flag)) || paths.some(path => path.endsWith(".data"))) schedule(0.2);
  }).start();
  hs.power.on("systemDidWake", () => schedule(0.2));
  schedule(0.2);
};
