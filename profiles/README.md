# Compatibility profiles

Reserved for exact, checksummed WordPress/Gutenberg profile manifests and generated catalogs.

[ADR-002](../docs/adr/002-exact-compatibility-profiles.md) accepts `wp70-release` and `gutenberg-forward-23.4` as separate peer identities. [`decision-lock.json`](decision-lock.json) freezes their architecture inputs, catalog revision names, single-profile artifact rule, and future range criteria. The lock is an architecture input, not the profile schema or a support receipt.

[ADR-008](../docs/adr/008-profile-generation-and-api-classification.md) separately defines how generated entries are classified and how evidence advances. [`classification-decision-lock.json`](classification-decision-lock.json) freezes the closed public/experimental/private/unsafe/deprecated vocabulary, contiguous evidence states, question-scoped source precedence, compile-time versus runtime capability authority, and additive correction rules. SDK-012 implements that contract in [`profile.schema.json`](../schemas/profile.schema.json) and the internal Haxe core source tree. SDK-013 implements the deterministic inventory generator and commits its separately rooted outputs under [`generated/`](../generated/).

No profile is supported yet. SDK-010 and SDK-011 independently materialize and verify the exact upstream commits and artifact hashes; SDK-012/013 own the versioned schema and generated inventories. The generator reads only selected blobs from exact Git objects, executes no upstream application code, records every effective source digest in its fingerprint, and reports ambiguous/private candidates as omissions. Every generated capability remains `inventoried`; typed, runtime, browser, package, and production evidence are still `not-tested`.

SDK-010 has now locked and independently materialized the [`wp70-release` source authority](wp70-release/README.md). SDK-011 has separately locked the [`gutenberg-forward-23.4` source authority](gutenberg-forward-23.4/README.md), including compile-admission and final-artifact leak fixtures. Those gates advance only the exact source/release identities and capability inventories to `inventoried`; they do not advance any API or runtime-support claim. WordPress 7.0 compatibility for the forward profile remains forbidden.

[`catalog-selection.json`](catalog-selection.json) is the reviewed input contract for the minimal vertical-slice inventory. Regenerate into a fresh tree with `scripts/profiles/generate-catalogs.py`; validate committed bytes, double-run equality, exact source objects, known entries, omissions, and failed-publication rollback with `scripts/profiles/test-catalog-generator.sh`. Broad catalog scraping is intentionally outside SDK-013.

Each generated profile also carries `field-origins.json`. It covers every leaf
field and empty container in `catalog.json` and `omissions.json`, distinguishing
SDK-authored structure, generator-derived values, exact source-lock identities,
source-file digests, and normalized upstream identifiers. Upstream-derived
identifiers include exact byte/line spans in the pinned source blobs. The map
also binds byte-identical WordPress/Gutenberg license snapshots. This is
auditable provenance, not a distribution or ownership conclusion. The catalogs
are GPL-2.0-or-later (ADR-020), and publication needs the owner's approval.

`scripts/profiles/catalog-core-v1.py` preserves the exact SDK-013 generator
bytes that own `catalog.json` and `omissions.json`. The extended generator owns
the companion origin maps and reports, and the regeneration gate independently
runs the immutable core and requires byte-identical catalog and omission
outputs. Evidence-only generator changes therefore cannot silently invalidate
otherwise unchanged capability catalogs.

SDK-014 compares any two closed, digest-valid catalogs without writing them:

```bash
python3 scripts/profiles/diff-catalogs.py \
  --from generated/wp70-release/catalog-v1/catalog.json \
  --to path/to/another/exact/catalog.json

python3 scripts/profiles/diff-catalogs.py \
  --from generated/wp70-release/catalog-v1/catalog.json \
  --to path/to/another/exact/catalog.json \
  --json
```

The default output is an actionable human review; `--json` emits the closed,
content-digested `profile-diff.schema.json` contract. Different exact upstream
inputs are labeled `upstream-profile-change`. Same-profile, same-upstream bytes
must either be identical or link directly to the prior digest as an
`sdk-catalog-correction`; silent drift fails. Neither output establishes a
version range, accepts a breaking change, or rewrites consumer source.
