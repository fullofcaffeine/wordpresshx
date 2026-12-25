#!/usr/bin/env python3
"""Start a lane's containers; when they do not start, show why before the lane removes them.

  python3 scripts/wordpress/start-containers.py docker compose OPTION... up ARGUMENT...

Runs the command once and exits with its status. When it fails, this prints to
stderr, for each container of the Compose project that is not healthy (or, when
it has no health check, does not run): its state, the outputs of its last health
checks (Docker keeps five) and the end of its log. It never prints a container's
configuration, which holds the passwords.
"""

from __future__ import annotations

import json
import subprocess
import sys

# A database writes about 80 lines while it creates its files, then up to three
# for each of the 60 health checks that fail before it counts as unhealthy.
LOG_LINES = "300"


def say(message: str) -> None:
    print(message, file=sys.stderr, flush=True)


def output(command: list[str]) -> str:
    return subprocess.run(command, stdout=subprocess.PIPE, text=True, errors="replace", check=False).stdout


def report(compose: list[str]) -> None:
    identifiers = output([*compose, "ps", "--all", "--quiet"]).split()
    containers = json.loads(output(["docker", "inspect", *identifiers]) or "[]") if identifiers else []
    failed = False
    for container in containers:
        state = container["State"]
        health = state.get("Health")
        if state["Status"] == "running" and (health is None or health["Status"] == "healthy"):
            continue
        failed = True
        name = container["Name"].lstrip("/")
        facts = {key: value for key, value in state.items() if key != "Health"}
        say(f"--- {name}: {health['Status'] if health else state['Status']}, state {json.dumps(facts)}")
        for check in (health or {}).get("Log") or []:
            say(f"--- {name}: health check {check['Start']} to {check['End']}, exit {check['ExitCode']}: {check['Output'].strip()}")
        say(f"--- {name}: last {LOG_LINES} lines of its log")
        subprocess.run(["docker", "logs", "--timestamps", "--tail", LOG_LINES, container["Id"]], stdout=sys.stderr, check=False)
        say(f"--- {name}: end of its log")
    if not failed:
        say("--- no container of this lane is unhealthy or stopped")


def main(command: list[str]) -> int:
    if "up" not in command:
        say("usage: start-containers.py docker compose OPTION... up ARGUMENT...")
        return 2
    status = subprocess.run(command, check=False).returncode
    if status != 0:
        say(f"the containers did not start (exit status {status})")
        report(command[: command.index("up")])
    return status if status >= 0 else 128 - status


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
