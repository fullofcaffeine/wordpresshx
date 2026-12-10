#!/usr/bin/env python3
"""The one Genes pin of this repository.

The `compiler` entry of packages/gutenberg/dependency-lock.json names the Genes
release that every Haxe-to-JavaScript build here uses: the wphx CLI, the editor
builds of plugins, and the packages/gutenberg tests. Scripts read the pin with
load(). Two kinds of committed file are derived from it: the Lix library files
packages/{cli,gutenberg}/haxe_libraries/genes-ts.hxml, and the compiler.genes
component of the committed project locks (examples/*/.wphx and the project-CLI
fixture, whose effective inputs and the semantic-collector fixture's lock
digest are then regenerated).

  genes_pin.py write             write every derived file
  genes_pin.py check             fail when a derived file differs from what write produces
  genes_pin.py self-test         test the lock refusals and the stale-file check
  genes_pin.py source-root DIR   print the Genes source folder in the Lix library cache DIR
  genes_pin.py set vX.Y.Z        point the entry at another Genes release (needs the network)

`set` reads the commit and tree of the tag from GitHub and the size and SHA-256
of its release archive, refuses on any mismatch, rewrites the entry and every
derived file, and then says which license evidence to add.
"""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.request
import zipfile
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/lib"))
import fixture_git  # noqa: E402

LOCK_PATH = ROOT / "packages/gutenberg/dependency-lock.json"
UPSTREAM_LOCK_PATH = ROOT / "manifests/upstream.lock.json"
LIBRARY_FILES = (
    ROOT / "packages/cli/haxe_libraries/genes-ts.hxml",
    ROOT / "packages/gutenberg/haxe_libraries/genes-ts.hxml",
)
FIXTURE_PROJECT_LOCK = ROOT / "fixtures/project-cli/project/.wphx/project.lock.json"
SEMANTIC_COLLECTOR_CONFIG = ROOT / "fixtures/semantic-collector/config.json"
NAME = "genes-ts"
ENTRY_KEYS = ("name", "version", "tag", "repository", "commit", "tree", "releaseArtifact")
ARTIFACT_KEYS = ("name", "url", "sizeBytes", "sha256")
GITHUB = "https://github.com/"
SHA1 = re.compile(r"[0-9a-f]{40}\Z")
SHA256 = re.compile(r"[0-9a-f]{64}\Z")
VERSION = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\Z")


class PinError(Exception):
    pass


def require(condition: bool, message: str) -> None:
    if not condition:
        raise PinError(message)


@dataclass(frozen=True)
class Pin:
    version: str
    repository: str
    commit: str
    tree: str
    artifact_size: int
    artifact_sha256: str
    # The Haxe libraries Genes depends on, from the lock's `dependencies`.
    dependencies: tuple[tuple[str, str], ...]

    @property
    def tag(self) -> str:
        return "v" + self.version

    @property
    def artifact_name(self) -> str:
        return f"{NAME}-{self.version}.zip"

    @property
    def artifact_url(self) -> str:
        return f"{self.repository}/releases/download/{self.tag}/{self.artifact_name}"

    @property
    def library_path(self) -> str:
        """Where Lix keeps this Genes source, relative to its library cache."""
        return f"{NAME}/{self.version}/github/{self.commit}"

    @property
    def identity(self) -> str:
        """The component identity a wphx project lock records for this Genes."""
        return f"git:{self.repository}@{self.commit}#tree={self.tree}"

    def entry(self) -> dict[str, object]:
        return {
            "name": NAME,
            "version": self.version,
            "tag": self.tag,
            "repository": self.repository,
            "commit": self.commit,
            "tree": self.tree,
            "releaseArtifact": {
                "name": self.artifact_name,
                "url": self.artifact_url,
                "sizeBytes": self.artifact_size,
                "sha256": self.artifact_sha256,
            },
        }


def read_lock() -> dict[str, object]:
    return json.loads(LOCK_PATH.read_text(encoding="utf-8"))


def from_lock(lock: dict[str, object]) -> Pin:
    entry = lock.get("compiler")
    require(isinstance(entry, dict), "the dependency lock has no compiler entry")
    require(tuple(entry) == ENTRY_KEYS, f"the Genes entry must have exactly the keys {list(ENTRY_KEYS)}, in that order")
    artifact = entry["releaseArtifact"]
    require(isinstance(artifact, dict) and tuple(artifact) == ARTIFACT_KEYS,
            f"the Genes release artifact must have exactly the keys {list(ARTIFACT_KEYS)}, in that order")
    version = entry["version"]
    repository = entry["repository"]
    commit = entry["commit"]
    tree = entry["tree"]
    size = artifact["sizeBytes"]
    sha256 = artifact["sha256"]
    require(entry["name"] == NAME, f"the compiler entry must name {NAME}")
    require(isinstance(version, str) and VERSION.fullmatch(version) is not None, f"invalid Genes version: {version!r}")
    require(isinstance(repository, str) and repository.startswith(GITHUB) and not repository.endswith((".git", "/")),
            f"the Genes repository must be a GitHub URL: {repository!r}")
    require(isinstance(commit, str) and SHA1.fullmatch(commit) is not None, f"invalid Genes commit: {commit!r}")
    require(isinstance(tree, str) and SHA1.fullmatch(tree) is not None, f"invalid Genes tree: {tree!r}")
    require(isinstance(size, int) and not isinstance(size, bool) and size > 0, f"invalid Genes archive size: {size!r}")
    require(isinstance(sha256, str) and SHA256.fullmatch(sha256) is not None, f"invalid Genes archive SHA-256: {sha256!r}")
    dependencies = lock.get("dependencies")
    require(isinstance(dependencies, list) and len(dependencies) > 0, "the dependency lock lists no Genes dependencies")
    pairs: list[tuple[str, str]] = []
    for dependency in dependencies:
        require(isinstance(dependency, dict) and isinstance(dependency.get("name"), str) and isinstance(dependency.get("version"), str),
                f"invalid Genes dependency: {dependency!r}")
        pairs.append((dependency["name"], dependency["version"]))
    pin = Pin(version, repository, commit, tree, size, sha256, tuple(pairs))
    require(entry == pin.entry(), "the Genes tag or release artifact name or URL does not follow from the version and repository")
    return pin


def load() -> Pin:
    return from_lock(read_lock())


def library_file(pin: Pin) -> str:
    """The Lix library file for this Genes, as `lix install` would write it."""
    source = "gh://" + pin.repository.removeprefix("https://")
    lines = [f'# @install: lix --silent download "{source}#{pin.commit}" into {pin.library_path}']
    lines += [f"-lib {name}" for name, _ in pin.dependencies]
    lines += [
        f"${{HAXE_LIBCACHE}}/{pin.library_path}/extraParams.hxml",
        f"-cp ${{HAXE_LIBCACHE}}/{pin.library_path}/src",
        f"-D {NAME}={pin.version}",
    ]
    return "\n".join(lines) + "\n"


def stale_library_files(pin: Pin, paths: tuple[Path, ...] = LIBRARY_FILES) -> list[Path]:
    expected = library_file(pin)
    stale = []
    for path in paths:
        # A Windows checkout may convert line endings; the content is what counts.
        actual = path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.is_file() else None
        if actual != expected:
            stale.append(path)
    return stale


def write_library_files(pin: Pin) -> None:
    for path in LIBRARY_FILES:
        path.write_text(library_file(pin), encoding="utf-8", newline="\n")


def project_lock_paths() -> list[Path]:
    """The committed wphx project locks: the examples and the project-CLI fixture."""
    return sorted(ROOT.glob("examples/*/.wphx/project.lock.json")) + [FIXTURE_PROJECT_LOCK]


def canonical(value: object) -> bytes:
    """wordpress-hx.canonical-json.v1, as scripts/project-cli/test-contract.py writes it."""
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")


def project_lock(pin: Pin, current: bytes) -> bytes:
    """A project lock whose compiler.genes component names this Genes, with fresh digests."""
    lock = json.loads(current)
    genes = [component for component in lock["components"] if component["id"] == "compiler.genes"]
    require(len(genes) == 1, "a project lock must have exactly one compiler.genes component")
    component = genes[0]
    component["version"] = pin.version
    component["identity"] = pin.identity
    del component["lockEntrySha256"]
    component["lockEntrySha256"] = hashlib.sha256(canonical(component)).hexdigest()
    del lock["lockDigest"]
    lock["lockDigest"] = hashlib.sha256(canonical(lock)).hexdigest()
    return canonical(lock) + b"\n"


def stale_project_locks(pin: Pin) -> list[Path]:
    return [path for path in project_lock_paths() if path.read_bytes() != project_lock(pin, path.read_bytes())]


def semantic_collector_config(fixture_lock: bytes) -> bytes:
    """The semantic-collector fixture config, which binds the fixture project lock's file digest."""
    config = json.loads(SEMANTIC_COLLECTOR_CONFIG.read_text(encoding="utf-8"))
    binding = config["toolchainLock"]
    require(binding["path"] == FIXTURE_PROJECT_LOCK.relative_to(ROOT).as_posix(),
            "the semantic-collector fixture binds another toolchain lock")
    binding["sha256"] = hashlib.sha256(fixture_lock).hexdigest()
    return (json.dumps(config, indent=2) + "\n").encode("utf-8")


def stale_semantic_collector_config(pin: Pin) -> list[Path]:
    expected = semantic_collector_config(project_lock(pin, FIXTURE_PROJECT_LOCK.read_bytes()))
    return [] if SEMANTIC_COLLECTOR_CONFIG.read_bytes() == expected else [SEMANTIC_COLLECTOR_CONFIG]


def write_project_locks(pin: Pin) -> None:
    for path in stale_project_locks(pin):
        path.write_bytes(project_lock(pin, path.read_bytes()))
    SEMANTIC_COLLECTOR_CONFIG.write_bytes(semantic_collector_config(FIXTURE_PROJECT_LOCK.read_bytes()))
    # The fixture's effective inputs and event streams carry its lock digests;
    # the contract test regenerates them (it changes nothing when they are current).
    subprocess.run([sys.executable, str(ROOT / "scripts/project-cli/test-contract.py"), "--update"], check=True)


def stale_files(pin: Pin) -> list[Path]:
    """Every file derived from the pin that differs from what write produces."""
    return stale_library_files(pin) + stale_project_locks(pin) + stale_semantic_collector_config(pin)


def write_files(pin: Pin) -> None:
    write_library_files(pin)
    write_project_locks(pin)


def source_root(pin: Pin, cache: Path) -> Path:
    return cache / pin.library_path / "src"


def baseline_commit() -> str:
    """The Genes commit of the SDK-030 audit; every pin must descend from it."""
    commit = json.loads(UPSTREAM_LOCK_PATH.read_text(encoding="utf-8"))["entries"][NAME]["commit"]
    require(isinstance(commit, str) and SHA1.fullmatch(commit) is not None, "invalid SDK-030 Genes commit")
    return commit


def download(url: str) -> bytes | None:
    request = urllib.request.Request(url, headers={"User-Agent": "wordpresshx-genes-pin/1"})
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return response.read()
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise


def git(*arguments: str) -> str:
    return subprocess.run(["git", *arguments], text=True, capture_output=True, check=True).stdout.strip()


def resolve(pin: Pin, tag: str) -> Pin:
    """Read the release `tag` of the pinned repository from the network.

    Returns the pin for that release, with the same repository and
    dependencies. Raises PinError when the tag is missing, does not descend
    from the SDK-030 audit commit, has other Haxe dependencies, or when its
    release archive or the archive's published checksum disagree.
    """
    require(tag.startswith("v") and VERSION.fullmatch(tag[1:]) is not None, f"not a release tag: {tag!r}")
    version = tag[1:]
    dependencies = dict(pin.dependencies)
    # The temporary repository below must never resolve to this checkout.
    fixture_git.drop_local_variables()
    advertised: dict[str, str] = {}
    for line in git("ls-remote", "--tags", pin.repository, f"refs/tags/{tag}", f"refs/tags/{tag}^{{}}").splitlines():
        sha, ref = line.split()
        advertised[ref] = sha
    commit = advertised.get(f"refs/tags/{tag}^{{}}", advertised.get(f"refs/tags/{tag}"))
    require(commit is not None, f"{pin.repository} has no tag {tag}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-genes-pin-") as root:
        git("init", "--quiet", root)
        git("-C", root, "fetch", "--quiet", "--no-tags", "--no-auto-maintenance", pin.repository, f"refs/tags/{tag}:refs/tags/pinned")
        fetched = git("-C", root, "rev-parse", "refs/tags/pinned^{commit}")
        require(fetched == commit, f"{tag} resolved to {commit} but fetched {fetched}")
        tree = git("-C", root, "rev-parse", f"{commit}^{{tree}}")
        ancestry = subprocess.run(
            ["git", "-C", root, "merge-base", "--is-ancestor", baseline_commit(), commit],
            capture_output=True,
            check=False,
        )
        require(ancestry.returncode == 0, f"{tag} does not descend from the SDK-030 audit commit {baseline_commit()}")
        source_manifest = json.loads(git("-C", root, "show", f"{commit}:haxelib.json"))
    require(source_manifest.get("name") == NAME, f"{tag} source haxelib.json does not name {NAME}")
    require(source_manifest.get("dependencies") == dependencies,
            f"{tag} needs the Haxe libraries {source_manifest.get('dependencies')}, the lock lists {dependencies}")
    resolved = Pin(version, pin.repository, commit, tree, 1, "0" * 64, pin.dependencies)
    archive = download(resolved.artifact_url)
    require(archive is not None, f"{tag} has no release archive {resolved.artifact_name}")
    sha256 = hashlib.sha256(archive).hexdigest()
    checksum = download(resolved.artifact_url + ".sha256")
    if checksum is not None:
        require(checksum.decode("utf-8").split()[0] == sha256, f"{resolved.artifact_name} does not match its published .sha256")
    with zipfile.ZipFile(io.BytesIO(archive)) as package:
        package_manifest = json.loads(package.read("haxelib.json"))
    require(package_manifest.get("name") == NAME and package_manifest.get("version") == version,
            f"{resolved.artifact_name} holds {package_manifest.get('name')} {package_manifest.get('version')}")
    require(package_manifest.get("dependencies") == dependencies, f"{resolved.artifact_name} declares other dependencies")
    return Pin(version, pin.repository, commit, tree, len(archive), sha256, pin.dependencies)


def set_release(tag: str) -> Pin:
    lock = read_lock()
    pin = resolve(from_lock(lock), tag)
    lock["compiler"] = pin.entry()
    LOCK_PATH.write_text(json.dumps(lock, indent=2) + "\n", encoding="utf-8", newline="\n")
    write_files(pin)
    return pin


def self_test() -> None:
    """The refusals of from_lock and the stale-file check, on temporary data."""
    lock = read_lock()
    pin = from_lock(lock)
    broken = [
        ("a tag that is not v<version>", ("tag",), "v0.0.1"),
        ("an archive URL of another release", ("releaseArtifact", "url"), pin.artifact_url.replace(pin.tag, "v0.0.1")),
        ("an abbreviated commit", ("commit",), pin.commit[:12]),
        ("a negative archive size", ("releaseArtifact", "sizeBytes"), -1),
        ("an extra key", ("note",), "x"),
    ]
    for label, path, value in broken:
        mutated = json.loads(json.dumps(lock))
        target = mutated["compiler"]
        for key in path[:-1]:
            target = target[key]
        target[path[-1]] = value
        try:
            from_lock(mutated)
        except PinError:
            continue
        raise AssertionError(f"from_lock accepted {label}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-genes-pin-test-") as root:
        current = Path(root) / "current.hxml"
        stale = Path(root) / "stale.hxml"
        crlf = Path(root) / "crlf.hxml"
        current.write_text(library_file(pin), encoding="utf-8", newline="\n")
        stale.write_text(library_file(pin).replace(pin.commit, "0" * 40), encoding="utf-8", newline="\n")
        crlf.write_bytes(library_file(pin).replace("\n", "\r\n").encode("utf-8"))
        missing = Path(root) / "missing.hxml"
        found = stale_library_files(pin, (current, stale, crlf, missing))
        assert found == [stale, missing], f"stale_library_files found {found}"
    # A project lock naming another Genes is rewritten with fresh digests; a
    # current one is left byte for byte.
    committed = FIXTURE_PROJECT_LOCK.read_bytes()
    current_lock = project_lock(pin, committed)
    assert project_lock(pin, current_lock) == current_lock, "project_lock changed a current lock"
    other = Pin("0.0.1", pin.repository, "1" * 40, "2" * 40, 1, "3" * 64, pin.dependencies)
    rewritten = json.loads(project_lock(other, committed))
    genes = next(component for component in rewritten["components"] if component["id"] == "compiler.genes")
    assert genes["version"] == "0.0.1" and genes["identity"] == other.identity
    original = json.loads(committed)
    assert rewritten["lockDigest"] != original["lockDigest"]
    assert [c for c in rewritten["components"] if c["id"] != "compiler.genes"] == [
        c for c in original["components"] if c["id"] != "compiler.genes"
    ]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("write", help="write every file derived from the pin")
    commands.add_parser("check", help="fail when a file derived from the pin is stale")
    commands.add_parser("self-test", help="test the lock refusals and the stale-file check")
    source = commands.add_parser("source-root", help="print the Genes source folder in a Lix library cache")
    source.add_argument("cache", type=Path)
    release = commands.add_parser("set", help="point the lock at another Genes release tag")
    release.add_argument("tag")
    arguments = parser.parse_args()
    try:
        if arguments.command == "set":
            pin = set_release(arguments.tag)
            print(f"Genes pin set to {pin.tag} ({pin.commit}).")
            print("Next: add license evidence for this source (a snapshot of LICENSE at the commit) to")
            print("LICENSES/evidence/component-license-evidence.json in place of the old Genes entry,")
            print("then run python3 scripts/licenses/generate-build-input-inventory.py --write.")
            return 0
        if arguments.command == "self-test":
            self_test()
            print("genes_pin self-test passed")
            return 0
        pin = load()
        if arguments.command == "write":
            write_files(pin)
        elif arguments.command == "check":
            stale = stale_files(pin)
            if stale:
                for path in stale:
                    print(f"{path.relative_to(ROOT).as_posix()} does not match the Genes pin in "
                          f"{LOCK_PATH.relative_to(ROOT).as_posix()}", file=sys.stderr)
                print("Run: python3 scripts/lib/genes_pin.py write", file=sys.stderr)
                return 1
        else:
            print(source_root(pin, arguments.cache))
    except PinError as error:
        print(f"genes_pin: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
