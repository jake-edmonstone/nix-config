"""Open only the disposable benchmark's localhost preview, never a user profile."""
import os
import sys
import time
from pathlib import Path
from urllib.parse import urlparse

from playwright.sync_api import sync_playwright

url = sys.argv[1]
assert urlparse(url).hostname in ("localhost", "127.0.0.1", "::1")
root = Path(os.environ["BENCH_OUT"]).with_suffix(".preview")
with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=os.environ["BENCH_BROWSER"], chromium_sandbox=True)
    page = browser.new_page()
    session = page.context.new_cdp_session(page)
    session.send("Performance.enable")
    page.goto(url)
    page.wait_for_function("""() => [...document.querySelectorAll('svg,canvas')].some(
        el => el.getBoundingClientRect().height > 300 && (el.tagName === 'CANVAS' || el.querySelector('use,path')))""",
                           timeout=8000)
    for _ in range(300):
        if (root / "stop").exists():
            break
        metrics = session.send("Performance.getMetrics")["metrics"]
        cpu = next(m["value"] for m in metrics if m["name"] == "TaskDuration")
        (root / "next").write_text(str(cpu))
        (root / "next").replace(root / "renderer")
        time.sleep(0.1)
    browser.close()
