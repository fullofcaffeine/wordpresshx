# ADR-019: Security and unsafe-boundary governance

- Status: accepted after independent Oracle review
- Date: 2026-07-26
- Owners/reviewers: Marcelo Serpa (product owner and accountable security/release owner), Codex (policy and executable-fixture implementation), independent security Oracle (accepted)
- Bead: `wordpresshx-adr-019`
- Profiles/layers: maintained Haxe, generated PHP/JavaScript/TypeScript, profile/adoption contracts, compiler target segments, artifact manifests, security evidence, and release gates
- Supersedes: informal waiver descriptions in the PRD and earlier ADRs
- Superseded by: none
- Amended by: owner decisions of 2026-12-25, which replace the waiver inventory with the checks below

## Context

WordPressHx deliberately removes routine weak and raw boundaries. Maintained
Haxe must use concrete types; generated public PHP and TypeScript must preserve
precise contracts; HXX must lower through context-specific terminals; provider
adoption must be precise or omitted. That default is stronger than recording
unsafe code after the fact.

Some native or compiler APIs can nevertheless be genuinely open. A provider may
publish an opaque callback payload, a compiler may need one narrowly isolated
target segment, or an experimental upstream API may have no stable public
contract. Hiding such cases behind a broad type or an untracked generated
fragment would make the SDK appear safer than it is. Merely attaching the word
“waiver” is also insufficient: a stale waiver can outlive its source, move into
a public API, disappear from a final artifact, or be renewed indefinitely.

The PRD therefore required every durable unsafe use to carry an ID, reason,
boundary, owner, expiry, evidence, and removal gate, in a machine-readable
inventory. ADR-008 already says an `unsafe` classification never becomes
supported while it remains unsafe, and ADR-012 withholds a raw-output
constructor.

## Amendment, 2026-12-25

The owner accepted a narrower release gate for security (`wordpresshx-g8.15`).
The July decision asked for a waiver record with an owner, an expiry date and a
review receipt for each unsafe use, three reconciled inventories of them, and
the diagnostics `WPX1901` to `WPX1912`. No product code ever used a waiver, and
nothing read the records. `AGENTS.md` has ruled out such parallel databases
since 2026-12-01. The amendment removes them, together with
`manifests/unsafe-boundary-policy.json` and the four
`schemas/unsafe-boundary-*.schema.json` files. The text of July is in the Git
history of this file.

What stays is the rule that unsafe code is blocked, and the checks that enforce
it. The owner also decided when a known advisory blocks a release
(`wordpresshx-g8.14`) and that container images are not scanned
(`wordpresshx-g8.13`).

## Decision

### Unsafe code is blocked

`Dynamic`, `Any`, `cast`, `Reflect`, and `untyped` are prohibited in maintained
Haxe. When an external or compiler API makes a typed implementation genuinely
impossible, the smallest possible adapter may use one. It converts the value to
a concrete type at once, and an inline comment says why it is unavoidable and
what makes it safe (`AGENTS.md`, "Strictly Typed Haxe"). Such an adapter is
never public API, application code, an example, or ordinary HXX.

The other boundaries:

| Boundary | Treatment |
|---|---|
| Raw PHP or JavaScript, and generated raw target code | Blocked. There is no raw-output constructor (ADR-012) |
| TypeScript `any` | Blocked. When the compiler loses a type, that is a defect of Genes |
| TypeScript `unknown` | Only at a real foreign boundary, and decoded before use |
| Private upstream API, `unsafe` profile entry, unchecked external contract | Never stable |

There is no waiver. A product need that these rules do not allow needs a change
of this ADR.

### What a release needs

1. [`SECURITY.md`](../../SECURITY.md) names each trust boundary, the hostile
   cases that a test sends to it, and what triggers a security review.
2. Hostile requests run against the generated code in real WordPress for each
   boundary, with results written by hand.
3. CI fails on a high or critical npm advisory that nobody has reviewed, and on
   a secret in the ZIP of an example.
4. The scan for weak types in Haxe source and the quality gate for generated
   PHP stay required.
5. No advisory blocks the release under the rule below.

### When a known advisory blocks a release

A high or critical advisory blocks a release when the affected code ships, or
when `wphx build` or `wphx dev` loads it. Any other advisory may stay with a
written reason and a review date. The
[list of accepted advisories](../security/wp70-build-tool-advisories.md) holds
the reasons, the date, and the result for each advisory.

Container images are pinned by digest and are not scanned. They serve
development and tests, and no package, plugin or theme contains one.

### Review triggers

A change to a trust boundary in `SECURITY.md`, to a compiler, to the private PHP
runtime, or to a pinned dependency, action or image gets a security review
separate from its implementation. So does a new kind of generated code, and an
adapter that uses a prohibited Haxe construct. A 1.0 security review is separate
from the implementation and inspects the exact release candidate. No step needs
a human reviewer. The owner stays accountable for the release.

This decision does not replace the licensing (ADR-020), operational (ADR-021) or
G8 conditions of a release.

## Rationale

Blocking unsafe code by default is stronger than recording it afterwards. The
weak-type scan runs over every tracked Haxe file, and the PHP gate runs in each
`wphx build`, so a violation stops the work where it happens. Hostile requests
in real WordPress show whether a boundary holds; an inventory would only show
that somebody wrote it down.

An inventory with owners and expiry dates would pay for itself with many
long-lived exceptions. There are none.

## Alternatives considered

### Keep the waiver inventory as a release requirement

This was the decision of July 2026. It is rejected now: it would need scanners,
schemas and receipts for records that do not exist.

### Allow any unsafe construct when it has an annotation

This is rejected. An annotation is easy to copy and makes unsafe code look
approved. The inline comment that `AGENTS.md` asks for explains an adapter that
passed review; it does not authorize one.

### Let an exception authorize public weak types or raw HXX

This would undermine the SDK's main safety proposition and turn an exception
into an alternate API.

### Block a release on every high or critical advisory

This is rejected. Most advisories in the lock files concern commands of
`@wordpress/scripts` that `wphx` never runs, and the `wp70-release` profile pins
that package.

### Scan the container images

This is rejected for the release candidate. It adds a tool and a vulnerability
database to trust and to keep pinned, for images that do not ship.

### Require a manual human security reviewer

Manual expert review can be useful but cannot be a mandatory gate for this
project. A separate agent can review independently. A named human remains
accountable for release decisions and remediation.

## Consequences

- Strict Haxe and output-context rules have no exception mechanism.
- An integration that needs raw target code stays unavailable until a change of
  this ADR.
- Nobody gets a list of the adapters that use a prohibited construct. A review
  finds them by their inline comments.
- A vulnerability in a container image can go unnoticed.
- The weak-type scan covers Haxe source. It does not scan the TypeScript that
  Genes writes for a user's project.

## Evidence and commands

[`SECURITY.md`](../../SECURITY.md) names the test for each boundary. Focused
checks:

```bash
bash scripts/check-repository.sh          # weak types in every tracked Haxe file
python3 scripts/ci/check-advisories.py    # npm advisories against the accepted list
```

`scripts/security/scan-built-zips.py` scans the built example ZIPs in CI.

An independent AI security review accepted the July version on its third round.
Its reports are in `review/oracle/results/adr019-review-9b855b9/`,
`adr019-rereview-0542155/` and `adr019-rereview-2-2ca5fca/`. It did not review
this amendment.

## Migration, rollback, and supersession

No waiver existed, so there is nothing to migrate. A superseding ADR is required
to allow raw target code, to permit a prohibited construct in public code, or to
let a release ship with an advisory that this ADR blocks.

## Follow-up beads

- `wordpresshx-sdk-093`: the security corpus and scans that this gate names.
- `wordpresshx-g8.19`: this amendment.
