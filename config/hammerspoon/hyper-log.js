module.exports = function createHyperLog(hs) {
  // Batch writes off the hotkey path. Never log window titles or input text.
  const logPath = hs.fs.homeDirectory() + "/Library/Logs/hammerspoon-hyper.log";
  let logBuffer = "";
  let logTimer;
  function flushLog() {
    logTimer = undefined;
    if (!logBuffer) return;
    const lines = logBuffer;
    logBuffer = "";
    const size = hs.fs.attributes(logPath)?.size ?? 0;
    if (size > 256 * 1024) {
      const tail = (hs.fs.read(logPath) ?? "").slice(-128 * 1024);
      if (!hs.fs.write(logPath, tail.slice(tail.indexOf("\n") + 1) + lines)) console.warn("Hyper: log rotation failed");
    } else if (!hs.fs.append(logPath, lines)) console.warn("Hyper: log append failed");
  }

  function trace(message) {
    logBuffer += new Date().toISOString() + " " + message + "\n";
    logTimer ??= hs.timer.doAfter(0.05, flushLog);
  }

  function warn(message) {
    trace(message);
    console.warn("Hyper: " + message);
  }

  return { trace, warn, flushLog };
};
