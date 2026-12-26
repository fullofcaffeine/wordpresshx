#!/usr/bin/env python3
"""Validate immutable SDK container inputs without trusting mutable tags."""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any


REPOSITORY_ROOT = Path(__file__).resolve().parents[2]
LOCK_PATH = REPOSITORY_ROOT / "docker/images.lock.json"
COMPOSE_PATH = REPOSITORY_ROOT / "docker/wordpress/compose.yml"
CURRENT_COMPOSE_PATH = REPOSITORY_ROOT / "docker/wordpress/compose.current.yml"
PHP_FLOOR_DOCKERFILE_PATH = REPOSITORY_ROOT / "docker/wordpress/php-floor.Dockerfile"
WP_SOURCE_LOCK_PATH = REPOSITORY_ROOT / "profiles/wp70-release/source.lock.json"
PHP_MATRIX_PATH = (
    REPOSITORY_ROOT / "compiler/reflaxe.php/scripts/test-php-matrix.sh"
)

# The test lanes below read these entries by name.
REQUIRED_IMAGES = {"mariadb", "mysql", "php74Floor", "php84Cli", "wordpress70Php84", "wordpressCurrentPhp84", "wordpressPhp74Apache"}


class LockError(RuntimeError):
    pass


def reject_duplicate_keys(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for key, value in pairs:
        if key in result:
            raise LockError(f"duplicate JSON key: {key}")
        result[key] = value
    return result


def load_json(path: Path) -> dict[str, Any]:
    try:
        return json.loads(
            path.read_text(encoding="utf-8"),
            object_pairs_hook=reject_duplicate_keys,
        )
    except (OSError, json.JSONDecodeError) as error:
        raise LockError(f"cannot read {path.relative_to(REPOSITORY_ROOT)}: {error}")


def require(condition: bool, message: str) -> None:
    if not condition:
        raise LockError(message)


def validate_closed_lock() -> dict[str, Any]:
    lock = load_json(LOCK_PATH)
    require(lock.get("schemaVersion") == 1, "image lock schemaVersion must be 1")
    images = lock.get("images")
    require(isinstance(images, dict), "image lock must contain an images object")
    require(
        REQUIRED_IMAGES <= set(images),
        "image lock lacks an image that the test lanes use: "
        + ", ".join(sorted(REQUIRED_IMAGES - set(images))),
    )
    digest_pattern = re.compile(r"sha256:[0-9a-f]{64}\Z")
    hex_digest_pattern = re.compile(r"[0-9a-f]{64}\Z")
    for key, entry in sorted(images.items()):
        require(isinstance(entry, dict), f"{key} must be an object")
        tag = entry.get("tag")
        digest = entry.get("indexDigest")
        reference = entry.get("reference")
        require(isinstance(tag, str) and ":" in tag, f"{key} tag is invalid")
        require(
            bool(digest_pattern.fullmatch(str(digest))),
            f"{key} digest is invalid",
        )
        expected_reference = f"{str(tag).rsplit(':', 1)[0]}@{digest}"
        require(
            reference == expected_reference,
            f"{key} immutable reference does not match its digest",
        )
        platforms = entry.get("requiredPlatforms")
        require(
            isinstance(platforms, list)
            and len(platforms) > 0
            and all(isinstance(platform, str) for platform in platforms),
            f"{key} must list its required platforms",
        )

    wp_source_lock = load_json(WP_SOURCE_LOCK_PATH)
    source_distribution = wp_source_lock["distribution"]
    wordpress_entry = images["wordpress70Php84"]
    image_distribution = wordpress_entry["distribution"]
    require(
        wordpress_entry.get("expectedWordPressVersion")
        == source_distribution["versionEvidence"]["wordpressVersion"]
        == "7.0",
        "WordPress image version is not the exact wp70 release",
    )
    require(
        image_distribution.get("contentFileCount")
        == source_distribution["contentFileCount"],
        "WordPress image file count differs from the official distribution lock",
    )
    require(
        image_distribution.get("contentTreeSha256")
        == source_distribution["contentTreeSha256"],
        "WordPress image tree differs from the official distribution lock",
    )
    extras = image_distribution.get("allowedImageExtras")
    require(
        isinstance(extras, list)
        and [extra.get("path") for extra in extras]
        == [".htaccess", "wp-config-docker.php"],
        "WordPress image extras must be a closed two-file set",
    )
    for extra in extras:
        require(
            set(extra) == {"path", "sha256"},
            "WordPress image extra records must contain only path and sha256",
        )
        require(
            bool(hex_digest_pattern.fullmatch(str(extra["sha256"]))),
            f"WordPress image extra {extra['path']} has an invalid digest",
        )

    php_matrix = PHP_MATRIX_PATH.read_text(encoding="utf-8")
    for key, variable in (
        ("php74Floor", "php74_image"),
        ("php84Cli", "php84_image"),
    ):
        expected_line = f'{variable}="{images[key]["reference"]}"'
        require(
            expected_line in php_matrix,
            f"{variable} is out of sync with image lock",
        )

    compose_text = COMPOSE_PATH.read_text(encoding="utf-8")
    compose_images = re.findall(r"^\s*image:\s*(\S+)\s*$", compose_text, re.MULTILINE)
    expected_compose_images = {
        images["mysql"]["reference"],
        images["mariadb"]["reference"],
        images["wordpress70Php84"]["reference"],
    }
    require(
        set(compose_images) == expected_compose_images,
        "Compose image set changed",
    )
    require(
        len(compose_images) == 4,
        "Compose must declare two WordPress and two DB services",
    )
    require(
        compose_images.count(images["wordpress70Php84"]["reference"]) == 2,
        "Compose must use the exact WordPress image in both database lanes",
    )
    require(
        all("@sha256:" in reference for reference in compose_images),
        "Compose contains a mutable image reference",
    )

    current_images = re.findall(r"^\s*image:\s*(\S+)\s*$", CURRENT_COMPOSE_PATH.read_text(encoding="utf-8"), re.MULTILINE)
    require(
        current_images == [images["wordpressCurrentPhp84"]["reference"]],
        "compose.current.yml is out of sync with image lock",
    )

    # WordPress 7.0's files first, then the PHP 7.4 image that runs them.
    floor_images = re.findall(r"^FROM\s+(\S+)", PHP_FLOOR_DOCKERFILE_PATH.read_text(encoding="utf-8"), re.MULTILINE)
    require(
        floor_images == [images["wordpress70Php84"]["reference"], images["wordpressPhp74Apache"]["reference"]],
        "php-floor.Dockerfile is out of sync with image lock",
    )
    return lock


def resolve_remote_indexes(lock: dict[str, Any]) -> list[dict[str, Any]]:
    results = []
    for key in sorted(lock["images"]):
        entry = lock["images"][key]
        process = subprocess.run(
            ["docker", "buildx", "imagetools", "inspect", entry["tag"]],
            cwd=REPOSITORY_ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        if process.returncode != 0:
            detail = process.stderr.strip() or process.stdout.strip()
            raise LockError(f"cannot resolve {key}: {detail}")
        digest_match = re.search(
            r"^Digest:\s+(sha256:[0-9a-f]{64})\s*$",
            process.stdout,
            re.MULTILINE,
        )
        require(
            digest_match is not None,
            f"registry output for {key} has no index digest",
        )
        resolved_digest = digest_match.group(1)
        require(
            resolved_digest == entry["indexDigest"],
            f"registry digest changed for {key}: {resolved_digest}",
        )
        platforms = set(
            re.findall(
                r"^\s*Platform:\s+(\S+)\s*$",
                process.stdout,
                re.MULTILINE,
            )
        )
        missing = sorted(set(entry["requiredPlatforms"]) - platforms)
        require(
            not missing,
            f"registry index for {key} lacks platforms: {', '.join(missing)}",
        )
        results.append(
            {
                "image": key,
                "indexDigest": resolved_digest,
                "requiredPlatforms": entry["requiredPlatforms"],
                "outcome": "passed",
            }
        )
    return results


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--resolve",
        action="store_true",
        help="also resolve mutable discovery tags and compare their current indexes",
    )
    args = parser.parse_args()
    try:
        lock = validate_closed_lock()
        result: dict[str, Any] = {
            "check": "wordpresshx-image-lock-v1",
            "imageCount": len(lock["images"]),
            "offlineValidation": "passed",
        }
        if args.resolve:
            result["registryResolution"] = resolve_remote_indexes(lock)
        else:
            result["registryResolution"] = "not-requested"
        print(json.dumps(result, indent=2, sort_keys=True))
        return 0
    except (LockError, OSError) as error:
        print(f"image lock validation failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
