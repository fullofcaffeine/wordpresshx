#!/usr/bin/env python3
"""Positive and fail-closed mutation tests for the license inventory check."""

from __future__ import annotations

import copy
import json
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Callable


ROOT = Path(__file__).resolve().parents[2]
CHECKER = ROOT / "scripts/licenses/check-license-policy.py"
COMPONENTS_PATH = ROOT / "LICENSES/components.json"
BUILD_INPUT_TEST = ROOT / "scripts/licenses/test-build-input-inventory.py"


def run_checker(*arguments: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        [sys.executable, str(CHECKER), "--root", str(ROOT), *arguments],
        cwd=ROOT,
        text=True,
        capture_output=True,
        check=False,
    )


def expect(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def run_mutation(
    name: str,
    components: dict[str, Any],
    mutate: Callable[[dict[str, Any]], None],
) -> None:
    mutated = copy.deepcopy(components)
    mutate(mutated)
    with tempfile.TemporaryDirectory(prefix=f"wordpresshx-license-{name}-") as temporary:
        components_path = Path(temporary) / "components.json"
        components_path.write_text(
            json.dumps(mutated, indent=2, sort_keys=False) + "\n",
            encoding="utf-8",
        )
        result = run_checker("--components", str(components_path))
    expect(result.returncode == 1, f"mutation {name} unexpectedly passed: {result.stdout}")
    expect("license audit error:" in result.stderr, f"mutation {name} lacked an audit error")


def set_component_field(
    inventory: dict[str, Any], component_id: str, field: str, value: object
) -> None:
    component = next(
        item for item in inventory["components"] if item["id"] == component_id
    )
    component[field] = value


def main() -> int:
    components = json.loads(COMPONENTS_PATH.read_text(encoding="utf-8"))
    build_inputs = subprocess.run(
        [sys.executable, str(BUILD_INPUT_TEST)],
        cwd=ROOT,
        text=True,
        capture_output=True,
        check=False,
    )
    expect(
        build_inputs.returncode == 0,
        "lock-derived build-input inventory failed:\n"
        + build_inputs.stdout
        + build_inputs.stderr,
    )
    normal = run_checker()
    expect(normal.returncode == 0, f"ordinary inventory validation failed:\n{normal.stderr}")

    run_mutation(
        "remove-wordpress-component",
        components,
        lambda inventory: inventory.__setitem__(
            "components",
            [item for item in inventory["components"] if item["id"] != "wordpress-7.0"],
        ),
    )
    run_mutation(
        "stale-haxe-commit",
        components,
        lambda inventory: set_component_field(
            inventory, "haxe-4.3.7-compiler", "commit", "0" * 40
        ),
    )
    run_mutation(
        "stale-genes-version",
        components,
        lambda inventory: set_component_field(
            inventory, "genes-ts-1.33.0", "version", "1.32.0"
        ),
    )
    run_mutation(
        "unsorted-components",
        components,
        lambda inventory: inventory["components"].reverse(),
    )
    run_mutation(
        "finding-names-unknown-component",
        components,
        lambda inventory: inventory["unresolvedFindings"][0].__setitem__(
            "components", ["no-such-component"]
        ),
    )
    print(
        "license inventory tests passed: lock-derived inventory, 1 positive, "
        "5 lock-binding and structure mutations"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
