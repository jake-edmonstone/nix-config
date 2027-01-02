import os
import sqlite3
import time


def connect():
    root = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    folder = os.path.join(root, "tracker")
    os.makedirs(folder, mode=0o700, exist_ok=True)
    db = sqlite3.connect(os.path.join(folder, "tracker.sqlite3"), timeout=2)
    db.row_factory = sqlite3.Row
    if not db.execute("PRAGMA user_version").fetchone()[0]:
        db.executescript("""
            BEGIN IMMEDIATE;
            CREATE TABLE IF NOT EXISTS intervals (
                id INTEGER PRIMARY KEY,
                task TEXT NOT NULL CHECK (length(trim(task)) > 0),
                started INTEGER NOT NULL,
                stopped INTEGER CHECK (stopped >= started)
            );
            CREATE UNIQUE INDEX IF NOT EXISTS one_active_timer
                ON intervals ((1)) WHERE stopped IS NULL;
            PRAGMA user_version = 1;
            COMMIT;
        """)
    return db


def current(db):
    row = db.execute("SELECT * FROM intervals WHERE stopped IS NULL").fetchone()
    return dict(row) if row else None


def _transition_time(db):
    # Backfilled intervals can have newer IDs than the latest timer.
    now = int(time.time())
    last, = db.execute("SELECT max(coalesce(stopped, started)) FROM intervals").fetchone()
    if last is not None and now < last:
        raise ValueError("Clock is behind the last tracker event. Check the system time and retry.")
    return now


def _task_name(task):
    task = task.strip()
    if not task:
        raise ValueError("Empty task")
    return task


def start(db, task):
    task = _task_name(task)
    with db:
        db.execute("BEGIN IMMEDIATE")
        active = current(db)
        if not active or active["task"] != task:
            now = _transition_time(db)
            db.execute("UPDATE intervals SET stopped=? WHERE stopped IS NULL", (now,))
            db.execute("INSERT INTO intervals(task, started) VALUES (?, ?)", (task, now))
        return current(db)


def stop(db, expected=None):
    with db:
        db.execute("BEGIN IMMEDIATE")
        active = current(db)
        if not active or (expected is not None and active["id"] != expected):
            return False
        db.execute("UPDATE intervals SET stopped=? WHERE id=?", (_transition_time(db), active["id"]))
        return True


def export(db):
    return [dict(row) for row in db.execute("SELECT * FROM intervals ORDER BY started, id")]


def add(db, task, started, stopped):
    task = _task_name(task)
    if started >= stopped:
        raise ValueError("End must be after start; include both dates for overnight work")
    if stopped > time.time():
        raise ValueError("End cannot be in the future")
    with db:
        db.execute("BEGIN IMMEDIATE")
        # Adjacent intervals are fine; a running timer has no upper bound.
        conflict = db.execute("""
            SELECT id FROM intervals WHERE started < ?
            AND (stopped IS NULL OR (stopped > ? AND stopped > started)) LIMIT 1
        """, (stopped, started)).fetchone()
        if conflict:
            raise ValueError(f"Overlaps interval {conflict['id']}")
        return dict(db.execute("""
            INSERT INTO intervals(task, started, stopped) VALUES (?, ?, ?) RETURNING *
        """, (task, started, stopped)).fetchone())
