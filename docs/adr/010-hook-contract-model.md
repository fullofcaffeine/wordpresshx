# ADR-010: Hook contract model

- Status: accepted (bounded, 2026-12-17; see the amendment of that date for the shipped API and the open parts)
- Date: 2026-08-02
- Owners/reviewers: Marcelo Serpa (product owner and PRD authority), Codex (architecture and WordPress 7.0 source review); the independent compatibility review this record once required became advisory under the owner's 2026-12-01 rule and was not run
- Bead: `wordpresshx-adr-010`
- Profiles/layers: `wp70-release` built-in hooks, project/third-party hook contracts, server authoring API, semantic plan, WordPress PHP profile
- Supersedes: none; refines ADR-005, ADR-006, and ADR-008 for hook registration/removal
- Superseded by: none

## Context

WordPress actions and filters share the native `WP_Hook` engine, but they do not
have the same application contract. An action reports an event and ignores the
callback return. A filter passes a value through a callback chain and each
callback's return becomes the next value. WordPress also exposes observable
priority ordering, same-priority insertion order, accepted-argument truncation,
callback identity, removal results, and dynamic hook names.

A generic event bus would hide those facts. So would an API that accepts an
arbitrary hook string, callback, integer, and `accepted_args`: it would merely
rename `add_action` and `add_filter` without using Haxe to rule out invalid
combinations. At the other extreme, a closed priority enum or finite catalog of
literal hook names would reject valid WordPress behavior and make custom and
dynamic hooks second-class.

The exact WordPress 7.0 source lock identifies commit
`26b68024931348d267b70e2a29910e1320d0094f`. In that source,
`add_action` delegates to `add_filter`; `WP_Hook` sorts numeric priorities in
ascending order and preserves insertion order within a priority; callback
invocation passes no arguments when `accepted_args` is zero, all arguments when
the count is large enough, and an ordered prefix otherwise. Removal uses the
same callback identity and exact priority used at registration. String,
object/closure, object-method, and static-method callbacks receive different
native identity construction.

The repository already contains useful but bounded implementation evidence:
the SDK-040 collector distinguishes actions and filters, infers callback arity,
requires `Void` for actions, and requires a filter to accept and return its
first value type. SDK-023 emits native `add_action`/`add_filter` calls and has a
real WordPress 7.0 action/filter fixture. Those slices do not define typed
truncation, custom/dynamic provenance, public priorities, removal, or
same-priority order. They cannot be treated as the complete SDK-050 contract.

During this decision, a real mismatch was found: semantic hook schema v1 and
the SDK-040 collector rejected negative priorities even though WordPress accepts
signed integer priorities. The focused fixture was first observed red with
`WPHX4017`; hook schema v2 removes that false restriction while preserving v1
as historical contract evidence. This fix does not by itself establish the
complete public hook API.

## Decision

### Hook references preserve WordPress meaning

The public typed layer uses separate references:

```haxe
ActionHook<Args>
FilterHook<Value, ExtraArgs>
```

`Args` and `ExtraArgs` are closed ordered argument products generated from an
exact-profile contract. This notation does not require application authors to
construct tuples manually; SDK-050 may expose arity-specific helpers or generated
methods as long as the compiler sees every position and no weak carrier enters
the public API.

An action callback returns `Void`. WordPress ignores action returns, so exposing
a returned value would create false data flow. A filter callback accepts the
filtered value in position zero and returns the same Haxe type. Additional
arguments are ordered and typed but are not returned. Nullable or branded value
types remain exactly as declared by the hook contract.

A built-in reference exists only when the selected exact profile contains the
hook and a reviewed typed contract has established action/filter kind, ordered
arguments, returned value, maximum documented arguments, provenance, and
evidence state. Inventory alone does not generate a stable wrapper. Ambiguous
signatures are omitted or kept experimental under ADR-008.

WordPress's special `all` hook has name-first/variadic behavior that does not fit
ordinary action references. It is withheld until a separate typed contract and
runtime proof exist; it must not be approximated by a broad callback.

### Accepted arguments are inferred and prefix-safe

The normal `listen`/`map` call infers native `accepted_args` from the statically
known callback arity. The inferred count must not exceed the hook contract's
maximum. An action may infer zero. An ordinary filter must accept at least the
filtered value, so zero-argument filters are rejected even though the native
engine can invoke a zero-argument callback.

Passing a smaller integer beside a wider callback is forbidden. Intentional
truncation uses an explicit typed prefix helper. That helper exposes a callback
whose Haxe arguments are exactly the selected prefix, records the matching
native count, and cannot skip or reorder positions. A count larger than the
contract or callback is a source-positioned compile error. SDK-050 owns the
exact ergonomic spelling and compile-negative matrix.

### Priority is branded, signed, and open-ended

`Priority` is an abstract over the complete signed Haxe `Int` domain, not an
enum. It supplies conventional presets:

| Preset | Value | Meaning |
| --- | ---: | --- |
| `Priority.Earliest` | `-100` | earliest SDK convention |
| `Priority.Default` | `10` | WordPress native default |
| `Priority.Late` | `100` | late SDK convention |

The preset names are conveniences, not bounds. `Priority.of(-1000)` and other
signed `Int` values remain valid after compile-time construction. The SDK makes
no claim that `Earliest` is the lowest value WordPress or PHP can represent.
Target-native integers outside Haxe's portable `Int` domain are not silently
rounded; a future target-specific escape requires its own typed boundary and
evidence.

Lower priorities execute first. Same-priority callbacks execute in registration
order, so that order is semantic plan data rather than an accidental consequence
of node-ID sorting, filesystem traversal, or emitter iteration. SDK-050 must add
and prove the explicit sequence representation before it claims tie ordering.

### Removable registrations retain native identity

The ordinary removable path uses a declared named function, declared static
method, or SDK-generated static method. Registration returns a typed
subscription/registration value that owns:

- the exact hook kind and resolved name;
- the exact native callback identity;
- the exact priority used for registration; and
- the selected profile/contract identity needed for diagnostics.

Removal emits or invokes ordinary `remove_action` or `remove_filter` with the
same callback and priority and returns the native `Bool`. `accepted_args` is not
part of WordPress's removal key. Changing priority is modeled as removal at the
old priority followed by registration at the new priority. Failure is preserved
as `false`; the SDK does not turn it into `Void` or unconditional success.

Anonymous callbacks whose stable identity cannot be retained are admitted only
through an explicit `PermanentListener`. That value has no removal API and makes
the lifecycle cost visible at the call site. The public happy path must not
promise removal for a reconstructed closure or object.

### Custom and dynamic hooks are typed contracts

A project-owned custom hook is declared through a versioned, content-addressed
typed project contract. A third-party hook is supplied by the ADR-015 adoption
bundle. Both record owner, kind, ordered argument types, filter return type,
maximum arguments, contract version/digest, and content-bound declaration or
source provenance. A consumer cannot upgrade an inventoried name into a typed
contract merely by choosing Haxe types at the call site.

A dynamic hook such as `save_post_{$postType}` is represented by a generated
pattern constructor with typed and validated segments. The constructor owns the
literal scaffold, segment encoding/validation, resulting action/filter contract,
and provenance. Arbitrary runtime concatenation produces no supported hook
reference. A low-level native extern may remain available as an explicitly
classified escape, but it cannot advance stable or runtime-tested hook claims.

#### Implemented first step: declared contracts (2026-12-03)

`wordpresshx-khj.1.2` implements a smaller form of project and third-party
contracts than the paragraph above describes. A static field declares a
contract with `Hook.declareAction` or `Hook.declareFilter`, and the field's
type gives the ordered argument types and, for a filter, the filtered value
type. The macro checks the declaration (hook name alphabet, named `String`,
`Int` or `Bool` arguments, a filter returning its first argument's type, no
reviewed hook declared again, not `all`, `doing_it_wrong_run` or
`doing_it_wrong_trigger_error`, which the adapter's `_doing_it_wrong()` report
fires). Two fields that declare one hook are refused only where both are
registered. The plan records the contract of each registered declared hook
(`hookContracts`, plan schema v8, in first-registration order), and the wphx
plan reader checks it again. The private compile compares each callback's
planned result type with its method, so a rewritten plan cannot turn a filter
into an action. Hook adapters set a class flag while they report a mismatch,
so a mismatched call made from inside `_doing_it_wrong()` returns without a
second report.

It records no version, digest, owner, or adoption-bundle provenance; the
owner's 2026-12-01 directive against committed receipts and digest pins does
not ask for them. A declared contract is the author's statement, not a
reviewed contract, and it advances no claim about the code that fires the
hook. That code is outside the compiler, so the generated adapter's run-time
check of each argument is the guard against a wrong declaration, and it
checks only the arguments that the callbacks take.

A filter declared as an action compiles: `add_action` is `add_filter`, and an
action adapter returns nothing, so `apply_filters` on that hook returns null.
Action adapters do not return their first argument to soften this. It would
not help a callback that takes no arguments, which WordPress calls without the
value, and it would make every action adapter return a value that WordPress
discards. Dynamic pattern constructors and object arguments remain open.
The amendment of 2026-12-23 decides how a plugin fires its own hooks.

### Emission stays native and ordered

The WordPress profile emits ordinary `add_action`, `add_filter`,
`remove_action`, and `remove_filter` calls. Hook names are literals from an exact
contract or results of an admitted typed pattern. Public callbacks are native PHP
callables with readable names and source correlation under ADR-005/ADR-014.

Registration order for equal priorities must survive collection, canonical plan
serialization, lowering, and PHP execution. A canonical sort used for byte
determinism may not become execution order unless it is sorting an explicit
sequence key. Native WordPress failures, warnings, callback exceptions, and
`false` removal results remain observable.

### Evidence boundaries

This ADR selects the architecture. It does not claim the SDK-050 authoring API,
custom-contract generator, dynamic patterns, removals, or full hook runtime
matrix are implemented. Current evidence is separated as follows:

- signed priority collection through hook schema v2: focused local compile
  evidence;
- static action/filter registration and value transformation: bounded historical
  SDK-023 WordPress 7.0 evidence;
- priority order, tie order, accepted-argument permutations, removal success and
  failure, permanent listeners, custom hooks, and dynamic patterns: not tested,
  owned by `wordpresshx-sdk-050`.

No publication, broad WordPress compatibility, or production-support state is
advanced by this decision.

## Rationale

Separate action and filter types turn the most important WordPress distinction
into a compiler error while still mapping directly to native calls. Arity
inference removes repetitive `accepted_args` without hiding truncation. An
explicit prefix adapter makes intentional truncation readable and type-checked.
An open signed priority preserves real WordPress ordering instead of pretending
three common values are exhaustive.

Stable static/named identities give removal a direct native meaning. Marking
unremovable callbacks permanent is more honest than returning a subscription
that cannot work. Versioned project/adoption contracts and generated dynamic
patterns let the API grow beyond built-ins without accepting arbitrary strings
or guessed types.

The design patterns consulted in `haxe.elixir.codex` and `haxe.ruby` reinforce
closed typed framework contracts, deferred validation, and generated ergonomic
surfaces, but neither repository supplies a WordPress hook model. The complete
port in `wordpresshx-port` supplies useful compatibility-oracle scenarios for
priority, accepted arguments, removal, `all`, references, and hook stacks. No
sibling code or fixture bytes are copied and no sibling checkout becomes a
build dependency.

## Alternatives considered

### Expose typed wrappers over raw hook strings

This is easy to implement and remains close to WordPress. It is rejected for the
authoring layer because action/filter kind, ordered arguments, returned value,
maximum arity, dynamic-name grammar, and provenance would remain caller claims.
It may exist only as an extern/unsafe boundary with appropriately narrow claims.

### Use one generic event bus

A framework-neutral `Event<T>` could look familiar outside WordPress. It is
rejected because filters transform values, removal uses native callable identity
plus exact priority, accepted arguments truncate positionally, and native order
and failures are public behavior. Hiding those rules would reduce compatibility
and diagnostic quality.

### Use a closed priority enum

Three named priorities would be concise. It is rejected because WordPress
accepts arbitrary signed integers and plugins routinely coordinate with values
outside three presets. The branded `Int` retains discoverable constants without
a false closed-domain claim.

### Treat every listener as removable

Retaining runtime closure objects can sometimes make removal work in one request.
It is rejected as the default contract because reconstruction, reload, generated
code, and lifecycle boundaries can change object identity. Removability is
promised only for forms whose exact native identity the SDK owns.

### Generate dynamic hook names by string interpolation

Interpolation is compact but cannot prove segment validation, action/filter
kind, or argument contract. Generated typed pattern constructors are selected.

### Defer the decision and keep the current collector shape

The existing collector and adapter fixture could support more examples quickly.
It is rejected because the false nonnegative priority restriction and missing
tie/removal/truncation semantics would become accidental public architecture.

## Consequences

Positive consequences:

- invalid action/filter return shapes and excessive arity fail during Haxe
  compilation;
- common hook registration needs no handwritten `accepted_args` or PHP;
- negative and custom priorities remain available;
- removal either maps to a stable native identity or is visibly permanent;
- custom and dynamic hooks can grow without weak types or arbitrary strings;
- generated PHP remains ordinary, debuggable WordPress code.

Costs and constraints:

- profile contracts must curate ordered arguments and filter return types, not
  just inventory names;
- same-priority order needs explicit semantic plan data;
- typed prefix truncation requires generated arity-specific APIs or equivalent
  compiler support;
- stable removal restricts the ordinary callback forms;
- dynamic patterns and third-party contracts require provenance and versioning;
- `all` remains withheld until its special variadic behavior is modeled.

## Evidence and commands

Independent behavior authority:

- exact WordPress 7.0 `src/wp-includes/plugin.php`, blob
  `0ca495b6f76d44986ae3725973b525aa65fffe32`, SHA-256
  `2e06902ae7d65d7dad37cbafd8e8feff83e4aeeff3a7839885ce7fe4f0c94d68`;
- exact WordPress 7.0 `src/wp-includes/class-wp-hook.php`, blob
  `cd6860c0f81f2401709debb4a40f4704ef249748`, SHA-256
  `a66fe7372af72876fc702e50943f9a2a8dff4ed7394163e07491b80a06e27f1d`;
- PRD §13.2 and the exact `wp70-release` source/catalog locks;
- SDK-023 bounded native action/filter WordPress fixture;
- `wordpresshx-port` commit
  `7fdda0aa5ea66900819842aefeac6747421e9130` hook-oracle design notes, consulted
  read-only without copied bytes.

The behavior-first signed-priority scenario is:

- precondition: a Haxe-authored action declares priority `-20`;
- action: the SDK-040 macro collects and serializes the hook node;
- result: schema v2 retains `-20` and inferred `acceptedArgs: 0`;
- prior edge behavior: base commit
  `48df6023f85ffa6de4c1554ae52776ec8b9046be` plus the new fixture failed with
  `WPHX4017: hook priority cannot be negative`;
- oracle: pinned WordPress 7.0 numeric priority sorting;
- owning surface: WordPress runtime/ABI contract with a focused semantic-
  collector owner; no compiler or package claim is advanced.

Acceptance checks for the proposed record:

```bash
bash scripts/semantic-collector/test.sh
bash compiler/wordpress/scripts/test.sh
git diff --check
```

The signed-priority compiler test is a focused owner. SDK-050 must add the
tracer bullet from ordinary Haxe hook references through generated PHP to real
WordPress order, accepted arguments, transformation, and removal observations.
An independent content-addressed compatibility review is required before this
record changes from proposed to accepted. (The owner's 2026-12-01 rule made
such reviews advisory; see the 2026-12-17 amendment.)

## Migration, rollback, and supersession

Hook semantic node v1 remains readable historical evidence. V2 changes only the
priority domain from nonnegative to signed integer and is the active collector
schema. It does not add tie-order, removal, or custom-contract fields; SDK-050
must introduce the appropriate versioned node/contract rather than overloading
v2.

No public hook package has been released. Prototype callers using raw `Int`
priorities migrate to `Priority`; ordinary literal values remain source-level
simple. Prototype manual `acceptedArgs` inputs migrate to inferred arity or an
explicit typed prefix adapter. Any code assuming anonymous callbacks are
removable must choose a stable named callback or `PermanentListener`.

Rollback may restore the previous collector/schema tuple, but that also restores
the known false rejection of negative priorities and cannot satisfy ADR-010.
A superseding ADR is required to collapse actions and filters, admit arbitrary
dynamic strings, change the removal key, make priority closed, permit implicit
truncation, or broaden `all` without its own contract.

## Amendment 2026-12-04: generated WordPress 7.0 core contracts

Bead `wordpresshx-khj.1.14`. The decision above admits a built-in reference
only after a reviewed typed contract. Five hooks (`Hooks`) meet that bar,
which left every other core hook to a declaration that each plugin writes
by hand. `wordpresshx.CoreHooks` adds a second, weaker evidence level: a
contract generated from the docblocks of the pinned WordPress 7.0 source.

- Source: the official WordPress 7.0 release tree in the pinned image, which
  `scripts/wordpress/verify-distribution.py` checks against
  `profiles/wp70-release/source.lock.json`. `scripts/wordpress-hooks/generate.sh`
  reads it with the image's PHP tokenizer; the generated module is committed
  and reviewed, and `--check` proves that it is the generator's output.
- Mapping: a contract is the longest prefix of the documented parameters that
  every core caller passes and whose types are exactly `string`, `int` or
  `bool`. It never claims a type that the docblock does not state; it is
  shortened instead. A filter whose value cannot be typed gets no contract.
- Corrections: `scripts/wordpress-hooks/overrides.json` can only remove or
  shorten a contract, with the source line that shows the docblock is wrong.
  An entry that changes nothing fails generation. Docblocks are most often
  wrong about database IDs and option values, which core passes as strings.
- Runtime oracle: `scripts/wordpress-hooks/type-recorder.php` records the PHP
  type of every argument that WordPress 7.0 passes to each contract's hook
  while a driver exercises posts, meta, terms, comments, users, options,
  media, menus, links, cron, REST, sign-on, Ajax handlers, front-end pages
  and admin screens, at three priorities. The check fails on any argument of
  another type, or when one of ten hand-picked hooks was never called. Its
  first run found 30 wrong contracts and a second review six more. Multisite
  paths are not driven.
- Evidence, stated once for the whole set (no per-field levels): contracts
  are core's docblocks, narrowed where core was seen or read to pass another
  type. The runtime recorder checked 620 of the 1,167 contracts with typed
  arguments on one single-site install; the rest are unverified. If core
  passes another type, the callback is skipped with a `_doing_it_wrong`
  report.
- Escape: a plugin may declare a covered hook itself, with a compile warning
  that names the contract it replaces. Declaring one of the five reviewed
  hooks, a hook as the other kind, or a filter whose documented value is
  never a String, Int or Bool (an array, an object or a callable) stays a
  compile error.
- The reviewed contracts keep precedence: their `CoreHooks` fields are
  aliases of `Hooks`.
- Runtime guard: a generated contract goes through the declared-contract path,
  so the adapter checks each argument's PHP type at run time and skips the
  callback on a mismatch, as for a declared contract.
- Evidence: `packages/cli/scripts/test-project-api.py` registers every
  contract with the declared-contract checks and compares hand-written rows;
  `scripts/wordpress-hooks/test.sh` runs the generator's rules on a
  hand-written tree and a plugin on generated contracts in WordPress 7.0.
  Independent cross-check at generation time (not committed): the WP-Parser
  based `@wp-hooks/wordpress-core` 1.12.0 types the docblock arguments the
  same way for every generated contract it lists; it does not list
  `enable_edit_any_user_configuration`, whose docblock is on an `if`.

Not decided here: object and array arguments (`wordpresshx-khj.1.31`),
contracts for dynamic hook names, driving the recorder with core's PHPUnit
suite or on multisite, and promotion of generated contracts to reviewed ones.
Lossless conversion of canonical decimal strings to `Int` in the adapter
(`wordpresshx-khj.1.48`) follows as its own change: see the next amendment.

## Amendment 2026-12-04: canonical decimal strings for `Int` hook arguments

Bead `wordpresshx-khj.1.48`. WordPress core passes many documented `int`
hook arguments as strings: IDs from `$wpdb->get_col()`, `get_var()` and
`term_exists()`, `get_option()` values, and `$_POST` fields.
`add_term_relationship` gets the term taxonomy ID as `'1'` on every post
save. The adapter's exact `is_int` check skipped those callbacks with a
`_doing_it_wrong()` report, so the previous amendment narrowed such
contracts instead and lost arguments that core documents and passes
correctly.

- Rule: a hook's `Int` argument `$v` matches when
  `is_int($v) || (is_string($v) && (string) (int) $v === $v)`, and
  `(int) $v` is within -2147483648..2147483647. The callback gets `(int) $v`.
  PHP's int cast followed by its string cast gives back exactly the
  canonical decimal form: no sign other than a leading `-`, no leading zero,
  no whitespace, no exponent or decimal point, and only ASCII digits. So
  `'5'`, `'0'`, `'-7'` and the 32-bit bounds match; `'007'`, `'-0'`, `'+5'`,
  `' 5'`, `"5\n"`, `'1e3'`, `'5.0'`, `''`, `'0x1A'`, `'2147483648'`, a value
  beyond PHP's own int range and full-width digits do not. The conversion
  loses nothing: the int is the number the string writes.
- Scope: hook arguments only, for reviewed, generated and declared contracts
  alike. `Bool` and `String` arguments are never converted (`'1'` is not a
  `Bool`, `5` is not a `String`). The REST and block-render adapters keep the
  exact check of `PluginHookAdapter.typeCheck`; their generated PHP is
  byte-identical.
- Filter values: an `Int` filter whose value arrives as `'5'` returns the int
  5, its documented type, when the callback runs. A skipped call returns the
  value unchanged.
- Recorder: `type-recorder.php` applies the same rule. With it the recorder
  passed without 21 narrowing entries, which were removed; the driver now
  also reads the Atom comments feed and runs the Add to Menu Ajax handler,
  and the check fails when one of those 21 hooks was not called. `month_link` and `day_link` keep the year now
  and still leave out the month, which `redirect_canonical()` and the
  Breadcrumbs block pass as a piece of `?m=` such as `'05'`. A crafted
  `?m=0999` passes a year with a leading zero; that only skips the callback
  with a report, so the year is not narrowed. Five multisite
  entries stay, with their reasons rewritten: core passes numeric strings
  there too, but the recorder does not run multisite. Removing the entries
  for `duplicate_comment_id` (null), `ngettext` (a float),
  `notify_moderator`, `notify_post_author` (`'1'` for a `bool`) and
  `wp_image_maybe_exif_rotate` (null) still fails the recorder. The list has
  28 entries, and the recorder checked 635 of the 1,180 contracts with typed
  arguments.

Alternatives considered: keeping the narrowing, which hides arguments that
core documents and passes correctly; accepting any `is_numeric()` string,
which would turn `'1e3'`, `' 5'` and `'5.0'` into numbers the caller did not
write; and converting in the REST and block-render adapters too, which this
change leaves out: WordPress's schema check already converts REST path
values, and block attributes come from stored post content, not from core's
hook calls.

Evidence: `packages/cli/scripts/test-project-api.py` runs the generated
adapter on every edge value above against hand-written outcomes, on the
host's PHP and on the pinned PHP 7.4 and 8.4 images;
`scripts/wordpress-hooks/test.sh` runs the recorder, and its plugin's
`add_term_relationship` and `CoreHooks.addedTermRelationship` callbacks get
the ID 1 as an `Int` on post save without a report;
`scripts/scaffold/test-plugin-rest.py` fires a declared filter and action
with `'7'` (accepted) and `'07'` (reported) in WordPress 7.0.

## Amendment 2026-12-17: accepted (bounded), the shipped API, and open parts

Bead `wordpresshx-adr-010`. This record is accepted as bounded. The
content-addressed review that it asked for became advisory under the owner's
2026-12-01 rule, so it no longer blocks acceptance. The decision above stands.
This amendment records the API that shipped (PR #33, `wordpresshx-sdk-plan.5.1`)
and the tasks that own the parts that are not built yet.

The shipped API:

- A plugin lists its hooks in `WordPress.plugin({hooks: [...]})` as
  `Hook.action(hook, callback)` and `Hook.filter(hook, callback)`, with an
  optional priority as the third argument. These are the `listen`/`map` calls
  of the decision above.
- `ActionHook<Callback>` and `FilterHook<Callback>` have one type parameter:
  the callback's Haxe function type. A filter's first parameter is the
  filtered value, and the filter returns that type. This is the
  arity-specific form that the decision allows in place of `ActionHook<Args>`
  and `FilterHook<Value, ExtraArgs>`.
- `Priority` is an abstract over `Int` with the presets `Earliest` (-100),
  `Default` (10) and `Late` (100). `Priority.of(n)` and `Int` literals give
  any other signed value. The priority must be a constant that the build can
  read (`WPHX7103`). When it is left out, it is 10.
- A callback must be a named `public static function`. An anonymous function,
  a variable, a method of an `extern` class or another expression is the
  compile error `WPHX7026`. The generated PHP registers a static method of the
  plugin's generated class, so the callback has the same identity in every
  request, and `has_filter` and `remove_filter` find it. One callback on one
  hook at one priority twice is the error `WPHX7102`, because WordPress keeps
  one entry for it.
- There is no `accepted_args` input. WordPress receives the callback's
  parameter count. A callback that takes fewer arguments than the hook passes
  gets their typed prefix. So no separate prefix helper exists, and a count
  cannot disagree with the callback.

Evidence on `main` at `e90abff0`: the two checks named above
(`scripts/semantic-collector/test.sh` and `compiler/wordpress/scripts/test.sh`);
`packages/cli/scripts/test-project-api.py`, which compiles the negative cases
of the hook API, `WPHX7026` among them, and checks each positioned error; and
`scripts/scaffold/test-plugin-private-wordpress.sh`, which
`scripts/scaffold/test-plugin-production.py` runs in CI. In WordPress 7.0 that
script reads `accepted_args` 0, 2 and 1 and priorities 10, 10 and 5 for the
three generated callbacks, and `remove_filter` returns `false` at a wrong
priority and `true` at the exact one.

Open parts. This acceptance does not claim them:

- `wordpresshx-rv8`: removal through the typed API (a registration value that
  calls `remove_action` or `remove_filter` and returns its `Bool`), and
  `PermanentListener`. Until then, anonymous callbacks are refused, and PHP
  code removes a callback by its generated name.
- `wordpresshx-khj.1.30`: firing a plugin's own declared hooks from Haxe
  (`do_action`, `apply_filters`); decided by the amendment of 2026-12-23.
- `wordpresshx-khj.1.31`: a `WP_Post` as an argument, decided by the amendment of
  2026-12-24. Other objects, and dynamic hook names (the typed pattern
  constructors of the decision above), stay open.
- `wordpresshx-khj.1.50`: documented sentinel values, such as `string|false`
  and `int|null`.
- `wordpresshx-sdk-050`: same-priority order. The decision above requires
  that two callbacks on one hook at one priority run in registration order. No
  test observes that order in WordPress yet.

## Amendment 2026-12-18: the two save actions of a post type

Context. `PostTypes.saved(Task)` names `save_post_<type>`, and
`rest_after_insert_<type>` had no typed hook. WordPress 7.0 fires the first
with `$post_id, WP_Post $post, bool $update` from `wp_insert_post`, and the
second with `WP_Post $post, WP_REST_Request $request, bool $creating` from
`WP_REST_Posts_Controller`, after it writes the request's terms and meta. In
both, the flag that a callback wants comes after an object that no typed
callback can take. The prefix rule above (a callback takes the first
arguments; `accepted_args` is its parameter count) cannot reach the flag.

Decision, for these two contracts only:

- The plan records all three arguments of each, with the type `Skipped` for
  the object that no callback takes and `PostId` for the `WP_Post` whose ID
  a callback takes: `postId:Int, post:Skipped, update:Bool` and
  `post:PostId, request:Skipped, creating:Bool`. A callback takes the
  arguments that are not `Skipped`, in order: `(postId:Int)` or
  `(postId:Int, update:Bool)`, and `(postId:Int)` or
  `(postId:Int, creating:Bool)`.
- `accepted_args` is the place of the last argument the callback takes, so 3
  for a callback with the flag. The generated adapter receives the skipped
  argument and does not look at it.
- For `PostId`, the adapter passes the `WP_Post`'s `ID` when it is an int
  from 1 to 2147483647; any other value is a mismatch, reported with
  `_doing_it_wrong()` as for other arguments. This is the only object
  argument. `wordpresshx-khj.1.31` (object arguments in general) stays open.
- `wphx` accepts `Skipped` or `PostId` only in exactly these two shapes, on
  a post type of the plugin, `post` or `page`. One adapter serves each
  callback, so a method registered on two hooks that pass its parameters
  from different places is the compile error `WPHX7122`.
- The flags keep WordPress's meaning: `update` is true for an update,
  `creating` true for a create. A callback that names its flag after the
  other action's flag is the compile error `WPHX7123`.

All other contracts keep the prefix rule, and their generated PHP does not
change.

Evidence: `packages/cli/scripts/test-project-api.py` (the compile errors and
the plan of a fixture with both callback forms; the generated adapters
compared with a reviewed copy and run against stand-ins on PHP 7.4 and 8.4)
and `scripts/scaffold/test-plugin-content.py`, which in WordPress 7.0 reads
`accepted_args` 3 for both, sees `update` false on a REST create and true on
an update, before the request's meta; `creating` true, then false, with the
request's meta and terms already written; `saved` for `wp_insert_post` and
`wp_update_post` from PHP and no `restSaved`; and refuses rewritten plans that
change these contracts or their callbacks.

## Amendment 2026-12-21: the action after every save of a post type

Context. Most "on save" code wants the post as it is after the save, with
its terms and meta. `save_post_<type>` (`PostTypes.saved`) runs inside
`wp_insert_post`, before the REST posts controller writes a request's terms
and meta, and `rest_after_insert_<type>` (`PostTypes.restSaved`) runs only
for a REST save. WordPress 7.0 fires `wp_after_insert_post` once for each
save, after both: `wp_insert_post` and `wp_update_post` call
`wp_after_insert_post()` unless `$fire_after_hooks` is false, and the REST
posts controller and `get_default_post_to_edit()` pass false and call it
themselves after their terms, meta and post format; `wp_publish_post` calls
it too. It passes `$post_id, WP_Post $post, bool $update, null|WP_Post
$post_before`, for every post type: there is no per-type form.

Decision:

- `PostTypes.afterSave(Task)` names `wp_after_insert_post` for one post
  type, a class of `postTypes`, `Post` or `Page`. Its callback takes `()`,
  `(postId:Int)` or `(postId:Int, update:Bool)`; `update` keeps WordPress's
  meaning and name, as on `saved`.
- The registration records the post type (`PluginHook.postType`); every
  other registration records null. The plan holds no contract for it, since
  contracts are one per hook name and `wp_after_insert_post` may also have
  the generated `CoreHooks` contract for a registration of every post type.
  Its arguments are fixed: `postId:Int, post:PostOfType, update:Bool,
  postBefore:Skipped`.
- The adapter always receives the `WP_Post` (`accepted_args` at least 2) and
  returns without a report when its `post_type` is not the registration's;
  a value other than a `WP_Post` there is a mismatch, reported as for any
  argument. So a revision, which WordPress saves on this action during an
  update (`wp_save_post_revision_on_insert`, priority 9), and an autosave of
  a published post, both of the type `revision`, do not run the callback.
- `wphx` accepts a post type only on `wp_after_insert_post`, for a post type
  of the plugin, `post` or `page`. One adapter serves each callback, so a
  callback registered for two post types, on `afterSave` and another hook,
  or on `afterSave` and as a lifecycle callback (which WordPress calls
  without the post), is the compile error `WPHX7122`, which suggests a
  second method.
- The post before the save is not offered. It is a `WP_Post` whose fields
  are the old ones but whose meta and terms, read through it, are the new
  ones; a typed form waits for object arguments (`wordpresshx-khj.1.31`).

The contracts and generated PHP of every other hook do not change; the plan
schema is `wordpress-hx.plugin-plan.v24`, which adds `postType` to each hook
registration.

Evidence: `packages/cli/scripts/test-project-api.py` (the compile errors;
the plan of a fixture with `afterSave` of a plugin type and of `Post`, with
no contract from `afterSave`, beside a `CoreHooks.wpAfterInsertPost`
registration that records its own; the generated adapters compared with a reviewed copy and run
against stand-ins on PHP 7.4 and 8.4, where a post of another type and a
revision are skipped without a report and a plain object, a text flag and a
missing `WP_Post` are reported) and `scripts/scaffold/test-plugin-content.py`,
which in WordPress 7.0 reads `accepted_args` 3 on `wp_after_insert_post` for
the callbacks with the flag, 2 for one without parameters and 1 for the
`CoreHooks` contract next to them, and nothing on the per-type actions; sees
one run per REST create and update and
per `wp_insert_post` and `wp_update_post` from PHP, with `update` false, then
true, after the request's terms and meta; a run for the auto-draft of Add
New; no run of a task callback for a core post, from REST or PHP; one run of
a `PostTypes.afterSave(Post)` callback, and two of the `CoreHooks` one, for a
REST update of a post that also saves a revision; and refuses rewritten plans
that give a registration a post type that is not the plugin's, `post` or
`page`, put a post type on another hook, drop it, turn the registration into
a filter, register one callback for two post types or as the activation
callback, or put `PostOfType` in a contract.

## Amendment 2026-12-22: a save callback does not run for its own saves

Context. `Posts.create` and `Posts.update` save a post, and WordPress fires
`save_post`, `save_post_<type>`, `wp_insert_post` and `wp_after_insert_post`
for each save. A callback on one of them that saves a post would run again for
that save, and again for the next, until PHP runs out of memory. In PHP the
author has to remember `remove_action` around the write.

Decision: the generated adapter of a callback on one of these four actions
holds a flag while the callback runs, and returns at once when WordPress calls
it meanwhile. The flag is cleared also when the callback throws. Other
callbacks run as before, so a second callback still sees the save. The rule is
per callback and not per post, so it also ends a callback that creates a post
of the same type. It holds for writes through `Posts` and through PHP
functions that the author declares.

A guard in the write itself was rejected: it would refuse a write to a post
whose save another callback is handling, which is legitimate.

Consequence: a callback does not see a save that it causes itself, also not one
of another post. Callbacks of other actions are unchanged and can loop, as in
PHP.

Evidence: `packages/cli/scripts/test-project-api.py` (the generated adapters:
nested calls, a second callback, a throw) and
`scripts/scaffold/test-plugin-content.py` (WordPress 7.0: a callback that
creates a task and changes another runs once, and runs up to its own limit on a
copy without the flag).

## Amendment 2026-12-23: a plugin fires its own declared hooks

Bead `wordpresshx-khj.1.30`. A declared contract served listening only, so a
plugin written in Haxe could not offer extension points to other plugins.

Decision:

- The hook reference itself fires: `ActionHook.fire(...)` and
  `FilterHook.apply(...)`. One declaration gives the name, the arguments and the
  result for both sides. A second form in the style of a registration,
  `Hook.fire(Shop.sent, id)`, was rejected: it is longer than the PHP call, and an
  editor does not offer it on the field.
- The author's method holds an ordinary `do_action` or `apply_filters` call with the
  literal name. A shared helper that takes the name as a value was rejected,
  because tools that look for hooks read literal names.
- A plugin fires only hooks whose names start with its slug in snake case, and
  no name that `CoreHooks` knows. The generator of `CoreHooks` also lists the
  names that WordPress builds, such as `save_post_*`. Such a pattern refuses a
  name when it has a fixed end, or when its fixed start covers the plugin's
  prefix. To refuse each name that fits would leave the plugin
  `user-role-editor` without any hook, because of WordPress's `user_*`. Every declared hook was the other choice. It
  would need no rule for names, but it lets a contract that was declared to listen
  to another plugin send that plugin's event. The cost: a plugin with an older,
  shorter hook prefix cannot fire those hooks yet.
- One name has one declaration in a plugin. The second field that a
  registration or a call uses is refused, whether it is registered or fired.
- The result of a filter gets the rules of the listening adapters: the declared
  type, or the canonical decimal string of an `Int`. For any other value the
  caller's own value is the result, and `_doing_it_wrong()` reports it once, not
  again from inside that report. To throw would stop a visitor's page for the
  mistake of another plugin. To return null or an `Option` would make every caller
  handle a case for which it already gave the answer, the value itself.
- An exception of a callback is not caught.
- Without WordPress nothing listens: an action has no effect and a filter gives
  its value. The compile of the markup package refuses both calls, and so does
  the browser compile in a class of the editor package. Elsewhere the browser
  compile accepts them, because it also types server code that the browser never
  calls; there the call throws.

The plugin plan does not record fired hooks: nothing outside the author's method
is generated for them.

Evidence: `packages/cli/scripts/test-project-api.py` (compile errors),
`packages/cli/scripts/test-wordpress-api.py` (generated PHP, results of every
type) and `scripts/scaffold/test-plugin-rest.py` (WordPress 7.0, with a listening
plugin written in PHP).

## Amendment 2026-12-24: posts as arguments, and names of other plugins

`wordpresshx-khj.1.31`. A callback can take a `WP_Post`, and a declared hook
can have a name such as `acf/save_post`.

- **A copy, not the object.** The callback gets a `HookPost`, a Haxe record of
  the values that WordPress passed. A `WP_Post` in Haxe would be a mutable
  object of untyped columns, shared with every other callback. A fresh read by
  ID would lose what the hook is for: `post_updated` passes the post before the
  update, which the database no longer has.
- **Meta by request.** `post.as(Task)` gives the `PostOf<Task>` that `Posts`
  functions take, and reads the meta when it is called. During `save_post` and
  `transition_post_status` that is often the old meta, so the documentation
  points to `PostTypes.afterSave`.
- **Raw texts.** WordPress marks a post whose texts it escaped for a form in
  the post's `filter`. The texts are then read from the stored post.
- **An address inside itself.** `as` and `Posts.find` read the post's address,
  and WordPress runs filters to make it. While a post's address is being read,
  a nested read of the same one gives `""`, as for a post without an address.
  Null or an error would make every reader of `link` handle a case that only
  such a filter meets.
- **No permission decision.** The hook gave the plugin the post already. Who
  may read a post stays with `Posts.find` and `Posts.list`.
- **Texts are untrusted.** They are `String`, which markup escapes.
- **Checked when it arrives.** The adapter passes on only an instance of
  `WP_Post` with an ID from 1 to 2147483647, and reports anything else.
- **Only as an argument that a hook passes.** A filter cannot return one, a
  hook that the plugin fires cannot pass one, and the markup package cannot
  take one, because it gets plain values only.
- **Contracts grow at their end.** The generator maps a documented `WP_Post`,
  and nothing wider such as `WP_Post|null`, so 70 contracts got a post and the
  arguments after it. A callback takes a prefix of its contract, so existing
  callbacks compile. The override list narrows nine more hooks, whose posts
  have the ID 0, a negative one, or are missing.
- **Names.** Words of lowercase letters, digits and `_`, joined by single `/`,
  `-` or `.`. The alphabet has no quote and no backslash, so a name is safe in
  a PHP string as it is. Names with one of the three signs that WordPress
  fires itself, literally or by a pattern such as `load-*`, stay refused. The
  generator writes that list from the source.

Objects of other plugins are not decided. A `WC_Product` has getters in place
of public values, and its class exists only where WooCommerce runs.

Evidence: `packages/cli/scripts/test-project-api.py` (compile errors, plans and
the adapter), `packages/cli/scripts/test-wordpress-api.py` (values, `as` and
`hasType`), `scripts/scaffold/test-plugin-rest.py` (rewritten plans) and
`scripts/wordpress-hooks/test-wordpress.py` (WordPress 7.0).

## Follow-up beads

- `wordpresshx-sdk-050`: prove same-priority registration order in WordPress
  7.0. The typed public API, inferred `accepted_args`, signed priorities and
  stable callback identity shipped; see the 2026-12-17 amendment.
- `wordpresshx-rv8`: typed removal and `PermanentListener`.
- Object arguments other than a `WP_Post`, and dynamic hook names.
- `wordpresshx-khj.1.50`: `string|false` and `int|null` sentinel values.
- `wordpresshx-khj.1.138`: fire hooks whose names do not start with the slug.
- `wordpresshx-sdk-013`: extend exact profile generation with typed hook
  signature/return provenance and the required removal function capabilities;
  inventory alone remains insufficient.
- `wordpresshx-adr-015` / `wordpresshx-g6.1`: supply accepted third-party
  adoption bundles before third-party hooks can become stable typed references.
- `wordpresshx-adr-019`: govern any raw-name/native-callable escape that bypasses
  this contract.
