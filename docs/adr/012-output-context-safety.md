# ADR-012: Output-context safety

- Status: accepted (bounded, 2026-12-01); the JSON codec finding, `wordpresshx-g4.1.1`, closed on 2026-12-17 (see the amendment of that date)
- Date: 2026-07-19
- Owners/reviewers: repository owner (product and security direction), Codex (architecture and executable-fixture implementation), GPT-5.6 Oracle (independent review; accepted the earlier bounded design, then found a regression)
- Bead: `wordpresshx-adr-012`
- Profiles/layers: shared output contracts, PHP compiler, WordPress profile, HXX lowering, Genes browser output, REST, blocks, admin UI
- Supersedes: none; makes PRD §29.1 and ADR-011's contextual-lowering requirement concrete
- Superseded by: none

## Context

WordPressHx lets an application use one Haxe domain model across native PHP,
server HXX, WordPress REST, Gutenberg/React, a Genes SPA, and a possible
NextJsHx BFF or SSR application. Those targets do not have one interchangeable
notion of a safe string. Text, an attribute, a URL, rich HTML, JSON, script
data, CSS, and compiler-produced markup have different grammars and different
native security operations.

A universal `SafeHtml`, a marker abstract with an implicit `String`
conversion, or early escaping would create false authority. A value escaped
for element text can still break an attribute; a JSON document can close an
HTML script element; KSES-filtered server markup is not automatically approved
for a browser raw-HTML API; React escapes text but does not establish an
application URL policy. Escaping is not assumed to be idempotent, so an escaped
value must not be persisted and later escaped again.

WordPress's own guidance requires escaping as late as possible for the exact
output context. Its native functions remain the PHP authority. The Haxe layer
must make the correct path concise and statically visible without replacing
those functions with a proprietary runtime or forcing ordinary users to write
escape helpers around every HXX expression.

## Decision

### No universal safe type

The output model has distinct, terminal contracts:

| Context | Terminal contract | Native WordPress/PHP lowering | Browser lowering |
|---|---|---|---|
| Element text | `HtmlText` | `esc_html` at the final sink | React child escaping |
| Ordinary attribute | `HtmlAttribute` | `esc_attr` at the final sink | React attribute escaping |
| URL attribute | `HtmlUrl` from `ValidatedUrl` | URL validation, then `esc_url` at the final sink | the same validation policy, then an ordinary React attribute |
| Textarea content | `TextareaText` | `esc_textarea` at the final sink | typed React textarea value |
| Rich HTML | policy-branded `KsesHtml` | `wp_kses_post`, `wp_kses_data`, or a content-addressed custom `wp_kses` policy at the final sink | a separate browser-policy result before an internal rich-HTML lowerer |
| JSON document | `JsonDocument<T>` | the contract codec and `wp_json_encode`, with explicit failure handling | the contract codec and `JSON.stringify` for a JSON response/document |
| HTML script data | `HtmlScriptData<T>` | `wp_json_encode` with `JSON_HEX_TAG`, `JSON_HEX_AMP`, `JSON_HEX_APOS`, and `JSON_HEX_QUOT`, with explicit failure handling | `JSON.stringify` plus script-data character escaping |
| Inline CSS declarations | `InlineStyle` | a closed property/value printer, then `esc_attr` at the style-attribute sink | a typed React style object |
| Stylesheet asset | `Stylesheet` | a separate closed selector/property/value printer, without HTML attribute escaping | a generated stylesheet asset |
| Compiler markup | `CompilerMarkup` | static native markup plus separately lowered contextual segments | typed HXX-to-React/Gutenberg output |
| Unsafe raw target | withheld | not published | not published |

The terminal contracts have no public constructors, raw-value accessors,
implicit string conversions, SDK serialization APIs, or cross-context
conversion. They represent authority for one immediate sink, not reusable
domain data. Repository-owned APIs enforce a retention policy: they do not
accept a terminal value for storage, logging, a REST model, another context,
or a later render pass. Haxe does not provide linear types, so this is an
audited SDK API policy rather than a claim that the language makes arbitrary
user retention impossible.

`esc_url_raw` is not an output operation. Sanitization, validation, escaping,
authorization, and nonce verification remain independent decisions. In
particular, a nonce never turns untrusted input into output-authorized markup.

### Trust and conversion graph

The source states `untrusted`, `validated`, `sanitized`, and `domain-value` do
not themselves grant output authority. A terminal conversion is selected only
at a known sink:

```text
String/domain text ---------------------------> HtmlText
String/typed attribute -----------------------> HtmlAttribute
String -- URL validator --> ValidatedUrl ------> HtmlUrl
String ----------------------------------------> TextareaText
String + named native/exact custom KSES policy > KsesHtml<policy>
T + ContractCodec<T> --------------------------> JsonDocument<T>
T + ContractCodec<T> --------------------------> HtmlScriptData<T>
TypedCssDeclaration[] -------------------------> InlineStyle
TypedCssRule[] --------------------------------> Stylesheet
resolved typed HXX AST + source span ----------> CompilerMarkup
admitted provider + exact typed contract ------> ProviderMarkup
```

Every arrow terminates at its named sink. There are no arrows between the
terminal types. In particular, `HtmlText` cannot become `HtmlAttribute`,
`JsonDocument<T>` cannot become `HtmlScriptData<T>`, and `KsesHtml` cannot
become `CompilerMarkup`. Rich HTML records the policy kind, identity, and
version. A custom policy additionally binds the element/attribute allowlist and
explicit protocol set by digest. A server KSES result cannot cross into the
browser as a raw-HTML proof.

Provider-owned markup is admitted only through an exact compatibility-profile
capability, provider version, typed contract, and evidence receipt. The native
plugin remains the runtime owner. Plugin recognition never creates an ambient
trusted-string constructor.

### HXX inference and developer ergonomics

The normal authoring surface stays direct:

```haxe
public static function render(model:TodoView):ServerMarkup {
  return <article aria-label={model.label}>
    <h2>{model.title}</h2>
    <a href={model.detailsUrl}>Open task</a>
  </article>;
}
```

The HXX resolver knows the syntactic position before lowering. Its closed
position graph inserts the
text operation for an ordinary child, attribute escaping for an ordinary
attribute, textarea handling for textarea content, and the URL path for
`href`, `src`, `action`, and `formaction`. A static URL literal is checked at
compile time; a dynamic URL must already satisfy the typed validator. Style
positions accept only typed CSS declarations. Rich-content and script-data
positions require their explicit terminal contracts. Server inline event
attributes are rejected; browser event positions accept typed callbacks.
Nested-document `srcdoc`, URL-list `srcset`, SVG/MathML namespace attributes,
raw `style`, `script`, `iframe`, and `textarea` children, and non-literal
position names fail closed until a dedicated typed grammar is admitted.

The exact compiler-generated fragment class creates `CompilerMarkup` only
after resolving and typing the HXX AST, retaining fragment identity, source
span, structural digest, and typed contextual segments. Application code
cannot call that private constructor or supply its own provenance. The PHP and
React probes lower the same generated tree and apply text, attribute, and URL
operations according to each typed segment. The constructor never accepts a
string that happens to contain markup. This keeps the common `return <markup>`
path dense while making unusual trust transitions explicit and searchable.

### JSON is data until its final embedding context

A WordPress REST callback returns typed data or a `WP_REST_Response`; it does
not HTML-escape the domain payload. The response encoder owns JSON document
encoding. Embedding the same domain value inside an HTML script element is a
different operation and requires `HtmlScriptData<T>`. Both paths use the same
ADR-009 `ContractCodec<T>`, but their output terminals are intentionally
incompatible. An encoding failure is represented and handled; `false` from
`wp_json_encode` cannot silently become an empty response or markup fragment.

Executable inline JavaScript is not a normal HXX output context. WordPress
script registration/enqueue APIs and module assets are preferred. The script
data context is for non-executable, schema-owned data consumed by an admitted
asset.

### Rich markup and policy identity

KSES is policy sanitization, not universal trust. The SDK exposes named
WordPress policies such as post content and data markup, plus exact custom
allowlists. Native named policies are profile-bound but may remain filterable
by ordinary WordPress runtime code; their brand describes that observed native
semantics and does not pretend the effective allowlist is content-addressed. A
custom policy binds its complete element/attribute allowlist and an explicit
protocol set by digest. Changing either creates a new version and identity.
The policy operation remains at the final native sink.

Browser rich HTML is deliberately not implemented by reusing a server policy
brand. A later browser policy must declare its own implementation, dependency
lock, vectors, and relation to the server policy. Until then, browser HXX uses
normal typed children and React escaping, and no public
`dangerouslySetInnerHTML` equivalent exists.

### Raw and trusted construction

ADR-012 publishes no general raw-markup constructor. ADR-019 may define a
narrow unsafe waiver only if it records a stable waiver ID, exact source hash,
owner, reason, expiry, review, and removal gate. The compiler and repository
gates must make every such use searchable. A waiver will not convert one safe
context to another or imply production support.

The only non-waiver trust constructors are:

- a compiler-resolved typed HXX AST with source provenance;
- a named, versioned native KSES policy or a content-addressed custom KSES
  policy with explicit protocols;
- an exact-profile admitted native provider with a typed contract and receipt.

### Layer ownership

The generic PHP compiler may own neutral output-context IR, context tags, and
native-call emission hooks. It must not contain WordPress policy names or
plugin branches. The WordPress compiler/profile owns mappings to `esc_html`,
`esc_attr`, `esc_textarea`, `esc_url`, KSES, JSON flags, block callbacks, admin
helpers, and asset APIs. Genes owns browser TypeScript output; WordPressHx owns
the typed HXX/context semantics passed to it. This preserves a usable generic
PHP-only compiler while letting the SDK optimize the WordPress happy path.

## Rationale

Nominal terminal types let Haxe reject cross-context reuse before either PHP
or TypeScript exists. Late native lowering retains WordPress compatibility and
lets the generated PHP stay recognizable to WordPress developers and security
tools. Position-driven HXX inference removes routine ceremony without hiding
the security boundary. Keeping JSON document and script data separate closes a
common server-rendering gap, while policy-branded rich markup prevents a KSES
allowlist from silently becoming global trust.

The result also supports the reference architectures consistently: a native
theme, a Gutenberg block, a Genes SPA, a NextJsHx renderer, and a BFF can share
domain contracts while each retains its own final rendering authority.

## Alternatives considered

### One `SafeHtml` or `EscapedString` abstract

Rejected. It is compact but cannot represent the grammar that made the value
safe. Implicit conversion makes accidental reuse easy, and early escaping
conflicts with WordPress's late-escaping guidance.

### Escape every string as HTML text

Rejected. Text escaping is wrong for URLs, script data, CSS, textarea content,
and rich markup. It produces both security gaps and avoidable double encoding.

### Trust React and WordPress to infer everything at runtime

Rejected. React escapes ordinary children and attributes but is not the URL or
rich-markup policy authority. PHP templates are otherwise stringly typed, and
the error appears only after generation. The HXX compiler already knows the
position and can reject incompatible values earlier.

### Sanitize once on input and persist the result

Rejected. Input policy and output grammar answer different questions. A stored
sanitized value can later enter an attribute, JSON, email, feed, or browser
context that needs a different operation. Persisted values remain domain data.

### Publish a raw escape immediately

Rejected for this decision. An easy raw API would undermine the typed default
before waiver ownership exists. ADR-019 must establish governance and negative
gates first.

### Defer output safety until production HXX lowering

Rejected. SDK-052, server HXX, blocks, examples, and provider adapters would
otherwise grow around incompatible assumptions. The type and trust graph must
precede their public APIs.

## Consequences

Positive consequences:

- ordinary inline HXX remains concise while dangerous context changes become
  compile errors;
- server PHP uses native WordPress functions at inspectable final sinks;
- browser code can rely on React only for the contexts React actually owns;
- native, SPA, SSR, BFF, and dual-delivery examples can share contracts without
  sharing unsafe rendered strings;
- provider adapters and future raw waivers have explicit admission seams.

Costs and constraints:

- the compiler must retain exact HXX position and source provenance through
  lowering;
- rich HTML needs separately evidenced server and browser policies;
- terminal values cannot be cached or serialized as a convenience;
- typed CSS initially supports a deliberately closed property/value subset;
- each new output grammar requires a new terminal contract, native mapping,
  negative fixtures, and runtime evidence rather than another string alias;
- a library placed later on the class path that replaces an SDK module (for
  example its own `wordpress.hx.hxx._internal.ServerSinks` declaring
  `@:phpGlobalFunction("strval")`) has the same trust level as an untrusted
  compiler macro and is outside this claim.

## Evidence and commands

The corrected bounded prototype is in
[`fixtures/output-context`](../../fixtures/output-context/README.md). Its
terminal constructors are private, compiler markup is owned by an exact
generated fragment class, and it contains no repository-forbidden weak Haxe
operation. Twenty-seven compile-negative fixtures cover cross-context
substitution, direct construction, and the closed HXX rejection categories.
One canonical native-runtime plan is byte-identical on Haxe 4.3.7
interpretation, Genes 1.41.4 plus TypeScript 5.9.3/Node 22.17.0, and
stock-Haxe PHP 8.4.7.

The React and WordPress probes consume that exact Haxe-generated plan and
return its digest, connecting typed terminals to the tested native sinks. The
runtime corpus checks React DOM Server 18.3.1 and a clean pinned WordPress
7.0/MariaDB installation. The WordPress probe exercises text, attribute,
textarea, accepted and adversarial URLs, two native and two canonical
digest-bound custom KSES policies, successful and failed JSON codecs,
script data, a native dynamic-block callback, a REST response, and
`wp_admin_notice`. The browser probe exercises the same plan through React
text, attribute, textarea, validated URL, typed inline CSS, stylesheet output,
compiler provenance, and script-data behavior without a raw-HTML API.

```bash
bash scripts/output-context/test.sh
bash scripts/check-repository.sh
```

The combined gate is configured as the `output-context`
job in the focused output-context workflow. Hosted evidence and a fresh
independent review are separate gates. Historical public run
[`29713766565`](https://github.com/fullofcaffeine/wordpresshx/actions/runs/29713766565),
job `88262490140`, passed the complete corpus at commit
`11ec7cc273ca65130c1fcd79505347390dba3d9a`; it predates and is superseded by
the Oracle corrections. Corrected commit
`60e0516db0b1542e7eeba9da02254e115b1abaab` passed public run
[`30221651100`](https://github.com/fullofcaffeine/wordpresshx/actions/runs/30221651100),
job `89845003958`. Fresh independent rereview remains required before this ADR
can move to accepted. The second correction pass at commit
`68e5effa9d9a07163eafbd08864ccc872f76e0ad` passed public run
[`30222742845`](https://github.com/fullofcaffeine/wordpresshx/actions/runs/30222742845),
job `89847822705`.

The design follows the official
[WordPress escaping guidance](https://developer.wordpress.org/apis/security/escaping/),
the [`wp_kses_post` contract](https://developer.wordpress.org/reference/functions/wp_kses_post/),
and the [`wp_json_encode` contract](https://developer.wordpress.org/reference/functions/wp_json_encode/).
The manifest records exact commits, blobs, and hashes for the WordPress,
WordPressHx-port, RailsHx, and PhoenixHx patterns reviewed. No source or fixture
bytes were copied and no sibling runtime dependency was created.

## Migration, rollback, and supersession

Because the production types are not implemented yet, rollback means removing
the prototype, validator, workflow job, and proposed record together. Once
SDK-052 publishes types, a change that weakens a terminal boundary, adds a
cross-context conversion, or changes a native lowering requires a superseding
ADR, migration diagnostics, and exact-profile evidence. Strengthening a URL or
rich-markup policy can reject previously accepted input and therefore also
requires a versioned policy and compatibility note.

## Follow-up beads

- `wordpresshx-adr-019`: define unsafe-boundary waivers, audit ownership, and
  enforcement before any raw output API exists.
- `wordpresshx-sdk-052`: implement production output-context types, HXX
  resolution, WordPress lowerings, and diagnostics.
- `wordpresshx-sdk-081`: integrate safe native server HXX lowering.
- `wordpresshx-sdk-083`: prove templates, blocks, REST, and admin behavior in a
  complete Haxe-authored site.
- `wordpresshx-sdk-117`: admit exact provider versions before provider markup
  adapters can be used by examples.
- `wordpresshx-sdk-plan.4`: validate immutable review prompt paths against the
  exact archived packet inventory before dispatch.

## Independent Oracle review

The content-addressed GPT-5.6 Oracle review dated 2026-07-26 returned
**changes required**. The authoritative details are in
[`ORACLE-REVIEW.md`](../../review/oracle/results/ORACLE-REVIEW.md) and
[`adr-decisions.json`](../../review/oracle/results/adr-decisions.json).

Remediation bead `wordpresshx-g4.1` owns ADR012-F001 through ADR012-F009. It
must close every security-sensitive HXX position, connect typed terminals to
real PHP/browser lowerers, make compiler-markup construction compiler-owned,
retain executable JSON codec/failure authority, separate CSS grammars,
implement content-addressed custom KSES policy, strengthen browser negatives,
remove exact-tool drift, and state non-cacheability as an enforceable policy
rather than a linear-type guarantee.

The first correction pass was independently rereviewed from immutable packet
`c39ed85e6b293357cc74c82b835a8fd9650fd21c2b91231a42c2229e93dc5676`.
That rereview closed F002, F004, F007, F008, and F009, but kept F001, F003,
F005, and F006 open: namespace/ancestor state was incomplete, compiler markup
did not retain a typed AST, CSS property/value combinations remained
interchangeable, and the custom KSES document did not drive the native
allowlist.

The second correction pass makes namespace state explicit and rejects unknown
attributes, unknown children, and void-element children; retains a
content-addressed typed markup AST lowered by both runtimes; uses distinct
property-specific inline and stylesheet enums/printers; normalizes policy
duplicates; and derives the exact `wp_kses` allowlist and protocols from the
Haxe plan. This ADR remains unaccepted until those changes pass hosted evidence
and a fresh Oracle rereview.

The second rereview closed F001, F003, and F005, leaving only F006 open. It
demonstrated that public mutable policy arrays could be changed after their
digest was computed. The final correction stores policy semantics only as
private final booleans and immutable strings; neither the custom policy nor its
terminal exposes rules, attributes, or protocol arrays. The sink derives fresh
JSON arrays from that immutable representation, and a compile-negative fixture
proves post-hash mutation is inaccessible. The immutable-policy correction at
commit `4d403cdb33ff2ce6e7da196e1062163e15c9e302` passed public run
[`30223402796`](https://github.com/fullofcaffeine/wordpresshx/actions/runs/30223402796),
job `89849614666`.

The final independent rereview examined immutable evidence commit
`e51dbaadb3ba8dfc4edb145834fb7316b82501a9` from packet
`43d6db1c63a60c8e6d0d96cfe1ac7492df0641f1b163707fdd65ea5ded0cad07`.
It independently reproduced the inaccessible post-hash mutation, varied every
custom-policy identity component against its emitted plan, and accepted the
bounded ADR-012 architecture with F001 through F009 closed. The exact decision
is in
[`ORACLE-FINAL-REREVIEW.md`](../../review/oracle/results/adr012-final-e51dbaa/ORACLE-FINAL-REREVIEW.md).
Its sole new finding, ADR012-R3-N001, is non-blocking: five paths in the review
prompt were stale, while the actual manifest-bound prototype paths existed,
matched their receipt hashes, and were reviewed. Future review prompts must be
validated against their packet path inventory.

The combined independent rereview of commit
`76a90da1639aa28e163c1713067274323e5b4db2`, returned on 2026-07-27,
reopened F004. `TodoCardCodec` rejects only NUL and the fixture-local
`PlanJson.quote` does not escape every JSON-forbidden C0 control. The sink can
therefore brand bytes as successful JSON even though PHP
`JSON_THROW_ON_ERROR` and JavaScript `JSON.parse` reject them. The earlier
acceptance remains useful historical evidence for F001–F003 and F005–F009, but
it no longer establishes the codec/native-boundary invariant. P0 remediation
bead `wordpresshx-g4.1.1` owns a standards-compliant shared codec path,
cross-target control/Unicode/depth/failure vectors, and a fresh
content-addressed rereview. See the
[combined review integration](../../review/oracle/results/combined-rereview-76a90da/INTEGRATION.md).

The next content-addressed GPT-5.6 Pro rereview examined repair commit
`0e01ab5e18fe023e43f2d45e1052bdccef658f05` and again returned
**changes required**. It confirmed the C0 codec path itself was repaired, but
found an equivalent public `JsonPlan.success(schemaId, encoded)` bypass plus
two narrow ADR-009 encoder defects: leaf-dependent container depth and
non-total malformed-value handling. The current correction makes successful
plan construction private and sink-owned, adds all-target compile negatives,
and uses the hardened checked encoder described by ADR-009. F004, ADR-009, and
ADR-012 remain open pending fresh content-addressed acceptance. See the
[exact rereview and integration](../../review/oracle/results/adr012-f004-rereview-0e01ab5/INTEGRATION.md).

The final rereview of correction commit
`552c7affabe16af9a1976cf6393ed34f4ba31a2b` also returned **changes
required**. It accepted the hard 64-container depth correction,
validate-before-sort behavior, immutable snapshot, C0 escaping, and removal of
the ordinary `JsonPlan.success` factory. It found three remaining blocking
paths: an empty codec failure creates the same paired-empty-string shape used
as success; Haxe `@:privateAccess` can override the private plan constructor;
and null boolean/integer payloads silently become successful JSON. The
maintained malformed corpus also omits Genes/strict TypeScript, while the
public `JsonEncoded(String)` documentation overstates a forgeable enum variant.
Independent local reproduction confirmed the three blocking paths across the
available Haxe, Genes, JavaScript, and PHP lanes. F004 remains open; unrelated
retained ADR-012 findings remain closed. See the
[bound response and local disposition](../../review/oracle/results/adr012-f004-final-rereview-552c7af/INTEGRATION.md).

The next local repair replaces the paired empty strings with a closed plan
state. A plan is now encoded or rejected. An empty codec error becomes the
stable rejection `codec-rejected-without-reason`; it cannot become success.
Consumers can inspect a plan only through `fold`. They cannot pass raw JSON to
a public success factory.

A compiler-profile guard runs after Haxe typing. It rejects any direct
`JsonPlan` construction outside `OutputSinks`, including construction exposed
after normal macro expansion and `@:privateAccess`. The next independent review
correctly found that the first guard inspected ordinary fields and statics but
omitted instance constructors and the class initialization expression. It also
found that `Type.createInstance` remained available. The repaired guard visits
fields, statics, constructors, and class initialization. The admitted profile
now rejects reflective `Type.createInstance` access, including aliasing the
function before use. Arbitrary untrusted compiler macros remain outside this
bounded claim. The all-target negative fixtures pin these diagnostics for Haxe
interpretation, Genes with strict TypeScript, and generated PHP.

The focused repair started with three red observations: a null boolean became
the JSON bytes `false`, an empty codec failure produced an ambiguous plan, and
the private constructor bypass compiled. The same tests now pass or fail at the
intended boundary. The architecture state is
`final-rereview-findings-repaired-pending-rereview`. F004 stays open until a
fresh independent review accepts the current bytes.

The GPT-5.6 Pro review of commit
`99b5f21f2e36bef907650cd7c2b1d30d61dadfbd` returned **changes required**.
In addition to the incomplete construction traversal above, it found that the
checked JSON encoder trusted a valid foreign enum index without verifying its
constructor identity, and that the current receipt overstated a WordPress lane
that Docker had not run. All three findings were reproduced locally and
repaired. The receipt now distinguishes historical WordPress runtime proof from
the current unexecuted lane. This remains a local correction, not acceptance;
F004 stays open until a fresh independent review accepts the corrected commit.
See the [review and local disposition](../../review/oracle/results/adr012-f004-final-repair-99b5f21/INTEGRATION.md).

The next GPT-5.6 Pro review examined corrected commit
`5e151ed02767378ab50f4b703fdd373fa9c0874b`. It accepted the known constructor,
reflection, discriminator, and evidence corrections but found that standard
`haxe.Unserializer` could still restore successful plan state without invoking
the private constructor. The bypass was reproduced under Haxe interpretation.
The admitted compiler profile now rejects `haxe.Unserializer` and
`Type.createEmptyInstance` at the same typed boundary, and an all-target
negative fixture pins the behavior. The review also found the ADR-009 malformed
field case described there. Both are locally repaired, but F004 remains open
until a fresh review accepts the post-correction commit. See the
[exact review and disposition](../../review/oracle/results/adr012-f004-final-acceptance-5e151ed/INTEGRATION.md).

The next GPT-5.6 Pro review examined commit
`1bb877ee69e4d2815ee5254056363a691fe0d703`. It found no current raw-string
plan bypass. It found two ADR-009 foreign-input gaps and one ADR-012 evidence
gap. The evidence validator inspected only the source after `JsonPlan`. A new
public raw-string factory in `OutputSinks` could therefore avoid that check.

The validator now allows only `restJson(JsonDocument)` and
`scriptData(HtmlScriptData)` as public plan factories. An independent mutation
adds a raw-string factory and must fail. The mutation inventory grows from 36
to 37. The ADR-012 architecture and React lanes pass. The WordPress container
lane remains not run because Docker is unavailable. F004 remains open until a
fresh review accepts the corrected commit. See the
[latest review and disposition](../../review/oracle/results/adr012-f004-final-acceptance-1bb877e/INTEGRATION.md).

## Amendment 2026-12-17: the JSON codec finding is closed

Bead `wordpresshx-g4.1.1`, which tracked F004 (the JSON codec and the native
decoders), closed on 2026-12-17. The fresh content-addressed review that it
asked for was not run: under the owner's 2026-12-01 rule, Oracle reviews are
advisory. Its other criteria hold on `main` at `e90abff0`.
`scripts/contracts/test-schema-authority.sh` (the `contract-schema` job) and
`scripts/output-context/test.sh` (the `output-context` workflow) pass, and CI
runs both on every pull request that changes more than documentation.

The last review above had three findings. The two ADR-009 foreign-input gaps,
a `NaN` depth and a native array that throws, are fixed and tested on `main`
(see ADR-009). The third finding was about the check that refused a new public
raw-string factory in `OutputSinks`. That check scanned the Haxe source, in
`scripts/output-context/validate-architecture.py`. PR #24 removed that script,
because most of it compared committed files with copies of themselves, and the
mutation that added such a factory went with it. So no test guards this seam
now: review of each change to `OutputSinks`, and this record, guard it. The
rule is that the only public factories of a `JsonPlan` are
`restJson(JsonDocument)` and `scriptData(HtmlScriptData)`; a public factory
that makes a successful plan from a `String` is forbidden. This is a
deliberate narrowing of the evidence. The compile-time guard against direct
`JsonPlan` construction and its compile-negative fixtures still run in
`scripts/output-context/test.sh`.

## Amendment 2026-12-18: a run-time producer of `ValidatedUrl` for theme templates

Until now only compile-time macros made a `ValidatedUrl`: `Url.literal` and a
literal URL attribute, both checked by `Url.literalRejection`. A classic theme
declared with `WordPress.theme` (bead `wordpresshx-sdk-083`) adds a second
producer. A template record may declare `link:ValidatedUrl` (the post's
`get_permalink()`), and a header or footer record `homeUrl:ValidatedUrl`
(`home_url( '/' )`).

The generated PHP template reader, `includes/TemplateLocals.php` in the theme,
makes these values at run time. WordPress makes the URLs, but filters such as
`post_link` and `home_url` can return any value. The reader first checked them
with `Url.literal`'s rule, which `esc_url` and the browser's decoding can
defeat, as the next amendment shows. It now checks them with the run-time rule
of that amendment, `UrlRule.PATTERN`, the one the typed admin links use:

```php
return preg_replace( '<UrlRule.PATTERN>', '', strval( $value ) ) ?? '';
```

Any other value becomes the empty string. Rejected values include a
`javascript:` URL, a protocol-relative `//host` URL, `/"/host` and
`/&#47;host`, and `false` when WordPress has no permalink. `esc_url` still
runs where markup writes the value. The method is written by the CLI
(`ThemeEmitter`) with the pattern from the same constant that
`CheckedUrl.of` writes, so the two run-time producers cannot drift apart.

This producer is generated PHP owned by WordPressHx; it is not a Haxe API.
Application Haxe code still cannot convert a `String` into a `ValidatedUrl`,
and a plugin loader still may not return one (`WPHX7501`). The
`theme-wordpress` test (`scripts/scaffold/test-theme.py`) checks the rule in
WordPress 7.0 with a `post_link` filter that returns `javascript:alert(1)`,
`//other.test/x`, `/"/other.test/x` or `/&#47;other.test/x`: each gives
`href=""`. The same requests with a hand-written theme that calls only
`esc_url` write `//other.test/x` for the second and third, and keep the
character reference of the fourth (as `&#047;`), which the browser decodes
to `/`.
`scripts/scaffold/test-theme-url-rule.py` runs the reader's method from the
reviewed golden over URLs, bytes that are not UTF-8 and values that are not
strings (`null`, `false`, `7`, `1.5`), against verdicts written by hand.

The same reader makes the theme's `PostContent`, the HTML that `the_content()`
prints, by buffering that call. `PostContent` is written as it is, like
`BlockContent`, and a plugin loader may not return it either.

Theme PR 2 (bead `wordpresshx-sdk-083.4`) adds one more such type,
`TemplateTagHtml`: the HTML that a template tag rendered with WordPress's own
escaping, for a list's `pagination` (`get_the_posts_pagination()`), an
archive's `archiveTitle` (`get_the_archive_title()`), and a post's `pageLinks`
(`wp_link_pages()`) and `comments` (`comments_template()`, buffered). Theme
PR 3 (bead `wordpresshx-sdk-083.7`) gives it three more tags: a post's
`thumbnail` (`get_the_post_thumbnail()`), the site's `customLogo`
(`get_custom_logo()`), and each menu location's menu (`wp_nav_menu()` with
`'echo' => false`), the first two only with the theme support that gives them.
It has the rules of `PostContent`: written as it is in element text only, no
constructor or conversion, refused in a loader's result (`WPHX7501`), and made
only by the generated reader. The trust is the trust a hand-written theme
gives the same tags: core's themes print `the_archive_title()` and
`the_posts_pagination()` without escaping them again. A filter on one of these
tags can return any HTML, as it can in a hand-written theme. The run-time URL
rule covers the reader's own link fields (`link`, `homeUrl`), not the links
inside this HTML: a comment's permalink in `comments_template()` goes through
core's `esc_url` alone, so a `post_link` filter that returns `//other.test/x`
reaches it, as it reaches the same comment in a hand-written theme
(`scripts/scaffold/test-theme.py` scopes its hostile-link check to the
theme's own markup for this reason).

Theme PR 4 (bead `wordpresshx-sdk-083.10`, 2026-12-19) adds
`Templates.external(slot, path)`: a slot whose template stays a hand-written
PHP file of an asset root, which wphx copies as it is. That file is outside
this ADR's guarantee. wphx runs `php -l` on it and nothing else: no output
context, record or escaping rule applies to what it prints, as in any
hand-written theme. The API name says so (`external`), the README calls it
interop only, and the generated-file record names the author's file as the
copy's source, so `wphx inspect --why` on the theme's file shows that it is
not generated. The generated templates of the same theme keep every rule
above; the theme test checks that their pages still equal the hand-written
twin's next to a hand-written `single.php`.

## Amendment 2026-12-18: typed admin links, checked at run time

Bead `wordpresshx-g4.5` adds a producer of `ValidatedUrl` whose value is
known only at run time. `SettingsPage.url(SettingsClass)`,
`PostTypes.listUrl(PostTypeClass)` and `PostTypes.newUrl(PostTypeClass)` give
the URL of one admin screen of the plugin, or of core's posts or pages
(`Post`, `Page`), for an `href` in the markup package. The URL is what WordPress's `admin_url()` returns for a fixed path
that comes from the plugin plan: `options-general.php?page=<slug>`,
`edit.php?post_type=<name>` or `post-new.php?post_type=<name>`. It depends on
the `siteurl` option, the scheme, and the `admin_url` filter, which any
plugin can add and which can return any value.

So the generated PHP checks the value at run time. `Url.literal`'s rule is
not enough there: `esc_url` changes a URL before it is written, and the
browser decodes character references in the attribute. With that rule
alone, a filter result of `/"/host`, `/%0a/host`, `/&#47;host` or
`/&#9;/host` passes, and the browser then follows `//host`. The independent
review of this change found these cases with WordPress 7.0's `esc_url`. The
run-time rule therefore admits a URL only when:

- it starts with `https://` or `http://` (in any letter case), a single `/`
  (not `//`), or `#`, as `Url.literal` requires;
- it holds only the bytes that `esc_url` keeps (letters, digits,
  `-~+_.?#=!&;,/:%@$|*'()[]`, and every byte from 0x80), so `esc_url`
  deletes nothing;
- it holds no `%0a` or `%0d` (any letter case), which `esc_url` deletes;
- it holds no `&#`, the start of a numeric character reference;
- it is at most 4,096 bytes long.

Anything else becomes the empty string, including a value that is not a
string, such as `null` from a filter that forgets to return. Every URL that
this rule admits, `Url.literal` admits too. On an admitted URL, `esc_url`
only writes `&` as `&#038;` and `'` as `&#039;`, which a browser reads back,
and `[` and `]` as `%5B` and `%5D`, which is harmless. `esc_url` still runs
where markup writes the value. Its own `clean_url` filter runs after the
check, inside every `esc_url` call of the site, and can return any value; it
is outside this guarantee, as it is for any plugin's escaped URL.

The check is one expression, so `admin_url()` is evaluated once and the
value that is checked is the value that is escaped and written (unless a
`clean_url` filter rewrites it):

```php
\esc_url( \preg_replace( '<UrlRule.PATTERN>', '', \strval( \admin_url( 'options-general.php?page=sync-board' ) ) ) )
```

- `strval` makes a value that is not a string into a string, so the strictly
  typed generated file does not stop with a `TypeError`. An array becomes
  `"Array"` with PHP's warning; an object without `__toString` still throws,
  as it does in core's own `esc_url( admin_url() )`.
- The pattern matches the whole of a refused value and nothing in an
  admitted one, so `preg_replace` gives the value or `""`.
- The length bound and a possessive repetition keep the match inside PCRE's
  limits, and without the `u` flag PCRE reads bytes, so bytes that are not
  UTF-8 do not make it fail.

The producer is the macro `wordpress.hx.output._internal.CheckedUrl.of`. It
types a `String` expression, wraps it in this check, and gives the result the
type `ValidatedUrl` through `OutputBrand`. The pattern is one constant,
`wordpress.hx.output._internal.UrlRule.PATTERN`, which the theme reader's
check uses too. The project API's macros expand to
it with `admin_url()` of the planned path
(`wordpresshx._internal.AdminUrlMacros`). Only reflaxe.php compiles the PHP
functions (`@:phpGlobalFunction` externs), so the links work only in the
markup package. The three functions are refused outside it (`WPHX7703`): by
the stock compiles, and by the reflaxe.php compile for the project code that
markup calls. Application Haxe code still has no conversion from `String` to
`ValidatedUrl`: a `cast` that gives a `String` this or another output type is
an error of reflaxe.php, in a record and as a default too, and so is an
`untyped` default. An inlined function whose parameter takes more types, such
as `EitherType` or `Array<Dynamic>`, gives no conversion either: a field, a
method or an element has the type of the value it is really read from. Nor does
an application's own abstract that converts to or from `Dynamic`. Markup takes no
output type (a trusted child, a checked URL or KSES HTML) in a function that
Haxe inlines: that is an error, and the function must not be inline. Code that
calls `CheckedUrl.of` gets the check with its value.

The theme template reader of the amendment above first checked a permalink
with `Url.literal`'s rule alone, so the same `esc_url` and decoding gap
applied to a `post_link` filter's result there. It now uses this rule, from
the same constant. A `Url.literal` value written through `{...}`, which the
author controls, still had the gap; the amendment of 2026-12-21 closes it.

Evidence:

- `packages/cli/scripts/test-project-api.py` (`check_admin_urls`) compiles a
  fixture through reflaxe.php and compares its PHP with a reviewed golden. It
  runs that PHP with stand-ins for `admin_url`, `esc_url` and `esc_html` on
  the host's PHP and in the pinned PHP 7.4 and 8.4 images. For 48 `admin_url`
  results, 4 byte strings (2 that are not UTF-8, and 2 of 2 MB) and 4 values
  that are not strings, the link that reaches `esc_url` must be the result or
  `""`, as verdicts written by hand say. `Url.literalRejection` must give
  the same verdicts (since the amendment of 2026-12-21; before it, it had to
  admit every URL that the rule keeps).
- `scripts/scaffold/test-plugin-settings.py` checks in WordPress 7.0 that an
  admin notice and a settings page intro link to the plugin's settings pages.
  An `admin_url` filter that returns `javascript:`, `mailto:`, `?page=`,
  `//host`, `/\host`, `/"/host`, `/%0a/host`, `/&#47;host`, `/&#9;/host`, a
  URL with a quote and a script, or `null` gives the link an empty `href`.
  With `esc_url` alone, WordPress 7.0 would keep three of these as they are
  (`mailto:`, `?page=`, `//host`), turn four into `//host` (`/"/host`,
  `/%0a/host`, `/&#47;host`, `/&#9;/host`), write the quote-and-script URL
  without its `"`, `<` and `>`, write `/\host` as `/host`, and empty only
  `javascript:` and `null`. Another `http` or `https` URL is kept. On a site
  served from `/blog/`, the links start with
  `http://wordpresshx.test/blog/wp-admin/` and open their pages.
- `scripts/scaffold/test-plugin-content.py` checks in WordPress 7.0 that an
  admin footer in server HXX links to the post type's list and to its Add New
  screen, that both links open those screens, and that the Add New link is
  the one WordPress's own list screen writes.

## Amendment 2026-12-21: one URL rule for `Url.literal` and run-time URLs

Bead `wordpresshx-g4.10`. Until now `Url.literal` and a literal URL attribute
of server HXX had a looser rule than the run-time rule above: a start of
`https://`, `http://`, a single `/` or `#`, and no ASCII space, control
character or backslash. So `Url.literal("/\"/other.test/x")` and
`Url.literal("/%0a/other.test/x")` compiled, and `esc_url` wrote both as
`href="//other.test/x"`. `/&#47;other.test/x` compiled too, and the browser
decodes its reference to `/`. The author writes such a literal, so the risk
was low, but it was a second URL rule, and a weaker one.

Decision: a URL literal must pass the run-time rule. `Url.literalRejection`,
which `Url.literal` and a literal URL attribute call, matches
`UrlRule.PATTERN` itself, the pattern that generated PHP gives
`preg_replace`. PHP's PCRE matches that pattern without the `u` flag, so it
reads bytes; Haxe's macro interpreter reads characters. So the macro matches
the UTF-8 bytes of the literal, one character from U+0000 to U+00FF for each
byte, and the length bound counts bytes, as in PHP. `UrlRule` builds
`PATTERN` from three named parts: `MAX_BYTES`, `START` and `UNIT` (one
admitted byte).

The independent review of this change found that WordPress 6.8 and earlier
also defeat the run-time rule: their `esc_url` decodes `&amp;` before a
numeric reference, so `/&amp;#47;other.test/x` was written as
`/&#047;other.test/x`, which a browser follows as `//other.test/x`.
WordPress 6.9 (changeset 60616) writes `&#038;#47;`, which is text. A
generated plugin or theme requires WordPress 7.0, but the rule should not
depend on that, so it now refuses `&amp;#` too (in any letter case). This
changes the pattern that generated PHP holds, for typed admin links and the
theme reader: `&(?!#)` becomes `&(?!#|amp;#)`. `esc_url` decodes one
`&amp;` at most, so `/&amp;amp;#47;x` stays text and is admitted.

The review also showed that the earlier statement, that `esc_url` changes an
admitted URL only by writing `&`, `'`, `[` and `]`, was too strong. On
WordPress 7.0 `esc_url` also gives `""` for a `#` URL with a `:`, such as
`#a:b` (unless `/?` comes before the `:`), writes `;//` as `://`, writes a
scheme such as `HTTP://` in lower case, and keeps a named reference in
WordPress's list of entity names, such as `&quot;`, which a browser decodes.
None of these makes a link to another site or scheme. `UrlRule`'s documentation now lists them. Two dependencies
stay outside the guarantee, like the `clean_url` filter: the list of entity
names is the global `$allowedentitynames`, and a plugin that adds `sol` to
it would make `/&sol;host` reach the browser as `//host`. An admitted
`Url.literal("#a:b")` is written as `href=""`; that is not a safety problem,
and bead `wordpresshx-g4.19` tracks whether the rule should refuse it.

The compile error keeps the code `WPXHXX2021`. It uses the parts of the rule
to name a wrong start, or else the first refused byte or sequence, and one
fix. It quotes the literal as a Haxe string, so `"` and `\` are escaped and
a control character is written as `\xNN`, and the message stays on one line:

```text
WPXHXX2021 URL literal "/\"/other.test/x" contains " at byte 2, which the URL rule refuses; write it as %22
WPXHXX2021 URL literal "/%0a/other.test/x" contains %0a at byte 2, an encoded line break, which the URL rule refuses; remove it
WPXHXX2021 URL literal "javascript:alert(\"x\")" must start with https://, http://, a single /, or #
```

The literal attribute is written with HTML escaping and not through
`esc_url`, so some bytes that the rule now refuses there, such as `"`, were
not a risk in it. It has the same rule anyway, so that one rule describes
every `ValidatedUrl` and every URL that server HXX writes. The message for
it quotes the value after the HXX parser decoded its character references.

Evidence:

- `packages/hxx/scripts/test-server.sh` has compile-negative fixtures for
  `Url.literal` values with `"`, `<`, a backquote, a backslash, `%0a`, `%0D`,
  `&#47;`, `&amp;#47;`, a line feed, a `javascript:` URL with a quote, a
  URL that starts with `&#47;`, and 4,097 bytes (2,049 characters), and for literal `href` values with a
  leading space and a backslash. Each must give one error, with the message
  and position written by hand. A positive fixture compiles
  `https://example.test/a?b=c#d`, `/path`, `#top`, an upper-case `HTTP://`
  URL, `&`, `%20` and `%0b`, and characters outside ASCII, and requires each
  in the PHP, given to `esc_url` as written.
- `scripts/scaffold/test-theme-url-rule.py` (55 URLs) and
  `packages/cli/scripts/test-project-api.py` (51 URLs) require
  `Url.literalRejection` to give the verdicts written by hand for the
  run-time rule, which the generated PHP must give too. They include
  `/&amp;#47;other.test/x` and `/&AMP;#x2f;other.test/x` (refused) and
  `/&amp;amp;#47;other.test/x` (admitted).
- The reviewer ran WordPress's own `esc_url` (wordpress-develop 7.0.0 and
  6.8.5) and Chromium over the admitted values. In a second round, after
  the `&amp;#` change, about 25,600 admitted strings of a generated corpus
  reached the page as a same-site path, a fragment or an http(s) URL on
  both versions, and the compile-time and PHP verdicts agreed on about
  60,000 strings.
- `scripts/scaffold/test-theme.py` repeats a small part of that in CI. It
  gives every URL that `test-theme-url-rule.py` lists as admitted to the
  `esc_url` of the pinned WordPress 7.0, and Chromium must resolve each link
  to the kind written by hand: a path of the same site, a fragment, the
  origin of an http(s) URL, or no link for `https://`, which has no host. `//other.test/x`, `/"/other.test/x` and
  `/&#47;other.test/x`, given to the same check as if they were admitted,
  must be reported. It does not run WordPress 6.8 or a generated corpus.

## Amendment 2026-12-22: `Int` attributes and the typed form target

An ordinary attribute now also takes an `Int`: its decimal text goes through
`esc_attr`, as an `Int` in element text goes through `esc_html`. A
`{task.id}` in a hidden input no longer needs a conversion to `String`.

The `action` of a `<form>` has a second type, `FormAction<T>`. Like
`ValidatedUrl`, it has no constructor and no conversion from `String`. Only
`AdminPage.action(T)` makes one, for a form class that an action of the
plugin takes. Server HXX then writes three things that an author could
otherwise forget or misspell: `method="post"`, the run-time checked
`admin_url( 'admin-post.php' )`, and two hidden inputs with the action's
name and its nonce. The nonce is for the action, not for a record: the
generated action checks a post that a `PostOf` field names. The
compiler compares the controls between the form's tags with the fields of
`T`. A `formaction` in the form is refused, because it would send the nonce
to another address. So is a form inside any other form: a browser drops the
inner form's tag, and its button then sends the nonce to the outer URL.

Evidence: `packages/hxx/scripts/test-server.sh` compares the PHP of a typed
form with a reviewed golden and compiles 22 wrong forms.
`scripts/scaffold/test-plugin-admin-page.py` sends the form in WordPress 7.0,
with and without a right nonce, and takes the nonce check, and the escaping
of a title and of the notice, out of a copy to show that each attack then
succeeds. Limits: the check does not read a control, or see a form, in markup that
another function returns.

## Amendment 2026-12-22: a post's content from a plugin's loader

Superseded in part by the amendment of 2026-12-23 below: the filter moved from
markup to the generated adapter, which leaves it out for content that it can prove.

A plugin's loader may return one more type than text, numbers and enum
abstracts: `wordpresshx.api.RenderedContent`, which `Posts.renderedContent`
gives. Server HXX writes it through `wp_kses_post`, as it writes
`KsesHtml<PostContentPolicy>`.

A theme writes a post's content (`PostContent`) as it is, because the
generated template reads it from `the_content()`. A loader is different: it
runs in the private runtime, where stock Haxe can turn any `String` into any
abstract over `String`. So the type alone is no proof, and the filter at the
place that writes it is what makes it safe. A forged value gives nothing more
than a post by an author without `unfiltered_html` can hold. The cost: what an
administrator's post or a block may hold beyond that, such as an `<iframe>`,
a form or an inline SVG, is left out in such markup.

The stored text of a post is a `String`, so server HXX always escapes it.

Evidence: `scripts/scaffold/plugin-content-reads.py` prints an administrator's
post with a script and an `<iframe>` on a settings page in WordPress 7.0, and
shows both on a copy without the filter.
`packages/cli/scripts/test-project-api.py` refuses a markup function that takes
the content as `String`.

## Amendment 2026-12-23: a post's content prints as on the post's own page

`wp_kses_post` on every `RenderedContent` removed embedded videos, forms and
inline SVG that the site's own page shows. The type cannot prove where a text comes
from (the amendment of 2026-12-22), but the generated PHP can check it at run time.
Markup now writes `RenderedContent` as it is, like `PostContent`, and the only code
that gives markup one is a generated method of the plugin's adapter,
`PrivateBridge::rendered_content()`:

```php
return ! \is_admin() && ! \wp_is_serving_rest_request() && PhpRenderedContent::isOwnPage( $html ) ? $html : \wp_kses_post( $html );
```

**The proof.** `Posts.renderedContent` puts each text that the `the_content`
filters give into a list, kept in a static field and so for one request, when the post type has pages of its own
(`is_post_type_viewable`). `isOwnPage` looks the whole text up in it. A text that a loader
joined, cast, decoded, read from an option or got from another plugin is not in
the list. If it is equal to one that is, printing it is the same as printing the post.

**What printing the list adds.** A script in a post runs in more pages, but nobody
gets a right to run one that they did not have:

- WordPress filters `post_content` with KSES when it stores a post by a user without
  `unfiltered_html`: contributors and authors, everyone but a super admin on a network, everyone with
  `DISALLOW_UNFILTERED_HTML`, and code without a user in a web request.
- Who has that right can store a script. So can code that runs in such a user's request, and
  code in WP-CLI, which removes the filters when it has no user, also for
  `wp cron event run`. A text that such code took from another site or from a visitor
  can then hold a script. It runs at the post's own address, on the same origin, for the
  same visitors. The filter at print time hid it in a block only; the README says to clean such
  a text before it is stored.
- What blocks, shortcodes, embeds and `the_content` filters add is code of installed plugins, which
  the own page runs too. WordPress's Post Content block prints the same text.
- `Posts.renderedContent` gives nothing for a post that the visitor may not read or whose
  password they have not given.

A post type without pages has no such address, so its content stays filtered. `PostTypes.of`
always declares a public type, so today this holds for types of other plugins only.

**Where it stays filtered.** Where `is_admin()` is true, which includes `admin-ajax.php` and
`admin-post.php`, and in the answer to a REST request. The editor puts the
answer of the block renderer into its own document, beside the tools of whoever edits.
The post's own page is no precedent for that, and a preview loses little. A REST route that
PHP calls inside a page (`rest_do_request`) is part of that page, and a feed is one too, so both
have the content as it is.

**Limits.** A PHP worker that keeps static fields between requests keeps the list too, so a text
that a plugin stored and forged is then compared with older posts. On a network,
a loader that calls `switch_to_blog` can print a post of another site, whose
own address can be another origin. Neither is tested. Code that opens private
members of the SDK, or calls PHP of its own, can print anything, as any PHP plugin can.

**What did not change.** Only element content takes a `RenderedContent`. An attribute
does not, and server HXX has no `<script>`, `<style>`, `<textarea>` or `<svg>`. No
function makes one from a `String`, a loader may still not return `ServerMarkup`,
`PostContent` or `KsesHtml`, and there is no raw HTML. As for the other types, PHP
code that calls a generated markup function directly is trusted.

The plugin plan now records which fields of a loader's result are rendered content.
So the private compile and the reflaxe.php compile each check that the loader and the
markup function agree with the adapter about them.

Evidence: `scripts/scaffold/plugin-content-reads.py` compares the block with the
post's own page in WordPress 7.0, and takes each condition of `rendered_content()` and of the
list out of a copy, where the script or the drawing then shows.
`packages/hxx/scripts/test-server.sh` refuses six ways to make or misplace one in markup.
`packages/cli/scripts/test-wordpress-api.py` checks the list.

## Amendment 2026-12-23: a link from a plugin's loader

A loader's record may now hold a `ValidatedUrl`, which server HXX takes in `href` and `src`.
Before, a block could show a post's title but not link to it.

**The type proves nothing here.** A loader is code of the private runtime, where an unchecked
conversion can make any `String` a `ValidatedUrl`. So the generated adapter checks the value at run time,
as it does for rendered content, and the author writes `link: post.link` without a call that would
look like a check. `PrivateBridge::checked_url()` keeps a string that passes `UrlRule.PATTERN`,
the one rule for links, and makes every other string `""`, as a theme's template reader does. A
value that is no string does not match the declared type, and the block then renders nothing.

**A refused link is reported.** `<a href="">` on a page does not say why. So `checked_url()` calls `_doing_it_wrong()`,
as the adapter does for attributes that do not match. The report names the field and the block or page, and never holds
the text, which a visitor may have written. Each field of a block or page reports once in a request, because a
list can hold many links. A `""` from the loader means "no link", which is no fault.

**Where a `String` converts.** `ValidatedUrl` has `from String` only in the compiles that see markup as
signatures (`wordpress-hx-markup-package` without `reflaxe`). The compile that writes markup's public PHP has no
conversion, so a `String` that markup code gives to a link is a compile error. An explicit `cast` is
one too, also in a record (`{link: cast text}`), and for each of the other output types: reflaxe.php refuses
it. The conversion adds no power to the private runtime. Every link that goes from there to markup goes
through a loader's adapter.

**Why the same type.** A second type for unchecked links would need a second name in every
record and component, and markup would still take only one of them.

**What an attacker can try.** The link may be a block attribute, which any author writes, post meta, an
option, or a permalink that another plugin filters. `javascript:` and `data:` URLs, `//host`, `/\host`,
`/&#47;host`, an encoded or a real line break, and a quote that would end the attribute all give `""`.
`esc_url` still runs where markup writes the link; alone, it keeps `//host`.

**Limits.** An `https:` URL of any host passes: the rule is about the kind of a link, not about whom it
leads to. Markup also takes a `ValidatedUrl` in `action` and `formaction`, where such a host gets what a
visitor types into the form. Only the author of the plugin can prevent that, so the CLI's README says it. As for the other
types, PHP code that calls a generated markup function directly is trusted.

A route's answer still refuses a `ValidatedUrl`, because nothing checks it there.

Evidence: `packages/cli/scripts/test-project-api.py` runs every URL of the hand-written table for the rule through
the generated `checked_url()`. `scripts/scaffold/plugin-content-reads.py` shows 14 links in
WordPress 7.0, with their reports, and takes the check out of a copy, where `//other.test/x` then reaches the page.
`packages/hxx/scripts/test-server.sh` refuses a `String` as a link in markup.

## Amendment 2026-12-23: a post's featured image prints as WordPress made it

`with: [FeaturedImage(size)]` of a read gives the `<img>` of a post's featured image as a `RenderedContent`.
`wp_kses_post` would keep that `<img>`, but remove `srcset`, `sizes`, `decoding` and `fetchpriority`. A
phone would then load the large file, which a theme's `the_post_thumbnail()` avoids.

**The proof is the one of rendered content.** `PhpPostImages` puts the text that WordPress's `get_the_post_thumbnail()`
gives into the list of `PhpRenderedContent`, so `rendered_content()` prints exactly this text as it is, in this request, outside
the admin and the REST API. Every other text is filtered as before.

**Why it is safe to print.** WordPress builds the tag itself and escapes each attribute: the URL, the alternative text and the
classes. What a filter of an installed plugin adds, the theme prints too. Unlike a post's content, the text holds nothing that a user
wrote as HTML. So the list takes it for each post type, also one without pages of its own.

**The baseline** was a list of allowed attributes for one `<img>` in `wp_kses`. It would be a second rule beside the proof, and
must follow each attribute that a new WordPress adds.

**The rendered excerpt is not in the list.** `with: [RenderedExcerpt]` gives a `RenderedContent` that `wp_kses_post`
always filters. An excerpt is a paragraph of text, from which the filter takes nothing that a reader misses.

Evidence: `scripts/scaffold/test-plugin-queries.py` compares the `<img>` of a block with WordPress's own in WordPress 7.0,
with the files of its `srcset`. `packages/cli/scripts/test-wordpress-api.py` checks that the list has the image and neither a
changed image nor the excerpt.

## Amendment 2026-12-24: ordinary links that the rule lost

Bead `wordpresshx-khj.1.123`. The rule of the amendments above made ordinary, correct links empty that a
hand-written `esc_url()` prints: a query, a PHP file, a mail or phone link, a link with a line break after it in an
option. This amendment replaces what those amendments say about the starts, the spaces and the length. The aim is the same: no
admitted text may become a link of another kind, by `esc_url` or by the browser. A browser takes control
characters and spaces away from both ends of a URL, and tabs and line breaks from all of it.

| Text | Decision |
| --- | --- |
| `?paged=2` | Admitted. A browser reads it on the page's own site, whatever follows the `?`. |
| `index.php?p=3` | Admitted for one name of letters, digits and `-` with `.php`, at the end or before `/`, `?` or `#`. That is the test of `esc_url`, which writes `http://` before every other relative URL. The next character keeps `index.php:x`, a scheme, and `index.php;//host`, which `esc_url` writes as one, out. |
| `recipes/`, `example.org/x` | Refused. `esc_url` itself writes `http://recipes/`, a link to another host. |
| `mailto:`, `tel:`, `sms:` | Admitted, but markup writes them only in `href` (below). |
| A space, tab or line break around a link | Taken away, from both ends. |
| Another control character around a link | Refused. No ordinary text has one. |
| A space inside a link | Admitted. `esc_url` writes `%20`, as a browser does, so nothing around it is joined: `/ /host` stays a path. |
| A space in the host of an `http(s)` link | Refused. No browser opens it, and the report tells the author. |
| A tab or line break inside a link | Refused. A browser deletes it, so `/<tab>/host` is `//host`. |
| `{x}` in a path | Refused. `esc_url` deletes the brackets, so PHP prints another link, `/x`, and `/{/host` is `//host`. An author can write `%7Bx%7D`. |
| `%0A`, `%0D` | Refused. `esc_url` deletes them, so PHP prints another link, and `/%0a/host` is `//host`. `esc_url` keeps them in `mailto:`, but there the rule refuses them too: a second list of bytes for one scheme is not worth it yet. |
| More than 4,096 bytes | Admitted up to 8,192 bytes, with the white space. Common web servers refuse a longer request line, and a bound keeps the match within PCRE's limits. |

**The printed value is the checked value.** One pattern still does all of it. In a refused text it matches everything. In
an admitted text it matches only the white space around the URL, so `preg_replace` gives exactly the text between, which is what the
pattern tested. A space inside goes to `esc_url` as it is.

**Mail, phone and message links are for `href`.** A browser cannot load one as an image, and a form with such an `action` would
hand what a visitor typed to another program. The place is known where markup is compiled, and only there. So for `src`,
`action` and `formaction` server HXX writes `esc_url( preg_replace( '<UrlRule.CONTACT_PATTERN>', '', $url ) )`, which gives
`""`, also for the `admin_url()` of a typed form. A literal there is the compile error `WPXHXX2024`. A second type, for links that only `href` takes, was
rejected: every record, loader and component would have to choose between two names, and an author who chose `ValidatedUrl`
would still lose the link. Limit: a loader's mail link in an image's field becomes `""` without a report, because the adapter does not
know the place.

**Literals.** `Url.literal` and a literal attribute use the same pattern. A literal is admitted when the
pattern matches nothing in it, that is, when the run-time check would give it back unchanged. So white space around a
literal is an error, which the author corrects once. In a literal attribute a space is written as `%20`.

**Filters.** The change also holds for a permalink, the home URL and an admin link: a filter that returns `mailto:` or `?page=x`
now gives that link, as in hand-written PHP.

Evidence: hand-written tables, attacks included, with the exact result of each text
(`scripts/scaffold/test-theme-url-rule.py`, `packages/cli/scripts/test-project-api.py`); `packages/hxx/scripts/test-server.sh` for the
literals and the places; links in WordPress 7.0 in `scripts/scaffold/plugin-content-reads.py`, `test-plugin-settings.py` and
`test-theme.py`, the last also in Chromium. Once, outside the repository, a program gave 35.7 million random, mutated and enumerated texts to the
rule, to the `esc_url` of WordPress 7.0, 6.8 and 6.0, and to the WHATWG URL parser of Node. No admitted text changed its
kind. With any one of six guards taken out, the program reported links that did. `esc_url` can still change the host of an `http(s)` link that has a `;` or a named character reference in
its host, as before this change; it stays an `http(s)` link, of which the rule admits every host.
