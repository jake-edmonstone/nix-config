// Rex exposes a toggle, while menu and layout commands request a particular state.
module.exports = function createDashboard(hs, bundleID) {
  const dir = hs.fs.homeDirectory() + "/.config";
  const script = dir + "/rex/dashboard.lua";
  const run = (...args) => hs.task.runAsync(dir + "/Hammerspoon2/rex",
    ["--autostart=false", "do", ...args], { timeout: 5 });

  async function perform(action) {
    const rex = hs.application.matchingBundleID(bundleID);
    const visible = rex && !rex.isHidden && rex.allWindows.some(win =>
      win.isVisible && !win.isStandard && win.title?.endsWith(" - quick-terminal"));
    const show = (...args) => run("-s", "quick-terminal", script, ...args);
    if (action === "dismiss") {
      // Focus loss can already have hidden the panel while this request waited.
      if (visible) await show("dismiss=true");
      return;
    }

    // Toggling Quick Terminal while Rex is hidden also raises its main window.
    if (rex?.isHidden) rex.unhide();
    const report = action === "toggle" ? [] : ["view=" + action];
    try {
      await show(...report, ...(visible && report.length ? ["opened=true"] : []));
    } catch (error) {
      // Bootstrap only creates a missing session. Keep other errors intact.
      const result = await run("--all", script, "bootstrap=true");
      if (result.stdout.trim() !== "created") throw error;
      await show(...report, "opened=true");
    }
  }

  let running = false;
  let pending = [];
  async function enqueue(action) {
    // Only the latest absolute request matters. Adjacent toggles cancel in pairs.
    if (action !== "toggle") pending = [action];
    else if (pending[pending.length - 1] === "toggle") pending.pop();
    else pending.push(action);
    if (running) return;
    running = true;
    try {
      while (pending.length) {
        try {
          await perform(pending.shift());
        } catch (error) {
          console.warn("Timewarrior: " + (error.stderr || error));
        }
      }
    } finally {
      running = false;
    }
  }

  let dismissal;
  return function request(action = "toggle") {
    dismissal?.stop();
    dismissal = undefined;
    if (action !== "dismiss") return enqueue(action);

    // Give Rex time to auto-hide. Refocusing the same app can leave the panel up.
    pending = [];
    dismissal = hs.timer.doAfter(0.1, () => {
      dismissal = undefined;
      return enqueue("dismiss");
    });
  };
};
