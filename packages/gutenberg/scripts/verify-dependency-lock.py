#!/usr/bin/env python3
"""Verify the immutable Genes pin and TypeScript tooling closure."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import sys
import tarfile
import urllib.request
import zipfile
from pathlib import Path


PACKAGE_ROOT = Path(__file__).resolve().parents[1]
REPOSITORY_ROOT = PACKAGE_ROOT.parents[1]
sys.path.insert(0, str(REPOSITORY_ROOT / "scripts/lib"))
import genes_pin  # noqa: E402
LOCK_PATH = PACKAGE_ROOT / "dependency-lock.json"
ARCHITECTURE_PATH = REPOSITORY_ROOT / "manifests/browser-build-architecture.json"
UPSTREAM_LOCK_PATH = REPOSITORY_ROOT / "manifests/upstream.lock.json"

SHA256 = re.compile(r"[0-9a-f]{64}\Z")
NPM_INTEGRITY = re.compile(r"sha512-[A-Za-z0-9+/]+={0,2}\Z")


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def load_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


def hxml_lines(path: Path) -> list[str]:
    return [
        line.strip()
        for line in path.read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]


def verify_metadata(lock: dict) -> None:
    assert lock["schemaVersion"] == 1
    assert lock["status"] == "resolved-g2.5"
    assert lock["profile"] == "wp70-release"

    toolchain = lock["toolchain"]
    assert toolchain["haxe"] == "4.3.7"
    assert toolchain["lix"]["version"] == "15.12.4"
    assert toolchain["lix"]["reportedCliVersion"] == "15.12.2"
    assert toolchain["node"] == {
        "version": "22.17.0",
        "image": (
            "docker.io/library/node@sha256:"
            "b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"
        ),
    }
    assert toolchain["npm"] == "10.9.2"
    assert toolchain["typescript"] == "5.9.3"
    assert toolchain["esbuild"] == "0.27.2"
    lix_artifact = toolchain["lix"]["artifact"]
    assert SHA256.fullmatch(lix_artifact["sha256"])
    assert NPM_INTEGRITY.fullmatch(lix_artifact["npmIntegrity"])

    # The compiler entry is the repository's one Genes pin (scripts/lib/genes_pin.py).
    genes = genes_pin.from_lock(lock)
    assert not genes_pin.stale_library_files(genes), (
        "a haxe_libraries/genes-ts.hxml differs from the Genes pin: "
        "run python3 scripts/lib/genes_pin.py write"
    )

    assert len(lock["dependencies"]) == 1
    dependency = lock["dependencies"][0]
    assert dependency["name"] == "helder.set"
    assert dependency["version"] == "0.3.1"
    assert dependency["sourceKind"] == "haxelib"
    assert SHA256.fullmatch(dependency["artifact"]["sha256"])

    assert lock["policy"] == {
        "floatingVersionsAllowed": False,
        "haxelibDevAllowed": False,
        "repositoryRelativeDependencyAllowed": False,
        "mutableSiblingCheckoutAllowed": False,
        "wordpressSpecificGenesPatchAllowed": False,
        "generatedDirectNpmRangesAllowed": False,
    }

    assert load_json(PACKAGE_ROOT / ".haxerc") == {
        "version": "4.3.7",
        "resolveLibs": "scoped",
    }
    scoped_hxml = "\n".join(
        path.read_text(encoding="utf-8")
        for path in sorted((PACKAGE_ROOT / "haxe_libraries").glob("*.hxml"))
    )
    assert 'haxelib:/helder.set#0.3.1' in scoped_hxml
    assert "=dev" not in scoped_hxml
    assert "../" not in scoped_hxml
    assert "../genes" not in scoped_hxml

    common = {
        "-lib genes-ts",
        "-cp src",
        "-cp test/fixture/src",
        "-main sdk031.fixture.Main",
        "-D wordpress_hx_profile=wp70-release",
        "-D js-es=6",
        "-dce full",
        "--macro include('sdk031.fixture')",
    }
    strict = set(hxml_lines(PACKAGE_ROOT / "profiles/strict.hxml"))
    classic = set(hxml_lines(PACKAGE_ROOT / "profiles/classic.hxml"))
    default = set(hxml_lines(PACKAGE_ROOT / "profiles/default-dce.hxml"))
    assert strict == common | {
        "-D genes.ts",
        "-D genes.ts.no_extension",
        "-D genes.library",
    }
    assert classic == common | {
        "-D dts",
        "-D genes.library",
        "-D genes.no_extension",
        "-D genes.react.inline_markup",
    }
    assert default == common | {"-D genes.no_extension"}

    package_manifest = load_json(PACKAGE_ROOT / "tooling/package.json")
    assert package_manifest["private"] is True
    assert package_manifest["type"] == "module"
    assert package_manifest["engines"] == {
        "node": "22.17.0",
        "npm": "10.9.2",
    }
    assert package_manifest["devDependencies"] == {
        "esbuild": "0.27.2",
        "typescript": "5.9.3",
    }
    assert package_manifest["packageManager"] == "npm@10.9.2"

    package_lock = load_json(PACKAGE_ROOT / "tooling/package-lock.json")
    assert package_lock["lockfileVersion"] == 3
    assert package_lock["requires"] is True
    root_package = package_lock["packages"][""]
    assert root_package["devDependencies"] == package_manifest["devDependencies"]
    assert root_package["engines"] == package_manifest["engines"]
    for package_name, version in package_manifest["devDependencies"].items():
        entry = package_lock["packages"][f"node_modules/{package_name}"]
        assert entry["version"] == version
        assert entry["resolved"].startswith("https://registry.npmjs.org/")
        assert NPM_INTEGRITY.fullmatch(entry["integrity"])
    for package_path, entry in package_lock["packages"].items():
        if not package_path:
            continue
        assert "resolved" in entry, f"unresolved npm package: {package_path}"
        assert NPM_INTEGRITY.fullmatch(entry["integrity"]), (
            f"invalid npm integrity: {package_path}"
        )

    # The architecture manifest and the upstream lock both record the SDK-030
    # Genes audit; every pin must descend from that commit (checked online).
    architecture = load_json(ARCHITECTURE_PATH)
    assert architecture["profile"]["id"] == lock["profile"]
    upstream = load_json(UPSTREAM_LOCK_PATH)["entries"]["genes-ts"]
    assert architecture["compiler"]["name"] == genes_pin.NAME
    assert architecture["compiler"]["version"] == upstream["version"]
    assert architecture["compiler"]["tag"] == upstream["releaseTag"]
    assert architecture["compiler"]["commit"] == upstream["commit"]
    assert architecture["compiler"]["tree"] == upstream["tree"]
    assert (
        architecture["compiler"]["artifactSha256"]
        == upstream["releaseArtifact"]["sha256"]
    )
    assert architecture["compiler"]["mutableSiblingBuildInputAllowed"] is False
    sdk_toolchain = architecture["toolchains"]["sdkProject"]
    assert sdk_toolchain["node"]["version"] == toolchain["node"]["version"]
    assert sdk_toolchain["node"]["image"] == toolchain["node"]["image"]
    assert sdk_toolchain["packageManager"]["version"] == toolchain["npm"]
    assert sdk_toolchain["typescript"]["version"] == toolchain["typescript"]
    assert architecture["sourceOutput"]["primary"]["typecheck"] == {
        "noEmit": True,
        "target": "ES2022",
        "module": "ESNext",
        "moduleResolution": "Bundler",
        "strict": True,
        "strictNullChecks": True,
        "exactOptionalPropertyTypes": True,
        "noUncheckedIndexedAccess": True,
        "verbatimModuleSyntax": True,
        "skipLibCheck": False,
        "jsx": "react-jsx",
    }


def download(url: str) -> bytes:
    request = urllib.request.Request(
        url,
        headers={"User-Agent": "wordpresshx-sdk-031-evidence/1"},
    )
    with urllib.request.urlopen(request, timeout=90) as response:
        return response.read()


def verify_artifact(label: str, artifact: dict) -> bytes:
    data = download(artifact["url"])
    assert len(data) == artifact["sizeBytes"], f"{label} artifact size mismatch"
    assert digest(data) == artifact["sha256"], f"{label} artifact digest mismatch"
    return data


def read_zip_json(data: bytes, path: str) -> dict:
    with zipfile.ZipFile(io.BytesIO(data)) as archive:
        return json.loads(archive.read(path))


def read_tgz_json(data: bytes, path: str) -> dict:
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
        member = archive.extractfile(path)
        assert member is not None, f"missing {path} in npm artifact"
        return json.load(member)


def verify_network(lock: dict) -> None:
    lix_data = verify_artifact("Lix", lock["toolchain"]["lix"]["artifact"])
    lix_manifest = read_tgz_json(lix_data, "package/package.json")
    assert lix_manifest["name"] == "lix"
    assert lix_manifest["version"] == lock["toolchain"]["lix"]["version"]

    # Read the pinned tag from GitHub: commit, tree, release archive, Haxe
    # dependencies and descent from the SDK-030 audit commit must all agree.
    genes = genes_pin.from_lock(lock)
    assert genes_pin.resolve(genes, genes.tag) == genes, (
        "the Genes pin differs from its GitHub release"
    )

    dependency = lock["dependencies"][0]
    dependency_data = verify_artifact(dependency["name"], dependency["artifact"])
    dependency_manifest = read_zip_json(dependency_data, "haxelib.json")
    assert dependency_manifest["name"] == dependency["name"]
    assert dependency_manifest["version"] == dependency["version"]

    package_lock = load_json(PACKAGE_ROOT / "tooling/package-lock.json")
    for name, version in (("typescript", "5.9.3"), ("esbuild", "0.27.2")):
        entry = package_lock["packages"][f"node_modules/{name}"]
        data = download(entry["resolved"])
        manifest = read_tgz_json(data, "package/package.json")
        assert manifest["name"] == name
        assert manifest["version"] == version


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--metadata-only",
        action="store_true",
        help="validate committed lock linkage without network materialization",
    )
    arguments = parser.parse_args()
    lock = load_json(LOCK_PATH)
    verify_metadata(lock)
    if not arguments.metadata_only:
        verify_network(lock)
    print("G2.5 immutable browser dependency lock passed")


if __name__ == "__main__":
    main()
