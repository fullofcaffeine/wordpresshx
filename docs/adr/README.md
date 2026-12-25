# Architecture decision records

Required decisions are tracked as `wordpresshx-adr-001` through `wordpresshx-adr-022`. An open bead describes a decision to make; it is not an accepted ADR.

When a decision is accepted, create a numbered immutable record in this directory using this structure:

```markdown
# ADR-NNN: Title

- Status: proposed | accepted | superseded
- Date: YYYY-MM-DD
- Owners/reviewers: ...
- Bead: wordpresshx-adr-NNN
- Profiles/layers: ...

## Context

## Decision

## Rationale

## Alternatives considered

## Consequences

## Evidence and commands

## Migration, rollback, and supersession

## Follow-up beads
```

Decisions involving licensing, security, public support, or compatibility
claims require an independent, content-addressed Oracle review from the
relevant expert perspective. Prototypes and comments are supporting evidence,
not acceptance by themselves. Oracle licensing review is technical risk
evidence rather than legal advice; publication remains a product-owner
decision.

## Accepted records

- [ADR-001: Product and repository boundary](001-product-and-repository-boundary.md)
- [ADR-002: Exact compatibility profiles](002-exact-compatibility-profiles.md)
- [ADR-003: Package topology and lockstep versioning](003-package-topology-and-lockstep-versioning.md)
- [ADR-004: Generic PHP compiler home and extraction boundary](004-generic-php-compiler-home.md)
- [ADR-005: Public versus private PHP emission](005-public-versus-private-php-emission.md)
- [ADR-006: Semantic plan and emitter contract](006-semantic-plan-and-emitter-contract.md)
- [ADR-007: Generated artifact ownership](007-generated-artifact-ownership.md)
- [ADR-008: Profile generation and API classification](008-profile-generation-and-api-classification.md)
- [ADR-009: Schema and codec authority](009-schema-and-codec-authority.md) — accepted; no independent review has accepted the checked JSON encoder's last repair. Since 2026-12-01 such a review gates only a public claim that depends on that encoder.
- [ADR-010: Hook contract model](010-hook-contract-model.md) — accepted (bounded, 2026-12-17); typed removal, object arguments, dynamic names, sentinel values and same-priority order are open tasks listed in its amendment.
- [ADR-011: HXX parser and lowering architecture](011-hxx-parser-and-lowering-architecture.md)
- [ADR-012: Output-context safety](012-output-context-safety.md) — accepted (bounded, 2026-12-01); the JSON codec/native-decoder finding, `wordpresshx-g4.1.1`, closed on 2026-12-17, and the `OutputSinks` raw-string factory rule is now kept by review, not by a test.
- [ADR-013: Genes TypeScript output and WordPress build integration](013-genes-ts-output-and-wordpress-build-integration.md)
- [ADR-014: Source maps and PHP trace correlation](014-source-maps-and-php-trace-correlation.md)
- [ADR-016: Project and CLI configuration](016-project-and-cli-configuration.md)
- [ADR-017: Generated output version-control policy](017-generated-output-version-control-policy.md)
- [ADR-018: Runtime support packaging](018-runtime-support-packaging.md)
- [ADR-019: Security and unsafe-boundary governance](019-security-and-unsafe-boundary-governance.md) — accepted; amended on 2026-12-25: no waiver inventory, and a rule for when a known advisory blocks a release.
- [ADR-020: Licensing and generated output](020-licensing-and-generated-output.md) — accepted by the owner on 2026-12-25; publication stays blocked, and ADR020-F002, F004, F005 and the package notices of F006 are open (`wordpresshx-sdk-002`).
- [ADR-021: Release and support policy](021-release-and-support-policy.md)

## Proposed records

- [ADR-015: Interop and adoption contract format](015-interop-and-adoption-contract-format.md) — proposed, frozen until M1; Oracle findings ADR015-F001–F010 are tracked by `wordpresshx-g6.1`.
