# ADR-020: Licensing and generated output

- Status: accepted by the owner on 2026-12-25; publication stays blocked
- Date: 2026-07-18
- Owners/reviewers: Marcelo Serpa (product owner; accepted), Codex (provenance and policy preparation only; not the independent reviewer). An independent AI review on 2026-07-26 and 2026-07-27 left points open (below); no lawyer has reviewed this decision
- Bead: `wordpresshx-adr-020`
- Profiles/layers: repository source, SDK/CLI/compiler, HXX and Genes toolchains, derived profile catalogs, generated application output, examples/scaffolds/templates, WordPress packages, notices, and publication
- Supersedes: the provisional no-license placeholder
- Superseded by: none

## Acceptance, 2026-12-25

The owner accepted the recommendation: WordPressHx is released under
GPL-2.0-or-later. The root [`LICENSE`](../../LICENSE) holds the complete text of
version 2. Publishing a package or a release stays a separate decision.

The owner accepted this without waiting for another review. Since 2026-12-01
reviews are advisory (`AGENTS.md`, "Independent Review"), so the review that the
proposal asked for before acceptance did not take place. The points that the
last review left open are not resolved by the acceptance. They must be settled
before a first public package, and
[`LICENSES/README.md`](../../LICENSES/README.md#what-still-stands-before-a-first-public-package)
lists them.

With the acceptance, `LICENSES/policy.json` and `LICENSES/QUALIFIED_REVIEW.md`
were removed. They recorded that no licence and no approval existed, and no
program read them. The text below is the proposal of July 2026, with the
decision section and the consequences updated.

## Context

This section describes July 2026.

WordPressHx intends to publish Haxe source packages, compilers and build tooling,
generated PHP/TS/JS/CSS/JSON/markup, examples and scaffolds, derived exact-profile
contracts, and ordinary WordPress plugin/theme/site artifacts. Those classes do
not necessarily have the same origin or distribution obligations.

The repository currently has no root license grant. Its generic PHP compiler has
documented GPL-2.0-or-later provenance from `wordpresshx-port`. WordPress 7.0 and
the two exact Gutenberg authorities are GPL-governed upstream sources from which
the profile generator selects facts and identifiers. Genes, Haxe, HXX parser
dependencies, build tools, CI actions, and Beads add separate evidence and
possible notice boundaries.

The component audit found unresolved evidence: exact `tink_hxx` and `tink_anon`
manifests declare MIT while their exact source LICENSE files contain the
Unlicense; the Lix 15.12.4 npm metadata declares MIT while its shipped LICENSE is
the Unlicense; several Haxelib archives declare MIT but omit a license text; and
`tink_parse` has MIT metadata but no standalone source license file at the exact
commit inspected. Generated runtime/standard-library/boilerplate bytes and the
legal treatment of derived catalogs have not yet been closed.

The Haxe 4.3.7 compiler and standard-library evidence is now bound to one exact
commit, tree, license blob, and SHA-256, with the byte-identical combined
license text preserved in `LICENSES/evidence/licenses/haxe-4.3.7-LICENSE.txt`.
This resolves the evidence-identity defect; it does not decide which Haxe
runtime or standard-library bytes reach any future packed output.

Automated checks can prove this inventory remains internally consistent. A
separate Oracle can challenge the inventory, reasoning, and proposed policy
from a software-licensing review perspective, but it cannot supply contributor
rights, provide legal advice, or authorize publication. The product owner
retains those decisions.

After the first Oracle review, the implementation added a separate
lock-derived evidence layer. `LICENSES/inventory/build-inputs.json` discovers
every recognized tracked dependency/source/toolchain lock and preserves each
component observation; `LICENSES/sbom/build-inputs.spdx.json` provides a
deterministic SPDX 2.3 projection. The portable replay validates the committed
source hashes without requiring `.git`, while an exact Git archive/path manifest
must prove whole-tree completeness for the review packet. This closes neither
artifact-specific byte origins nor the owner licensing decision.

The exact WordPress/Gutenberg catalog generator now emits a companion
`field-origins.json` for each profile. Across the two current profiles it maps
all 724 catalog and omission fields to SDK-authored structure,
generator-derived values, exact source-lock identities, complete-source
digests, or normalized upstream identifiers. The upstream-derived identifiers
carry 44 distinct exact byte/line spans, and the maps bind byte-identical
WordPress and Gutenberg license/notice snapshots. This supplies the technical
field-level evidence requested by ADR020-F006 while deliberately retaining a
pending distribution conclusion for Oracle and product-owner review.

## Decision

1. License repository-original public SDK, CLI, generic compiler changes,
   documentation, examples, scaffolds, templates, and default WordPress packages
   under GPL-2.0-or-later, preserving all compatible third-party grants and
   notices. The same license applies to derived WordPress/Gutenberg catalogs,
   with exact provenance.
2. Do not claim ownership of user-authored input or automatically relicense all
   compiler output. Classify final bytes by origin: user input, original emitter
   boilerplate, toolchain runtime/standard-library, and third-party/upstream
   derived material.
3. Treat substantial copied runtime, standard-library, template, scaffold,
   helper, or boilerplate portions according to their exact source licenses and
   notices. HXX syntax is intended to disappear at compile time; compile-time
   status does not excuse copied implementation bytes if any reach output.
4. Generate an artifact-specific origin manifest, SBOM, provenance record, full
   applicable license texts, and third-party notices from the exact packed bytes.
   A repository-wide dependency list is insufficient.
5. Do not publish a package with unknown origins, missing license evidence, or
   a conflict between metadata and license text for something it contains.
6. Keep all registry publication, promoted downloads, WordPress.org submissions,
   and release archives blocked until SDK-002 proves this decision's application
   to the packed artifacts and the owner approves the publication.

The author of a plugin or theme names its license. Without one, `wphx` writes
`GPL-2.0-or-later` into the header.

## Rationale

GPL-2.0-or-later is the conservative candidate because it aligns with WordPress,
the imported compiler source, and the intended default plugin/theme/site
distribution while avoiding a misleading permissive umbrella over mixed-origin
artifacts. Origin-sensitive output guidance preserves user authorship and keeps
copied compiler/runtime material visible. Exact artifact-derived notices make the
policy testable rather than relying on prose or dependency-manager metadata.

The official WordPress license statement identifies WordPress as GPL version 2
or later and states the project's position that plugins and themes are
derivative. WordPress.org's plugin guidelines require submitted code, data, and
images to be GPL-compatible. The Haxe Foundation separately identifies compiler
and standard-library licenses. GNU GPL guidance says output is generally governed
by its input, except that substantial copied program text may bring the program's
license into the output. Qualified review must apply those inputs to the actual
WordPressHx distribution.

## Alternatives considered

### MIT for all repository-original work

This would be familiar for SDK consumption and align with many Haxe/build tools,
but it would not resolve GPL compatibility, the imported compiler provenance,
derived WordPress/Gutenberg material, or copied-output obligations. A single MIT
label could falsely imply that all distributed bytes are permissively licensed.

### GPL-3.0-or-later for the whole repository

Several sibling Haxe compiler projects use GPLv3, and it offers a strong copyleft
baseline. It is not the conservative default here because WordPress and the
imported compiler identify GPL-2.0-or-later, and WordPress package compatibility
must be evaluated explicitly. A qualified reviewer may still recommend a
different compatible expression by artifact class.

### Permissive SDK with a separately GPL compiler and WordPress packages

This could reduce obligations for interface-only consumers, but it creates more
boundaries, notice rules, package manifests, and contributor intent questions.
It remains a credible option if qualified review demonstrates clear separability
and maintenance value. It must not be inferred merely from directory layout.

### Defer all licensing work until the first release candidate

This avoids premature conclusions but lets incompatible dependencies, copied
runtime code, and derived-data assumptions accumulate. The chosen process instead
builds a provisional fail-closed inventory now while deferring the legal grant
and publication decision to qualified review of real artifacts.

## Consequences

- The repository has a public license. No publication is authorized.
- Text that WordPressHx copies into a built plugin, theme or REST client is
  GPL-2.0-or-later. There is no exception for it; adding one is a decision of
  the owner.
- New dependencies and copied/generated support code require inventory entries
  and origin evidence before merge.
- Emitters and packagers must expose byte origins instead of hiding them behind
  one generated-file label.
- The repository carries more evidence and notice-generation work, but release
  claims become reproducible and auditable.
- Upstream licensing discrepancies can block publication even when affected
  tools are currently build-only; qualified review may narrow that blocker once
  distribution boundaries are proven.
- SDK-002 must implement artifact-specific license/notice/SBOM generation and
  consumer-package verification after the decision is accepted.

## Evidence and commands

Primary audit inputs and exact observations are recorded in:

- `LICENSES/components.json`
- `LICENSES/GENERATED_OUTPUT.md`
- `LICENSES/THIRD_PARTY_NOTICES.md`
- `compiler/reflaxe.php/provenance.json`
- `manifests/upstream.lock.json`
- `packages/hxx/dependency-lock.json`

Validation commands:

```bash
python3 scripts/licenses/test-license-policy.py
```

The command checks that the lock-derived inventory is current and that
`components.json` names the versions, commits, and digests in the lock files. A
green audit does not authorize publication.

## Migration, rollback, and supersession

A copy of the repository that somebody received under GPL-2.0-or-later keeps
that license; a later change of license applies only to later versions. A change
of the license or of the output rules requires a superseding ADR and the owner's
approval. Published artifact licenses are immutable for those bytes.

## Follow-up beads

- `wordpresshx-g8.20`: added the license and accepted this ADR.
- `wordpresshx-sdk-002`: applies the accepted decision to exact packages,
  notices, SBOMs, provenance, generated-output manifests, and publication gates.

## Independent Oracle review

The content-addressed GPT-5.6 Oracle licensing-risk review dated 2026-07-26
returned **changes required; publication blocked**. The authoritative details
are in [`ORACLE-REVIEW.md`](../../review/oracle/results/ORACLE-REVIEW.md) and
[`adr-decisions.json`](../../review/oracle/results/adr-decisions.json).

Remediation bead `wordpresshx-sdk-plan.2` owns ADR020-F001 through ADR020-F008:
make the review snapshot reproduce repository gates; establish repository and
import rights plus the owner decision; derive inventory from every lock and
packed artifact; close generated runtime/polyfill origins, licenses, and
notices; resolve metadata/text discrepancies; produce field-level catalog
provenance; reconcile exact Haxe licensing evidence; and ship the imported
compiler's complete distributable license/notice set.

The review is technical risk evidence, not legal advice. Development may
continue, but publication remains mechanically blocked until the findings are
resolved and the product owner authorizes it.

The combined rereview of commit `76a90da1639aa28e163c1713067274323e5b4db2`
reproduced the complete tracked snapshot and accepted the technical closure of
F001, F003, F007, and F008. F002, F004, F005, and the authority portion of F006
remain open. Engineering can produce final-artifact inventories and resolve or
exclude conflicting components; it cannot invent contributor rights, a root
grant, qualified review, or owner approval. The exact routing is recorded in
the [combined review integration](../../review/oracle/results/combined-rereview-76a90da/INTEGRATION.md).
