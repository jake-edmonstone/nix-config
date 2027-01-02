import json
import sys

import storage


def parse_range(start, end):
    # Keep date parsing off the dashboard's start/stop path.
    from datetime import date, datetime

    def parse(text, day):
        if len(text) == 5:
            text = f"{day} {text}"
        try:
            return datetime.strptime(text, "%Y-%m-%d %H:%M")
        except ValueError:
            raise ValueError("Use HH:MM or YYYY-MM-DD HH:MM") from None

    def epoch(value):
        stamp = int(value.timestamp())
        if datetime.fromtimestamp(stamp) != value:
            raise ValueError(f"Nonexistent local time: {value}")
        if value.replace(fold=1).timestamp() != stamp:
            raise ValueError(f"Ambiguous local time: {value}")
        return stamp

    first = parse(start, date.today())
    return epoch(first), epoch(parse(end, first.date()))


def main(args):
    db = storage.connect()
    match args:
        case ["--export", ("start" | "stop"), *_]:
            dispatch(db, args[1:])
            return storage.export(db)
    return dispatch(db, args)


def dispatch(db, args):
    match args:
        case ["start", task]:
            return storage.start(db, task)
        case ["stop"]:
            return storage.stop(db)
        case ["stop", expected]:
            if not expected.isdecimal() or len(expected) > 19 or not 0 < int(expected) < 2**63:
                raise ValueError("Expected a positive 64-bit interval ID")
            return storage.stop(db, int(expected))
        case ["current"]:
            return storage.current(db)
        case ["add", task, start, end]:
            return storage.add(db, task, *parse_range(start, end))
        case ["export"]:
            return storage.export(db)
        case _:
            raise ValueError("Usage: tracker [--export] start NAME | [--export] stop [ID] | add NAME START END | current | export")


if __name__ == "__main__":
    try:
        print(json.dumps(main(sys.argv[1:]), ensure_ascii=False))
    except (OSError, ValueError, storage.sqlite3.Error) as error:
        sys.exit(str(error))
