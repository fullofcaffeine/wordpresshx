#!/usr/bin/env python3
"""Check the license inventories against the real lock files.

The lock-derived build-input inventory and the profile license snapshots must
be current, and LICENSES/components.json must name the same versions, commits
and digests as the lock files it describes.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Any


SHA1 = re.compile(r"[0-9a-f]{40}")
SHA256 = re.compile(r"[0-9a-f]{64}")

BUILD_INPUT_GENERATOR = "scripts/licenses/generate-build-input-inventory.py"
BUILD_INPUT_INVENTORY = "LICENSES/inventory/build-inputs.json"
BUILD_INPUT_SBOM = "LICENSES/sbom/build-inputs.spdx.json"
PROFILE_LICENSE_SNAPSHOT_GENERATOR = (
    "scripts/licenses/generate-profile-license-snapshots.py"
)
HAXE_437_COMMIT = "e0b355c6be312c1b17382603f018cf52522ec651"
HAXE_437_TREE = "55d2c4c59ed55c52fa0660e2fe385081a94b23d1"
HAXE_437_LICENSE_BLOB = "b4142af748da6420ab697e7485b105c8e6689486"
HAXE_437_LICENSE_SHA256 = (
    "f84691d619932ebfd4fa3568f8311f87ed4bf12e747e9aaa619a92cb1d2d359d"
)
HAXE_437_LICENSE_PATH = "LICENSES/evidence/licenses/haxe-4.3.7-LICENSE.txt"
REFLAXE_PHP_COPYING_SHA256 = (
    "edaef632cbb643e4e7a221717a6c441a4c1a7c918e6e4d56debc3d8739b233f6"
)


class Audit:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.errors: list[str] = []

    def check(self, condition: bool, message: str) -> None:
        if not condition:
            self.errors.append(message)

    def keys(self, value: Any, expected: set[str], context: str) -> None:
        if not isinstance(value, dict):
            self.errors.append(f"{context}: expected object")
            return
        actual = set(value)
        if actual != expected:
            self.errors.append(
                f"{context}: closed keys differ; expected {sorted(expected)}, "
                f"found {sorted(actual)}"
            )

    def read_json(self, path: Path, context: str) -> dict[str, Any]:
        try:
            value = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as error:
            self.errors.append(f"{context}: cannot read valid JSON: {error}")
            return {}
        if not isinstance(value, dict):
            self.errors.append(f"{context}: top level must be an object")
            return {}
        return value


def validate_build_input_inventory(audit: Audit) -> None:
    try:
        snapshot_check = subprocess.run(
            [
                sys.executable,
                str(audit.root / PROFILE_LICENSE_SNAPSHOT_GENERATOR),
                "--root",
                str(audit.root),
            ],
            cwd=audit.root,
            text=True,
            capture_output=True,
            check=False,
        )
    except OSError as error:
        audit.errors.append(f"cannot verify exact profile license snapshots: {error}")
        return
    audit.check(
        snapshot_check.returncode == 0,
        "exact profile license snapshots are incomplete or stale: "
        + snapshot_check.stderr.strip(),
    )
    try:
        generated = subprocess.run(
            [
                sys.executable,
                str(audit.root / BUILD_INPUT_GENERATOR),
                "--root",
                str(audit.root),
            ],
            cwd=audit.root,
            text=True,
            capture_output=True,
            check=False,
        )
    except OSError as error:
        audit.errors.append(f"cannot execute build-input inventory gate: {error}")
        return
    audit.check(
        generated.returncode == 0,
        "lock-derived build-input inventory is incomplete or stale: "
        + generated.stderr.strip(),
    )

    inventory = audit.read_json(
        audit.root / BUILD_INPUT_INVENTORY,
        "lock-derived build-input inventory",
    )
    sbom = audit.read_json(
        audit.root / BUILD_INPUT_SBOM,
        "lock-derived build-input SPDX SBOM",
    )
    audit.keys(
        inventory,
        {
            "schemaVersion",
            "inventoryId",
            "status",
            "generatedBy",
            "scope",
            "sources",
            "components",
            "unresolvedLicenseEvidence",
            "summary",
        },
        "lock-derived build-input inventory",
    )
    audit.check(
        inventory.get("schemaVersion") == 1,
        "build-input inventory schemaVersion must be 1",
    )
    audit.check(
        inventory.get("status") == "complete-lock-derived-publication-blocked",
        "build-input inventory must remain complete and publication-blocked",
    )
    components = inventory.get("components")
    sources = inventory.get("sources")
    unresolved = inventory.get("unresolvedLicenseEvidence")
    summary = inventory.get("summary", {})
    audit.check(
        isinstance(sources, list) and len(sources) > 0,
        "build-input inventory must contain tracked sources",
    )
    audit.check(
        isinstance(components, list) and len(components) > 0,
        "build-input inventory must contain normalized components",
    )
    audit.check(
        isinstance(unresolved, list),
        "build-input unresolved evidence must be an array",
    )
    if isinstance(sources, list) and isinstance(summary, dict):
        audit.check(
            summary.get("sourceCount") == len(sources),
            "build-input source summary differs",
        )
    if isinstance(components, list) and isinstance(summary, dict):
        audit.check(
            summary.get("uniqueComponentCount") == len(components),
            "build-input component summary differs",
        )
    if isinstance(unresolved, list) and isinstance(summary, dict):
        audit.check(
            summary.get("unresolvedLicenseEvidenceCount") == len(unresolved),
            "build-input unresolved summary differs",
        )
    packages = sbom.get("packages")
    audit.check(
        sbom.get("spdxVersion") == "SPDX-2.3"
        and isinstance(packages, list)
        and isinstance(components, list)
        and len(packages) == len(components),
        "SPDX build-input SBOM must cover every normalized component",
    )


def validate_components(audit: Audit, inventory: dict[str, Any]) -> dict[str, dict[str, Any]]:
    audit.keys(
        inventory,
        {"schemaVersion", "inventoryId", "status", "scope", "components", "unresolvedFindings"},
        "components inventory",
    )
    audit.check(inventory.get("schemaVersion") == 1, "components.schemaVersion must be 1")

    components = inventory.get("components")
    audit.check(isinstance(components, list), "components.components must be an array")
    component_map: dict[str, dict[str, Any]] = {}
    if isinstance(components, list):
        for index, component in enumerate(components):
            context = f"components[{index}]"
            audit.keys(
                component,
                {
                    "id",
                    "name",
                    "version",
                    "role",
                    "repository",
                    "commit",
                    "tree",
                    "artifact",
                    "distribution",
                    "declaredLicense",
                    "licenseEvidence",
                    "licenseConclusion",
                    "noticeStatus",
                    "notes",
                },
                context,
            )
            if not isinstance(component, dict):
                continue
            component_id = component.get("id")
            audit.check(isinstance(component_id, str), f"{context}.id must be a string")
            if isinstance(component_id, str):
                audit.check(component_id not in component_map, f"duplicate component id {component_id}")
                component_map[component_id] = component
            for field in ("commit", "tree"):
                value = component.get(field)
                audit.check(
                    value is None or (isinstance(value, str) and SHA1.fullmatch(value) is not None),
                    f"{context}.{field} must be null or a lowercase Git SHA-1",
                )
            artifact = component.get("artifact")
            if artifact is not None:
                audit.keys(artifact, {"name", "url", "sha256"}, f"{context}.artifact")
                if isinstance(artifact, dict):
                    audit.check(
                        isinstance(artifact.get("sha256"), str)
                        and SHA256.fullmatch(artifact["sha256"]) is not None,
                        f"{context}.artifact.sha256 must be lowercase SHA-256",
                    )
            distribution = component.get("distribution", {})
            audit.keys(
                distribution,
                {"sourceCopiedIntoRepository", "bundledInCurrentPublicArtifact", "plannedTreatment"},
                f"{context}.distribution",
            )
            if isinstance(distribution, dict):
                audit.check(
                    isinstance(distribution.get("sourceCopiedIntoRepository"), bool),
                    f"{context}.distribution.sourceCopiedIntoRepository must be boolean",
                )
            evidence = component.get("licenseEvidence")
            audit.check(
                isinstance(evidence, list) and len(evidence) > 0,
                f"{context}.licenseEvidence must be a non-empty array",
            )
            if isinstance(evidence, list):
                for evidence_index, item in enumerate(evidence):
                    evidence_context = f"{context}.licenseEvidence[{evidence_index}]"
                    audit.keys(
                        item,
                        {"kind", "locator", "blob", "sha256", "observation"},
                        evidence_context,
                    )
                    if isinstance(item, dict):
                        blob = item.get("blob")
                        sha256 = item.get("sha256")
                        audit.check(
                            blob is None
                            or (isinstance(blob, str) and SHA1.fullmatch(blob) is not None),
                            f"{evidence_context}.blob must be null or a lowercase Git SHA-1",
                        )
                        audit.check(
                            sha256 is None
                            or (isinstance(sha256, str) and SHA256.fullmatch(sha256) is not None),
                            f"{evidence_context}.sha256 must be null or lowercase SHA-256",
                        )

        ids = [item.get("id") for item in components if isinstance(item, dict)]
        audit.check(ids == sorted(ids), "component ids must be sorted")

    findings = inventory.get("unresolvedFindings")
    audit.check(isinstance(findings, list), "unresolvedFindings must be an array")
    if isinstance(findings, list):
        for index, finding in enumerate(findings):
            context = f"unresolvedFindings[{index}]"
            audit.keys(
                finding,
                {"id", "components", "blocksPublication", "resolutionRequired"},
                context,
            )
            if not isinstance(finding, dict):
                continue
            referenced = finding.get("components")
            audit.check(
                isinstance(referenced, list)
                and len(referenced) > 0
                and referenced == sorted(referenced),
                f"{context}.components must be a non-empty sorted array",
            )
            if isinstance(referenced, list):
                for component_id in referenced:
                    audit.check(
                        component_id in component_map,
                        f"{context} references unknown component {component_id}",
                    )
    return component_map


def check_equal(audit: Audit, actual: Any, expected: Any, context: str) -> None:
    audit.check(actual == expected, f"{context}: expected {expected!r}, found {actual!r}")


def validate_lock_bindings(audit: Audit, components: dict[str, dict[str, Any]]) -> None:
    upstream = audit.read_json(audit.root / "manifests/upstream.lock.json", "upstream lock")
    toolchain = audit.read_json(
        audit.root / "manifests/toolchain.lock.json", "toolchain lock"
    )
    hxx = audit.read_json(audit.root / "packages/hxx/dependency-lock.json", "HXX dependency lock")
    provenance = audit.read_json(
        audit.root / "compiler/reflaxe.php/provenance.json", "PHP compiler provenance"
    )
    haxelib = audit.read_json(
        audit.root / "compiler/reflaxe.php/haxelib.json", "PHP compiler haxelib manifest"
    )
    images = audit.read_json(audit.root / "docker/images.lock.json", "Docker image lock")
    php_quality_toolchain = audit.read_json(
        audit.root / "tooling/php-quality/toolchain.json", "PHP quality toolchain"
    )
    php_quality_lock = audit.read_json(
        audit.root / "tooling/php-quality/composer.lock", "PHP quality Composer lock"
    )

    haxe_lock = toolchain.get("compilers", {}).get("haxe", {})
    check_equal(audit, haxe_lock.get("version"), "4.3.7", "Haxe version binding")
    check_equal(audit, haxe_lock.get("commit"), HAXE_437_COMMIT, "Haxe commit binding")
    check_equal(audit, haxe_lock.get("tree"), HAXE_437_TREE, "Haxe tree binding")
    expected_haxe_locator = (
        "https://github.com/HaxeFoundation/haxe/blob/"
        f"{HAXE_437_COMMIT}/extra/LICENSE.txt"
    )
    for component_id in ("haxe-4.3.7-compiler", "haxe-4.3.7-stdlib"):
        component = components.get(component_id, {})
        check_equal(
            audit,
            component.get("commit"),
            HAXE_437_COMMIT,
            f"{component_id} commit binding",
        )
        check_equal(
            audit,
            component.get("tree"),
            HAXE_437_TREE,
            f"{component_id} tree binding",
        )
        evidence = component.get("licenseEvidence", [])
        exact = evidence[0] if isinstance(evidence, list) and evidence else {}
        check_equal(
            audit,
            exact.get("locator"),
            expected_haxe_locator,
            f"{component_id} exact license locator",
        )
        check_equal(
            audit,
            exact.get("blob"),
            HAXE_437_LICENSE_BLOB,
            f"{component_id} exact license blob",
        )
        check_equal(
            audit,
            exact.get("sha256"),
            HAXE_437_LICENSE_SHA256,
            f"{component_id} exact license SHA-256",
        )
    haxe_snapshot = audit.root / HAXE_437_LICENSE_PATH
    audit.check(
        haxe_snapshot.is_file()
        and hashlib.sha256(haxe_snapshot.read_bytes()).hexdigest()
        == HAXE_437_LICENSE_SHA256,
        "vendored Haxe 4.3.7 license snapshot must match the exact pinned source",
    )
    profile_license_expectations = {
        "gutenberg-23.4.0": {
            "locator": (
                "https://github.com/WordPress/gutenberg/blob/"
                "98a796c8780c480ef7bcfe03c42302d9564d785c/LICENSE.md"
            ),
            "blob": "ec2e73bf87194f4fc0ae489ec1091ec508a6f884",
            "sha256": (
                "ab2b32b2c482d181f7ea0a1806e22636b346f4daeed820595b118b2bff2b2888"
            ),
        },
        "gutenberg-wp70-embedded": {
            "locator": (
                "https://github.com/WordPress/gutenberg/blob/"
                "a2a354cf35e5b69c3330d6c1cfd42d8dc2efb9fd/LICENSE.md"
            ),
            "blob": "ec2e73bf87194f4fc0ae489ec1091ec508a6f884",
            "sha256": (
                "ab2b32b2c482d181f7ea0a1806e22636b346f4daeed820595b118b2bff2b2888"
            ),
        },
        "wordpress-7.0": {
            "locator": (
                "https://github.com/WordPress/wordpress-develop/blob/"
                "26b68024931348d267b70e2a29910e1320d0094f/src/license.txt"
            ),
            "blob": "2d9ed1ab7973bd961ba9463cb6b254416ee97cc0",
            "sha256": (
                "dec703cdb49042ca367f71c3982dee4552ffef395225f1fe9f14d29a4a0cb0ff"
            ),
        },
    }
    for component_id, expected in profile_license_expectations.items():
        evidence = components.get(component_id, {}).get("licenseEvidence", [])
        exact = evidence[0] if isinstance(evidence, list) and evidence else {}
        for field, expected_value in expected.items():
            check_equal(
                audit,
                exact.get(field),
                expected_value,
                f"{component_id} exact license {field}",
            )

    entries = upstream.get("entries", {}) if isinstance(upstream, dict) else {}
    genes = entries.get("genes-ts", {}) if isinstance(entries, dict) else {}
    genes_component = components.get("genes-ts-1.33.0", {})
    for field in ("version", "commit", "tree"):
        check_equal(audit, genes_component.get(field), genes.get(field), f"Genes {field} binding")
    genes_artifact = genes.get("releaseArtifact", {})
    component_artifact = genes_component.get("artifact", {})
    for field in ("url", "sha256"):
        check_equal(
            audit,
            component_artifact.get(field),
            genes_artifact.get(field),
            f"Genes artifact {field} binding",
        )

    wp = entries.get("wp70-release", {}).get("wordpressSource", {})
    wp_component = components.get("wordpress-7.0", {})
    for field in ("commit", "tree"):
        check_equal(audit, wp_component.get(field), wp.get(field), f"WordPress {field} binding")

    embedded = entries.get("wp70-release", {}).get("embeddedGutenberg", {})
    embedded_component = components.get("gutenberg-wp70-embedded", {})
    for field in ("commit", "tree"):
        check_equal(
            audit,
            embedded_component.get(field),
            embedded.get(field),
            f"embedded Gutenberg {field} binding",
        )

    forward = entries.get("gutenberg-forward-23.4", {})
    forward_source = forward.get("gutenbergSource", {})
    forward_component = components.get("gutenberg-23.4.0", {})
    for field in ("commit", "tree"):
        check_equal(
            audit,
            forward_component.get(field),
            forward_source.get(field),
            f"forward Gutenberg {field} binding",
        )
    for field in ("url", "sha256"):
        check_equal(
            audit,
            forward_component.get("artifact", {}).get(field),
            forward.get("releaseArtifact", {}).get(field),
            f"forward Gutenberg artifact {field} binding",
        )

    parser = hxx.get("parser", {})
    parser_component = components.get("tink-hxx-0.25.1", {})
    for field in ("version", "commit", "tree"):
        check_equal(audit, parser_component.get(field), parser.get(field), f"tink_hxx {field} binding")
    for field in ("url", "sha256"):
        check_equal(
            audit,
            parser_component.get("artifact", {}).get(field),
            parser.get("artifact", {}).get(field),
            f"tink_hxx artifact {field} binding",
        )

    dependency_ids = {
        "html-entities": "html-entities-1.0.0",
        "reflaxe": "reflaxe-4.0.0-beta",
        "tink_anon": "tink-anon-0.7.0",
        "tink_core": "tink-core-2.1.1",
        "tink_macro": "tink-macro-0.23.0",
        "tink_parse": "tink-parse-0.4.1",
    }
    dependencies = hxx.get("dependencies", [])
    audit.check(
        isinstance(dependencies, list)
        and {item.get("name") for item in dependencies if isinstance(item, dict)}
        == set(dependency_ids),
        "HXX dependency closure must remain the exact six-component set",
    )
    if isinstance(dependencies, list):
        for dependency in dependencies:
            if not isinstance(dependency, dict) or dependency.get("name") not in dependency_ids:
                continue
            component = components.get(dependency_ids[dependency["name"]], {})
            check_equal(
                audit,
                component.get("version"),
                dependency.get("version"),
                f"{dependency['name']} version binding",
            )
            for field in ("commit", "tree"):
                if field in dependency:
                    check_equal(
                        audit,
                        component.get(field),
                        dependency.get(field),
                        f"{dependency['name']} {field} binding",
                    )
            if "sha256" in dependency:
                for component_field, dependency_field in (("url", "url"), ("sha256", "sha256")):
                    check_equal(
                        audit,
                        component.get("artifact", {}).get(component_field),
                        dependency.get(dependency_field),
                        f"{dependency['name']} artifact {component_field} binding",
                    )

    lix_component = components.get("lix-15.12.4", {})
    lix = hxx.get("toolchain", {}).get("lix", {})
    check_equal(audit, lix_component.get("version"), lix.get("version"), "Lix version binding")
    for field in ("url", "sha256"):
        check_equal(
            audit,
            lix_component.get("artifact", {}).get(field),
            lix.get("artifact", {}).get(field),
            f"Lix artifact {field} binding",
        )

    compiler_component = components.get("reflaxe-php-port-origin", {})
    origin = provenance.get("origin", {})
    for field in ("repository", "commit", "tree"):
        check_equal(
            audit,
            compiler_component.get(field),
            origin.get(field),
            f"PHP compiler origin {field} binding",
        )
    check_equal(
        audit,
        compiler_component.get("declaredLicense"),
        origin.get("license"),
        "PHP compiler origin license binding",
    )
    audit.check(haxelib.get("version") == "0.0.0", "reflaxe.php must remain internal version 0.0.0")
    audit.check(haxelib.get("license") == "GPL", "reflaxe.php haxelib license must remain GPL")
    audit.check(
        provenance.get("destination", {}).get("releaseEligible") is False,
        "reflaxe.php publication must remain ineligible",
    )
    origin_license = origin.get("licenseEvidence", {})
    check_equal(
        audit,
        origin_license.get("sourcePath"),
        "LICENSE",
        "PHP compiler origin license path",
    )
    check_equal(
        audit,
        origin_license.get("completeLicensePath"),
        "COPYING",
        "PHP compiler complete license path",
    )
    check_equal(
        audit,
        origin_license.get("completeLicenseSha256"),
        REFLAXE_PHP_COPYING_SHA256,
        "PHP compiler complete license SHA-256",
    )
    compiler_copying = audit.root / "compiler/reflaxe.php/COPYING"
    audit.check(
        compiler_copying.is_file()
        and hashlib.sha256(compiler_copying.read_bytes()).hexdigest()
        == REFLAXE_PHP_COPYING_SHA256,
        "reflaxe.php must carry the content-bound complete GPLv2 text",
    )
    distribution_materials = provenance.get("destination", {}).get(
        "distributionMaterials", {}
    )
    check_equal(
        audit,
        distribution_materials,
        {
            "sourceArchive": "deterministic-complete-package-source",
            "noticePath": "LICENSE.md",
            "completeLicensePath": "COPYING",
            "fileLevelProvenancePath": "provenance.json",
            "embeddedSourceManifest": "package-source.json",
        },
        "PHP compiler distribution materials",
    )

    php_quality_component = components.get("php-quality-build-tool-graph", {})
    php_quality_composer = php_quality_toolchain.get("composer", {})
    check_equal(
        audit,
        php_quality_component.get("artifact", {}).get("url"),
        php_quality_composer.get("artifactUrl"),
        "PHP quality Composer artifact URL binding",
    )
    check_equal(
        audit,
        php_quality_component.get("artifact", {}).get("sha256"),
        php_quality_composer.get("artifactSha256"),
        "PHP quality Composer artifact SHA-256 binding",
    )
    php_quality_lock_sha256 = hashlib.sha256(
        (audit.root / "tooling/php-quality/composer.lock").read_bytes()
    ).hexdigest()
    check_equal(
        audit,
        php_quality_component.get("version"),
        "composer.lock@" + php_quality_lock_sha256[:12],
        "PHP quality component lock identity",
    )
    packages = php_quality_lock.get("packages-dev", [])
    audit.check(
        isinstance(packages, list) and len(packages) == 10,
        "PHP quality Composer lock must retain ten exact build packages",
    )
    if isinstance(packages, list):
        licenses = sorted(
            {
                license_id
                for package in packages
                if isinstance(package, dict)
                for license_id in package.get("license", [])
                if isinstance(license_id, str)
            }
        )
        check_equal(
            audit,
            licenses,
            ["BSD-3-Clause", "LGPL-3.0-or-later", "MIT"],
            "PHP quality Composer package license declarations",
        )

    image_map = images.get("images", {})
    audit.check(
        isinstance(image_map, dict)
        and sorted(image_map)
        == [
            "mariadb",
            "mysql",
            "node",
            "php74Floor",
            "php84Cli",
            "playwright",
            "wordpress70Php84",
            "wordpressCurrentPhp84",
            "wordpressPhp74Apache",
            "wpCli212Php84",
        ],
        "Docker image inventory must remain the exact ten digest-pinned test inputs",
    )
    if isinstance(image_map, dict):
        for image_id, image in image_map.items():
            reference = image.get("reference") if isinstance(image, dict) else None
            audit.check(
                isinstance(reference, str) and "@sha256:" in reference,
                f"Docker image {image_id} must use a digest reference",
            )


def main() -> int:
    parser = argparse.ArgumentParser()
    default_root = Path(__file__).resolve().parents[2]
    parser.add_argument("--root", type=Path, default=default_root)
    parser.add_argument("--components", type=Path)
    args = parser.parse_args()

    root = args.root.resolve()
    components_path = (
        args.components.resolve() if args.components else root / "LICENSES/components.json"
    )
    audit = Audit(root)
    validate_build_input_inventory(audit)
    inventory = audit.read_json(components_path, "component inventory")
    if inventory:
        component_map = validate_components(audit, inventory)
    else:
        component_map = {}
    if component_map:
        validate_lock_bindings(audit, component_map)

    if audit.errors:
        for error in audit.errors:
            print(f"license audit error: {error}", file=sys.stderr)
        return 1

    print("license inventory audit passed: inventories match the lock files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
