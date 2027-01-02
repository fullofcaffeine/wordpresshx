# Gutenberg and browser source module

This directory owns the WordPressHx browser profile inside the assembled
wordpress-hx Haxelib. It is not a separately published package.

SDK-031 establishes the first bounded compiler/profile fixture, preserved as
historical evidence:

- exact Genes v1.36.3 source at its immutable release commit, admitted through
  the generalized Array-index fix in upstream PR #3;
- Haxe 4.3.7 and a scoped Lix dependency graph;
- exact Node 22.17.0, npm 10.9.2, TypeScript 5.9.3, and esbuild 0.27.2
  verification tooling;
- strict split-ESM TypeScript as the primary source lane;
- classic split-ESM JavaScript plus declarations as a bounded differential;
- an SDK-owned Haxe export directive projected to the generic
  @:genes.library retention contract;
- full-DCE public facade retention and private-member removal;
- binding-free side-effect and live ESM import behavior; and
- an ordinary JavaScript caller of both bundled outputs.

The SDK-030 Genes v1.33.0 receipt remains the historical compiler-selection
baseline. Every later pin must descend from that audited commit; the network
mode of `scripts/verify-dependency-lock.py` checks it. The pin never reads from
a mutable sibling checkout.

The upstream and package checks run as `bash packages/gutenberg/scripts/test.sh`.

G2.5 preserves the exact Genes v1.38.0 adoption that removed the legacy JSX
carriers; v1.41.4 added the generalized React/hook foundation from upstream PR
#74. The `compiler` entry of [`dependency-lock.json`](dependency-lock.json) is
the repository's one Genes pin: the version, tag, commit, tree and release
archive digest that the wphx CLI, the editor builds of plugins and these
package tests all use. The Lix files `haxe_libraries/genes-ts.hxml` here and in
`packages/cli` are generated from it:

```sh
python3 scripts/lib/genes_pin.py set vX.Y.Z   # point the pin at a Genes release (network)
python3 scripts/lib/genes_pin.py write        # regenerate the Lix files from the lock
python3 scripts/lib/genes_pin.py check        # run by scripts/check-repository.sh
```

`set` reads the tag's commit, tree and release archive from GitHub and refuses
on any mismatch, including a tag that does not descend from the SDK-030 audit
commit. A new Genes source also needs its license evidence in
`LICENSES/evidence/component-license-evidence.json`; `set` prints the steps.

WordPressHx reuses that release's context, dependency-list, and state-tuple
contracts. It deliberately retains its local React-node, object-ref,
reconciliation-key, and element-event adapters: those carry React 18 and exact
WordPress/Gutenberg Haxe ergonomics that are not identical to the current
generic Genes contracts. The provider calls remain `@wordpress/element`
imports; no WordPress symbol or runtime choice was moved into Genes.

The fixture is intentionally independent of WordPress package symbols.
WordPress package externs and React/Gutenberg HXX belong to SDK-032; official
dependency extraction, handles, asset PHP, and translations belong to SDK-033.
This boundary ensures a failure can be reduced to Genes without adding
WordPress names to the generic compiler.

The Haxe source remains the application authoring surface. TypeScript and
JavaScript under test/consumer and test/runtime are external-consumer/native
module fixtures, not required application source.

Run the complete gate from the repository root:

```sh
bash packages/gutenberg/scripts/test.sh
```

The gate downloads only checksum/commit-locked inputs, writes generated output
under temporary directories, and executes the Node portion inside the exact
content-addressed image selected by ADR-013. Its committed artifact inventory
also detects byte drift in the replayed generated tree and both browser
bundles, in addition to semantic, runtime, DCE, and size checks.

## Typed React and Gutenberg HXX

SDK-032 adds the first browser UI surface on top of that compiler profile. A
Haxe component can return inline markup directly; the profile-installed build
macro recognizes the Haxe `@:markup` expression and lowers it at compile time:

```haxe
public static function App():BrowserNode {
  final accepted = useState(false);
  final button = useRef((null : Null<HtmlButtonElement>));

  return <main aria-labelledby="title">
    <h1 id="title">Compiler proof</h1>
    <Notice status={NoticeStatus.Info} isDismissible={false}>
      This child is required and typed.
    </Notice>
    <Button
      ref={button}
      onClick={(event:ReactMouseEvent<HtmlButtonElement>) -> {
        event.preventDefault();
        accepted.set(true);
      }}
    >Accept proof</Button>
  </main>;
}
```

The application author does not call a browser parser or write companion JSX.
The neutral `tink_hxx` syntax tree is resolved against the exact
`wp70-release` browser-HXX profile and lowered through Genes to readable TSX.
The emitted bundle contains ordinary React and `@wordpress/*` imports and no
HXX parser, component registry, or markup runtime.

The admitted surface is deliberately bounded: curated HTML props, Button and
Notice from `@wordpress/components` 32.2.0, five hooks from
`@wordpress/element` 6.40.0, typed mouse/keyboard events, DOM refs, context,
children, fragments, conditionals, Array loops, closed prop spreads, and child
spreads. Unknown props, missing required children, open spreads, incorrect
event/ref targets, switch controls, and raw JSX fail during Haxe compilation.
So does a child whose type the component's `children` prop does not accept:
Genes reports `GTS-HXX-CHILD-003` at the child. Genes checks children only in
the code it generates, so a view that the build drops as unused is not
checked, and the editor's live diagnostics do not show this error.
Typed Haxe function components are the reusable component escape hatch.

A `null` that a prop's TypeScript type does not take also fails, with
`WPX3230` at the `null`: `disabled={null}` on Button, `checked={null}` on
ToggleControl, or `disabled={busy ? true : null}`. React and WordPress declare
many optional props without `null`. Leave the prop out to give it no value.
The same holds for a function component whose props type names a TypeScript
type with `@:ts.type`, such as `ButtonProps`, and for a field marked
`@:ts.optional`. A `Null<T>` prop, a `ReactNode` prop, React's `key` and
`ref`, and an optional prop of a typed Haxe function component whose props type
Genes writes as `prop?: T | null` take `null`. (Genes itself rejects `null`
for an optional `Undefinable<T>` field and a required field named `ref`, but
only in the code it generates.)

With TypeScript's exact optional properties, `disabled?: boolean` on
WordPress Button allows omission. An explicit `undefined` would require
`undefined` in the field type. An HTML button accepts that wider type,
which Genes also emits for `@:ts.optional final ?disabled:Bool`. To pass
that field to WordPress Button, read it once and leave it out when absent.
A null check keeps an explicit `false` intact.

```haxe
final disabled = options.disabled;
return disabled == null ? <Button/> : <Button disabled={disabled}/>;
```

If a function returns `Null<ButtonProps>`, save its result in `props` so it
runs once. Check `props != null` and assign
`final supplied:ButtonProps = props;` inside that branch. Spread
`supplied` as in the [forwardButton example](test/hxx-fixture/src/sdk032/fixture/Main.hx).
HXX still sees the declared nullable object type after the check and
reports `WPX3230` if you spread `props` directly. With the pinned compiler,
using `??` on the whole object can also introduce a temporary with
nullable fields that TypeScript rejects.

When you spread an object, its declared fields must fit the receiving props.
For example, spreading `options` with `checked:Null<Bool>` on `ToggleControl`
fails with `WPX3230`. Haxe optional fields usually include null in the
generated type. Give the field a fallback when building the object.
For example, write `final options = {checked: maybe ?? false};`.

A stored `ButtonProps` object can already contain the wrong value by the
time it reaches a spread. In a project, `wphx` also checks object literals
where Haxe expects WordPress component props. For example, if `maybe`
has type `Null<Bool>`, both `final options:ButtonProps = {disabled: maybe}`
and `show({disabled: maybe})` for `show(props:ButtonProps)` need a guard
or a fallback. You can also omit `disabled`. For a helper declared with
`...buttons:ButtonProps`, the same check applies to each argument in
that list. The check uses the declared props type at construction. It
does not inspect objects returned by JavaScript or stored behind
another type.

For named props and values written directly inside a spread such as
`{...{checked: maybe}}`, a guard can narrow `maybe`. In a project, `wphx`
uses Haxe's null safety to check these values. For a helper such as
`stack(...nodes:BrowserNode)`, this includes markup in every argument.
Without null safety, including in code with `@:nullSafety(Off)`, a typed
nullable expression can still reach the generated TSX, where TypeScript
can reject it.

The registration-proof fixture in
[`test/hxx-fixture`](test/hxx-fixture/src/sdk032/fixture/Main.hx) is a complete
Haxe-authored responsive page. It uses live Gutenberg Button and Notice
components, state, context, a ref, mouse and keyboard events, and reduced-motion
styles. To run all compiler, exact-source, strict-TypeScript, deterministic
bundle, React runtime, keyboard, accessibility, and source-map checks while
retaining a browser-preview build:

```sh
SDK032_VISUAL_OUTPUT=packages/gutenberg/sdk032-preview \
  bash packages/gutenberg/scripts/test-hxx.sh
python3 -m http.server 41732 --directory packages/gutenberg/sdk032-preview
```

The verifier builds the visual entry with the automatic React JSX runtime and
the exact Gutenberg component stylesheet. The provider declaration graph also
gets a full `skipLibCheck: false` lane. Its upstream Ariakit declarations do
not support `exactOptionalPropertyTypes`; a provider-only reproduction binds
the current 26 diagnostics to Ariakit file/code/span identities and fails if
the mismatch changes or escapes that provider boundary. Generated user modules
therefore get a separate stricter lane with that option enabled and zero public
`any` or `unknown` types. WordPressHx does not patch `node_modules` or publish
normalized declarations whose semantics it cannot independently guarantee.

G2.5 replaces Genes 1.36.3's three private `any[]` evaluation carriers with the
released generic linked-prop and linked-child protocol. Every embedded value
keeps its concrete inferred type and its authored evaluation position; the
live verifier now requires both the public and SDK-owned internal weak-type
inventories to be exactly empty. [`G2.1`](../../docs/compiler/g2.1-legacy-jsx-carriers.md)
preserves the legacy diagnosis, while the G2.5 receipt records the immutable
release adoption and upstream provenance.

## Same-source strict/classic differential

SDK-035 adds a deliberately small cross-printer contract on top of the SDK-032
compile-time HXX lowerer. One Haxe facade exports typed summary functions and a
hook-driven counter that returns inline markup. The pinned Genes source
is compiled twice: strict split-ESM TSX, and classic split-ESM JavaScript with
adjacent declarations. The SDK parser has already produced typed Genes JSX
intent, so both profiles set `genes.react.no_inline_markup`; running Genes'
source markup parser a second time would be ambiguous.

Run the complete differential gate from the repository root:

```sh
bash packages/gutenberg/scripts/test-differential.sh
```

The gate compiles each lane twice, compares every generated byte and retained
export manifest, and type checks the strict source and classic declarations
from the same external consumer under TypeScript 5.9.3 with
`skipLibCheck: false`. It inventories the authored public aliases and methods,
admits no public `any` or `unknown`, bundles with the automatic React JSX
transform, and runs four isolated Node 22.17.0/jsdom/React 18 processes. Pure data output,
server-rendered markup, initial mounted state, and a real bubbling click must
all match exactly.

TSX syntax versus `React.createElement`, adjacent declarations versus inline
types, and emitter-owned local spelling are recorded target differences. No
semantic difference is accepted, classic output remains a differential rather
than the production default, and the proof says nothing about source outside
the named corpus. The upstream `DualJsxMain.hx` fixture is recorded as a
concept reference at an immutable blob; it is not copied or used as a build
input. No Genes change or PR was needed.

## Official WordPress assets and translations

SDK-033 takes the same Haxe/HXX source through the exact official WordPress
build. Its fixture imports Gutenberg components and i18n from Haxe; an
SDK-owned native mount entry is supplied as a bounded build-boundary input.
A `wphx` project has no such entry: `wphx build` writes it. Developers do not
author or patch `asset.php`, dependency handles, versions, enqueue PHP, or
translation JSON.

Run the complete deterministic bundle and real WordPress proof:

```sh
bash packages/gutenberg/scripts/test-assets.sh
```

The gate compiles twice with Genes, installs the exact npm lock in the pinned
Node image with lifecycle scripts disabled, and builds both one-shot
development and minified production lanes with `@wordpress/scripts` 31.5.0.
It compares source imports, the official externalized report, final bundles,
unchanged official asset PHP, exact profile mappings, and a semantic native
enqueue plan. It also validates the Genes and Webpack Source Map v3 layers
independently, then throws deliberately in real Chromium from both official
bundles and resolves each frame to the same exact Haxe token. No filename,
basename, or nearest-line guessing is allowed. Finally, it emits an inspectable
plugin, checks PHP 7.4 and 8.4 syntax, and runs that plugin on WordPress
7.0/MySQL to prove dependency order, the final content version, and translation
attachment.

For a build-only replay, omit the database lane:

```sh
bash packages/gutenberg/scripts/test-assets.sh --skip-wordpress
```

Set `SDK033_ASSET_OUTPUT` to retain the semantic plan and generated native
plugin for inspection. Set `G24_SOURCE_CORRELATION_OUTPUT` to an empty directory
to retain the production ZIP, separate debug companion, source index, normalized
maps, real Chromium stacks, and canonical trace output. The installable ZIP
contains no maps, source index, Haxe/TSX source, source content, or inline map
directive; operators keep the content-bound debug companion separately and
provide source roots only during offline diagnosis. The emitted PHP/JS/JSON are
build artifacts; the Haxe fixture remains the application authoring surface.
Script Modules and unrelated entries or adapters are not claimed and require
their own exact-profile parity proof.

## Typed internationalization across PHP and JavaScript

**Superseded for project authors.** A plugin built with `wphx` translates its
text with `wordpresshx.I18n.tr` and `trn`
([Translations](../cli/README.md#translations-tr-and-trn)), which take the
English text and the plugin's slug instead of a keyed catalog, and leave
`.mo` and JSON files to translators and WordPress.org language packs. In
the editor package the same macro writes this package's
`wordpress.hx.gutenberg.i18n.I18n` functions. The keyed
catalog below (`wordpress.hx.i18n` in packages/core, `TypedI18n`, and
`Wp70I18nProfile`) stays as the SDK-055 tracer until its removal is decided
(`wordpresshx-khj.1.58`).

SDK-055 lets one Haxe catalog own the message identity, default text, text
domain, translator comment, context, plural shape, and placeholder type. The
same declaration drives native WordPress PHP gettext calls, browser calls to
`@wordpress/i18n`, POT extraction, binary MO output, and Jed locale JSON. This
removes the usual duplicated PHP/JavaScript message definitions without
replacing either WordPress runtime.

```haxe
final openTitle = Messages.string({
	key: "books.open-title",
	defaultText: "Open %1$s",
	comment: "Button label. The placeholder is a book title.",
	domain: "wordpresshx-sdk055"
});

final label = TypedI18n.string(openTitle, "Atlas");
```

Catalog declarations and translations require compile-time string literals.
Only numbered `%1$s` and `%1$d` placeholders are admitted by this first typed
surface. A missing, extra, or incorrectly typed browser substitution fails at
the Haxe source position. Runtime-only text must enter through the explicitly
named `ExternalMessages` boundary; deterministic extraction and packaging
reject that boundary because its source bytes and translator context are not
known at compile time.

Run the deterministic artifact and real WordPress 7.0 proof:

```sh
bash packages/gutenberg/scripts/test-i18n.sh
```

The gate compiles and builds twice, compares every generated artifact, checks
seven focused compile failures, parses the POT, Jed JSON, and GNU MO through an
independent verifier, and lints native PHP on 7.4 and 8.4. Its final tracer
loads Spanish through normal WordPress gettext and script-translation APIs,
then observes the same values in a frontend page and the real block editor.
Use `--skip-wordpress` for the build-only replay. Set `SDK055_I18N_OUTPUT` to an
empty directory to retain the generated plugin for inspection. This evidence
is limited to the exact `wp70-release` profile and `es_MX` fixture; it is not an
unqualified claim for every locale or WordPress version.

## Typed block metadata and native `block.json`

SDK-060 removes a common three-way drift problem: the Haxe attribute type, the
browser registration, and WordPress' `block.json` can no longer describe
different blocks. A public Haxe class is the attribute schema. Each public field
is an attribute, and its initializer gives the attribute's type and default:
`public final count = 6;` is an `integer` attribute whose default is `6`. No
constructor is needed, the fields stay read-only, and user code cannot
construct the class. The initializer must be a literal or an inline constant: a
string, finite number, `Bool`, enum constructor or constant, or an array of these
(`WPX6019`, reported at the initializer).
Where Haxe allows no initializer, in an extern class or for a final field that a
hand-written constructor sets, `@:wpDefault(...)` gives the default instead; a
field with both is `WPX6017`.

WordPress uses the Haxe field name as the attribute key, including in older
versions of a block. For example, `@:native("duration")` on `minutes` would
make the editor read `duration` while WordPress supplies `minutes`. The
compiler reports `WPX6011` at the annotation. Remove it so edits, saves and
migrations all read the stored value. A matching `@:native("minutes")` is
allowed and unnecessary.

Field metadata adds only the WordPress facts Haxe cannot infer, such as
where saved markup is read from.

Source and role values use their complete SDK type paths because these
annotations live on a separate schema class. The macro validates the nominal
enum-abstract identity, so a local lookalike named `AttributeSource` or
`AttributeRole` fails compilation instead of silently producing metadata.

```haxe
final class CalloutAttributes {
  @:wpSource(wordpress.hx.gutenberg.block.AttributeSource.RichText)
  @:wpSelector("p")
  @:wpRole(wordpress.hx.gutenberg.block.AttributeRole.Content)
  public final message = "";

  public final tone = CalloutTone.Info;
}
```

`CalloutTone` is a normal Haxe enum whose constructors have explicit
`@:wpValue` strings. The compiler checks its default, derives the allowed JSON
values, and gives edit and save code the same closed Haxe type
([Enum attributes](#closed-sets-and-enum-attributes)). A block then
declares user-facing metadata, stable supports, and logical asset IDs:

```haxe
Block.define(CalloutAttributes, {
  name: "wordpresshx/callout",
  title: "Editorial callout",
  category: BlockCategory.Design,
  supports: {
    anchor: true,
    align: [BlockAlignment.Wide, BlockAlignment.Full],
    color: {background: true, text: true}
  },
  assets: {
    editorScript: "callout-editor",
    style: "callout-style"
  }
});
```

The selected profile supplies API version 3, the exact upstream schema
identity, and the admitted metadata/support vocabulary. The asset manifest
maps each logical ID to either a final staged file with its SHA-256 digest or a
profile-owned WordPress handle. The compiler fails before publication if a
file is absent, stale, assigned to another block, has the wrong asset kind, or
uses a handle outside `wp70-release`.

Output is ordinary deterministic `block.json`, not a WordPressHx runtime
format. An adjacent registration plan records the same block name, metadata
path, and metadata digest for native `register_block_type` and
browser `registerBlockType`; it is build evidence consumed by later emitters.
WordPress remains the runtime registry and metadata authority.

Start with the two-block walkthrough in
[`test/block-metadata-fixture`](test/block-metadata-fixture/README.md). Run the
compiler, exact-profile verifier, replay, and negative fixtures without Docker:

```sh
bash packages/gutenberg/scripts/test-block-metadata.sh --skip-wordpress
```

Omit `--skip-wordpress` to install the generated metadata on exact WordPress
7.0 and prove static registration plus a real dynamic render-file call.

## Typed static edit/save and durable migrations

SDK-061 connects that metadata to a real Haxe/HXX block implementation. Edit
and save are separate nominal boundaries: only `EditProps<Attributes>` exposes
the native partial-update capability, while `SaveProps<Attributes>` is a
read-only serialization input. `EditAttributes.set(props, {message: next})`
takes an object literal and checks it field by field at compile time: each
field must be a public field of the attribute class (`WPX6102`), and each value
must already have that field's type (`WPX6103`): `null`, a dynamically typed
value such as the result of `haxe.Json.parse`, a value whose type is not
known yet (`[][0]`), an array whose items may be null (`Array<Null<String>>`),
a value of another abstract type (also of another enum abstract, or one
that converts through `@:to`), and a value with a type conversion (`cast`) or
an untyped block in it are refused, because WordPress would store them as
they are. A conversion takes whatever type the call expects, so without this
check `EditAttributes.set(props, {message: cast 5})` would store the number
five. The check reads the value as written, so it does not see a conversion
in a local, a constant or a function that the value only names.

When the value is always one of the values written in it, the check reads
those values: inside parentheses and metadata, in both branches of a
conditional, in each case of a switch, as the last value of a block, in the
body and the catches of a `try`, on both sides of `??`, and in each item of
an array literal or of an array comprehension, `[for (tag in tags) tag]`. It
reads a type check and also the value inside it. So a type check such as
`(haxe.Json.parse(text) : String)` or `(null : String)` in these places does
not hide the value that it checks, and a branch does not hide a value either:
Haxe types `ready ? haxe.Json.parse(text) : text` as a `String`. A `null` is
accepted where it cannot be the value: on the left of `??`, and for a local
in the branch of a conditional whose whole condition compares that local
with `null`, as in `name != null ? name : "untitled"` (not in a longer
condition, a `case null` or an array item). Every other value is checked by
its type only: a call, an operator, an index or field access, or a local
variable. So in `tags.concat([null])` the check sees only the
`Array<String>` that `concat` returns, in `[(null : String)][0]` only the
`String` of the index, and in
`{final parsed:String = haxe.Json.parse(text); parsed;}` only the type
written on `parsed`. An array that a block fills in another way than an
array comprehension, as in `{final all = []; all.unshift(text); all;}`, is
checked as the local that the block ends with. Haxe inlines some functions
into the value; the check reads that code as it reads written code, but takes
the type that the function's result is converted to, so `Std.parseFloat(text)`
is a `Float`. A value whose type is not known yet is refused, also a local
that the value declares. A local declared outside the value, or a field read
from one, takes the attribute's type, as the parameter does in
`tone -> EditAttributes.set(props, {tone: tone})`. An `Int` is accepted for a
`Float` attribute, also as an array item. An
enum attribute takes a constructor of its enum
([Enum attributes](#closed-sets-and-enum-attributes)). One call can set several
fields. Each value is emitted with its field's type, and the literal becomes
the native `props.setAttributes({message: next})` call Gutenberg expects; an
update with an enum attribute makes that call in a small helper. The
selector form, `EditAttributes.set(props, selected -> selected.message, next)`,
sets one field with the same checks and emits the same call.

### Closed sets and enum attributes

An attribute that holds one of a few words is an enum abstract over `String`:

```haxe
enum abstract Shelf(String) {
  final Fiction = "fiction";
  @:label("Non-fiction") final NonFiction = "non-fiction";
}

public final shelf = Shelf.Fiction;
```

A constant is its word, so nothing is converted when it is written. Reads,
defaults, `EditAttributes.set`, transforms, migrations and variations work as
the rest of this section says for an enum, and an unknown word reads as the
default. `EditAttributes.selectControl(props, attributes -> attributes.shelf)` gives
the props of a `SelectControl` for it: the value, `onChange` and one option per
constant, labelled with its `@:label` or its name in words, and translated in a
plugin's build. An attribute of another type is `WPX6106`. The type must not
convert `from` another type, and its words are literals, each once (`WPX6016`).
Dynamic blocks take closed sets too, but no arrays of them.

An attribute may also be a Haxe `enum`. WordPress stores an enum attribute as its `@:wpValue` string, in the editor and
in the block comment. Haxe code never sees that string: it reads and writes
constructors with `==`, `!=`, `switch`, `match` and `getIndex()`. The compiler
converts between the two using the mapping on the enum.

```haxe
enum CalloutTone {
  @:wpValue("info") Info;
  @:wpValue("warning") Warning;
}

// edit: stores "warning"
EditAttributes.set(props, {tone: Warning});

// save: compares constructors, though WordPress passes "warning"
final urgent = props.attributes.tone == CalloutTone.Warning;
```

With `using haxe.EnumTools.EnumValueTools;`, a save view, `migrate` or
`isEligible` can also read `tone.getIndex()` on a concrete Haxe enum.
It gives the constructor's position counting from zero. WordPress still
stores the declared `@:wpValue` string. Reordering constructors can change
markup that depends on their numbers, so use a `switch` when a class or
label belongs to a particular constructor.

| Where | What the compiler converts |
| --- | --- |
| `edit`, `save`, a deprecation's `save` | `props.attributes`, before the view runs |
| `migrate`, a transform's function | the attributes it takes, and the ones it returns |
| `isEligible` | each read of `CommentAttributes` |
| `EditAttributes.set`, `Template.block` | each value written |
| defaults, a variation's `attributes` | the literal, into `block.json` |

An attribute that is an array of enum values is converted item by item.

A stored value that is none of the enum's strings, such as one from another
version or edited by hand, reads as the attribute's default. For an array, one
such item gives the default of the whole array. For a single enum value,
WordPress does the same itself: its parser when the editor loads the post, and
`WP_Block_Type::prepare_attributes_for_render` in PHP. Neither checks the items
of an array, as `block.json` does not list them. Reading does not write: an
array with an unknown item stays stored until something writes the attribute,
while the save view writes the markup of the default.

The value written must be a constructor of the attribute's own enum. The stored
string, another enum's constructor, `null` and a value that the compiler cannot
check are `WPX6103`. A misspelt constructor, and a value of another type beside
a right one in an array or a conditional, are Haxe's own type errors, at that
value. Where the attribute gives the type, as in `EditAttributes.set`, a
constructor's name is enough, without an import.

An enum value has no text of its own, so markup that depends on it, such as a
class name, says what each constructor gives:

```haxe
final className = switch props.attributes.tone {
  case Info: "is-info";
  case Warning: "is-warning";
};
```

For the views of a block with an enum attribute, `props.attributes` is a copy
that WordPress did not make. In an edit view the copy, and each array in it, is
the same object as long as WordPress's own is, so a hook that depends on it
does not run again without a change.

Limits: a dynamic block takes no Haxe `enum` (`WPX6121`), as the server gets the
word. An enum attribute
read from the HTML (`@:wpSource`) is converted when it is read, but the save
view must write the `@:wpValue` string into the markup itself.

`test-static-block.sh` runs a registration with enum attributes
([`enum-attributes-fixture`](test/enum-attributes-fixture/src/panels)) on
`@wordpress/blocks` 15.13.0, against the hand-written
[`enum-attributes.json`](test/expected/enum-attributes.json): saved views,
unknown values, a migration, edit writes and transforms. The WordPress 7.0 lane
sets an enum attribute and a list of them in the editor, saves, reloads and
reads them back, and migrates a panel stored with an old enum value.

### The edit and save boundary

This boundary keeps the edit setter out of save code. What else a save view
may do is checked after typing ([What a save view may do](#what-a-save-view-may-do)).

```haxe
public static function edit(props:EditProps<CalloutAttributes>):BrowserNode {
  return <aside {...BlockProps.edit({className: "wphx-callout--editor"})}>
    <PlainText
      ariaLabel="Callout message"
      value={props.attributes.message}
      onChange={next ->
        EditAttributes.set(props, {message: next})}
    />
  </aside>;
}

public static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
  return <aside {...BlockProps.save({className: "wphx-callout"})}>
    <p class="wphx-callout__message">{props.attributes.message}</p>
  </aside>;
}
```

Every current and deprecated attribute has an explicit default, so missing and
`null` cannot blur together; an attribute without one is `WPX6105`, reported at
its field. Ordered `StaticBlock.deprecated(...)` records have
their own old attribute type, exact old save function, exact old-to-current
migration, and optional typed eligibility predicate. The generated browser
registration and generated `block.json` must agree on the block name and full
attribute schema before publication.

WordPress validates each old save with its own block API version. When
the old block used API v3, declare that on its deprecation so a plain
element keeps the wrapper classes the author wrote.

```haxe
StaticBlock.deprecated(LegacyCalloutAttributes, {
  version: "0.9.1",
  apiVersion: 3,
  save: CalloutBlock.legacySave,
  migrate: CalloutBlock.migrate
})
```

Here `version` names the saved format. The optional `apiVersion` accepts
the literal `3` in this profile. Omitting it keeps WordPress's older
behavior, which can add the default block class to a plain element. If
both formats shipped, list both deprecations, newest first, with their
own version strings. The [callout example](test/static-block-fixture/README.md)
shows how the two forms can share a save view and migration.

`StaticBlock.register` is the block's one declaration. Besides `name`, `edit`,
`save`, and the optional ordered `deprecations`, it takes the same `block.json`
metadata as `Block.define` (`title` and `category` are required), except
`assets`: the block's editor script is the adjacent `editor.js` bundle, or the
script that `-D wordpress_hx_block_editor_script=<path from the plugin root>`
names, which several blocks can share. With
`-D wordpress_hx_static_block_output=<directory>` the same compilation writes
`blocks/<slug>/block.json`. `category` is a `BlockCategory` value, written as
`BlockCategory.Text` or, where the expected type resolves it, as `Text`. In a
WordPressHx plugin, `WordPress.plugin({blocks: [...]})` declares the block and
writes this call; see the CLI README.

```haxe
StaticBlock.register(NoteAttributes, {
  name: "typed-news/note",
  title: "Typed note",
  category: BlockCategory.Text,
  edit: Note.edit,
  save: Note.save
});
```

`DynamicBlock.register` declares the browser half of a dynamic block the same
way, with no save view and no deprecations: it registers the `edit` view and,
as `save`, WordPress's `InnerBlocks.Content`, so the editor stores the block
as a comment with its attributes and its inner blocks (a self-closing comment
when it has none), and a server function renders the front end. Every attribute must be a
`String`, `Int`, `Bool` or enum abstract over `String`, with a default and no
`@:wpSource` (`WPX6121`).
Static and dynamic blocks share one plan, which records each block's kind and
attributes class in registration order, and one `block.json` emitter. In a
WordPressHx plugin, `Blocks.dynamicBlock` in `WordPress.plugin` names and
checks the server render function and writes this call; see the CLI README.

```haxe
DynamicBlock.register(CardAttributes, {
  name: "typed-cards/card",
  title: "Typed card",
  category: Widgets,
  edit: Card.edit
});
```

The direct registration above expects an edit view with one `EditProps`
parameter. In a plugin, [`Blocks.dynamicBlock` can also pass a typed context
record](../cli/README.md#block-context-inner-content-assets-and-preview)
as the second parameter. The CLI generates the one-argument callback that
reads the declared keys from Gutenberg's current props. The save function
still stores only the inner blocks inside the block comment.

Use `ServerPreview.of(props)` in a dynamic block's edit view to preview its
server output. WordPress's preview endpoint needs a render function. For a
static block, show the current attributes in the editor instead. The editor
compile follows the registered static edit view and the Haxe helpers it
can resolve and reports `WPX6147` at a reference to `ServerPreview.of`.
A dynamic block in the same editor script can still use it.

The check follows typed Haxe references. When using the lower-level
`StaticBlock.register` directly, pass the edit function by name or write
it in place. A callback stored in a local before registration can hide its
body from the check, as can calls dispatched at runtime.

Besides the base catalog's `Button` and `Notice`, an edit view may use the
components that the `static-block` catalog admits: `PlainText` from
`@wordpress/block-editor`, `ServerSideRender` from
`@wordpress/server-side-render`, and `ToggleControl` from `@wordpress/components`,
the switch WordPress uses for a `Bool` attribute:

```haxe
<ToggleControl
  checked={props.attributes.vegetarian}
  label="Vegetarian"
  onChange={next -> EditAttributes.set(props, {vegetarian: next})}
/>
```

`ToggleControlProps` binds these props of the exact `@wordpress/components`
32.2.0 types: `label` and `onChange: Bool -> Void`, which are required, and
`checked`, `help`, `disabled` and `className`, which are optional. It leaves out
`__nextHasNoMarginBottom`, which 32.2.0 ignores, the function form of `help`,
and the native `<input>` attributes. A value of the wrong type, such as
`checked="yes"`, is a Haxe type error at the value, `checked={null}` is
`WPX3230` (leave `checked` out instead), a missing required prop
is `WPX3216`, and a prop that the binding does not have is `WPX3226`. The edit view of
[`test/toggle-control-fixture`](test/toggle-control-fixture/src/toggle/RecipeEditor.hx)
compiles with this catalog alone, and its TSX must equal the reviewed golden
[`test/expected/toggle-control/RecipeEditor.tsx`](test/expected/toggle-control/RecipeEditor.tsx).
The editor-plugin and data-store catalogs admit the same `ToggleControl`.

Follow the beginner walkthrough in
[`test/static-block-fixture`](test/static-block-fixture/README.md). Its gate
proves deterministic Genes TSX, strict TypeScript, official WordPress bundles,
native Gutenberg parse/serialize/replay bytes, the static and dynamic block
compile failures in `test-negative-static-block`, real
insert/edit/undo/redo/save/reload, public frontend markup, and an old-content
migration with no recovery prompt:

```sh
bash packages/gutenberg/scripts/test-static-block.sh
```

Use `--skip-wordpress` for the compiler and native package proof without the
containerized WordPress editor.

### What a save view may do

WordPress stores the markup that a static block's `save` returns. When it
loads a post, it runs `save` again with the stored attributes and compares
the result with the stored markup; if they differ, the editor reports the
block as invalid. Gutenberg therefore documents `save` as a function of its
attributes only. Haxe has no effect system, so the compiler reads the code
after typing and refuses a save view that does more than read its props and
build markup (`WPX6122`).

A deprecation's `migrate` and `isEligible` follow the same rules (`WPX6123`).
The input of `migrate` is the old attributes, and that of `isEligible` the
attributes of the block comment ([below](#when-a-deprecation-is-eligible)).
WordPress runs them again when it loads the stored block again, so each must
return the same result for the same input.

The check reads the current save view, the save view, `migrate` and
`isEligible` of each deprecation, and every function that they can run:

- the functions they call and the components they render;
- the functions they pass as values, such as a `sort` comparator;
- the constructors of the objects they make with `new`, and the
  initializers of those objects' fields, which Haxe moves into the
  constructor;
- the initializers of the `static final` fields they read;
- the overrides of the methods they call on an instance, also an override
  that JavaScript reaches by its `@:native` name, and, for a value seen
  through a structure type, the method of the class that made it;
- `hasNext` and `next` of a `for` loop over a class;
- `toString` of an object that they join to a string or pass to
  `Std.string`.

Property accessors (`get_` and `set_`), `@:op` operators, `@:from` and `@:to`
conversions and `using` extensions are calls in the typed code, and inline
functions and macros are already expanded there, so the check reads them as
they run. The builder types a save view once and registers that typed code,
so a macro in a save view written in place cannot expand one way for the
check and another way for the browser.

That code may:

- read its props (for `migrate`, the old attributes; for `isEligible`, the
  attributes of the block comment), its arguments and its locals;
- read `static final` fields and inline constants whose type cannot change:
  `String`, `Int`, `Float`, `Bool`, enums, `haxe.ds.ReadOnlyArray`, and
  structures and classes whose fields are all `final` and of such types;
- write its locals, and the objects that it made during the call: array and
  object literals, `new`, the copies that `copy`, `slice`, `map`, `filter`,
  `concat` and `split` return, and what a project function returns when it
  always returns one of these; a function that the call passes such an
  object may write it too;
- write a field directly through an index, as in `rows[i].label = text`,
  when a local comprehension creates each record, for example
  `final rows = [for (name in names) {label: name}];`. Only read the array's
  length and index its elements. Passing the array to a helper, giving it
  another name or replacing an element prevents this check from proving
  which record is being changed. A field may still hold a shared value,
  such as an attribute array, so changing that value requires its own check.
- map a registered `Array<String>` directly in a save view or migration.
  For example, `Lambda.map(props.attributes.tags, tag -> tag.toUpperCase())`
  makes a new array and leaves the saved tags alone. The
  [recipe tags example](test/save-effects-fixture/src/recipes/RecipeTags.hx)
  also maps `old.previous` during migration. The compiler checks the
  inlined loop and its callback. It rejects writes to the original array,
  effects such as `Math.random()` and iterators it cannot trace to the input
  array. WordPress checks the array container only, so the block still needs
  to store strings in it.
- keep track of which strings you have seen with
  `final seen = new Map<String, Bool>()`. The
  [recipe index](test/save-effects-fixture/src/recipes/RecipeTags.hx)
  checks `seen.exists(tag)`, records each new tag with `seen.set(tag, true)`
  and appends it to a separate array to preserve the input order. The map
  must stay in the function that made it. Only direct `exists` and `set`
  calls on that local are allowed. Giving it another name, passing it to a
  helper or capturing it in a closure prevents the check from proving this.
- pass a local array to a function literal with one required array parameter
  and call it immediately, as in `((out:Array<String>) -> out.push(tag))(tags)`.
  You can also give it a local name with
  `final append = (out:Array<String>) -> out.push(tag);` and call
  `append(tags)`. Every use of `append` must be a direct call in that
  function, even when that function is itself a literal. Each array must
  come from the current call, such as a copy of an attribute. Passing an
  attribute itself, assigning it to `out`, or passing `append` to another
  function prevents the write. A local `static var` keeps its value between
  calls, so reading or writing it is also refused;
- read a constructor index when the compiler can identify the Haxe enum,
  including a value it stored once in an `EnumValue` local during inlining.
  An extern enum or an `EnumValue` parameter gives too little information.
  The check still examines the code that picks the constructor.
- use `Math.isFinite` and `Math.isNaN` on numeric literals, registered
  `Int` or `Float` attributes and arithmetic on those values. Read the
  field directly, as in `props.attributes.minutes` in a save view or
  `old.minutes` in a migration. For example, after
  `final rate = props.attributes.minutes / props.attributes.servings;`,
  `Math.isNaN(rate)` detects zero divided by zero and
  `Math.isFinite(rate)` tells you whether you can display the rate.
  You can store the number in a local assigned once. An alias of the
  attributes object, an unchecked conversion or a helper parameter
  prevents the check from verifying which number WordPress supplies.
- use `Std.isOfType(props.attributes.servings, Int)` in a save view or
  `Std.isOfType(old.minutes, Int)` in a migration to check that a number
  fits a signed 32-bit integer. For example, WordPress can store
  `2147483648` as an integer, but Haxe on JavaScript returns `false` for
  that value and for `17.5`. Read a registered numeric field directly.
  The check recognizes Haxe 4.3.7’s typed test with the literal `Int`
  token. Testing a local can instead produce raw JavaScript operations
  that the check refuses.
- call the project's Haxe functions that keep to the same rules;
- call these functions of Haxe 4.3.7: the methods of `String`; the methods of
  `Array`, where the ones that change the array (`push`, `pop`, `shift`,
  `unshift`, `sort`, `reverse`, `splice`, `insert`, `remove`, `resize`) only
  on an array that the call made; `Math.abs`, `ceil`, `floor`, `round`, `min`,
  `max`, `sqrt`, `fceil`, `ffloor`, `fround` and the constants `PI`, `NaN`,
  `POSITIVE_INFINITY` and `NEGATIVE_INFINITY`; `Std.string`, `int` and
  `parseInt`; the functions of `StringTools`, except `urlEncode` and
  `urlDecode`; and `match`, `matched`, `matchedLeft`, `matchedRight`,
  `matchedPos`, `matchSub`, `split` and `replace` of an `EReg` that the call
  made, such as `~/[^a-z]+/g.replace(text, "-")`;
- use HTML elements, its own function components, `BlockProps.save` and
  `InnerBlocksProps.save`.

The error names the expression that does something else, in whichever file
it is, and the calls that lead to it:

```
Format.hx:9: characters 17-21 : WPX6122: The save view `Main.save` calls `Format.label`, which calls `Format.count`, which reads `Format.seen`, whose type `haxe.ds.Map<String, Int>` lets other code change it. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give it a type that cannot change, such as `haxe.ds.ReadOnlyArray<String>` for an array.
```

| The save view, or a function that it runs | Fix |
| --- | --- |
| writes a static field | Keep the value in a block attribute that the edit view sets. |
| writes a variable of the code around a function literal | Declare the variable inside the function. |
| reads a variable of the code around a function literal | Write the save view as a static function, and read the value from `props.attributes`. |
| changes an array that it did not make, such as `props.attributes.tags.sort(...)` | Sort or update a local copy made with `values.copy()`. |
| writes a field of an object it did not make, such as `rows[i].label = text` after `rows = items.copy()` | An array copy shares its objects. Build new records with the fields you need, such as `final rows = [for (item in items) {label: item.label}];`. |
| reads a static `var` | Make it a `static final` of a type that cannot change, or a block attribute. |
| reads a `static final` whose type lets other code change it (`Array`, `Map`, a class with a `var` field, or a class with a subclass that has one) | Give it a type that cannot change, such as `haxe.ds.ReadOnlyArray<String>`. |
| calls or renders a function that a static field holds, which may keep state between saves | Call a static function by name. |
| calls `Math.random` | Choose the value in the edit view and keep it in a block attribute. |
| reads `Date`: the clock or the time zone | Store the date in a block attribute from the edit view. |
| calls `Math.pow`, `exp`, `log` or a trigonometric function, whose results browsers may round differently | Compute the value in the edit view and keep it in a block attribute. |
| calls a React hook | Call hooks in the edit view; a save view only reads `props.attributes`. |
| calls `BlockProps.edit` or `InnerBlocksProps.edit` | Use `BlockProps.save` or `InnerBlocksProps.save`. |
| uses a data store | Read the store in the edit view and keep the value in a block attribute. |
| translates its text (in a `WordPress.plugin` build, a translation in the save view itself, or in a static field it reads, is `WPHX7864`) | Make the text the default of a block attribute, and print that attribute in the save view. |
| calls `trace` | Remove the `trace` call. |
| calls an extern, also one with `@:native` | Call it in the edit view and keep the result in a block attribute. |
| is itself an extern function | Write the save view as a Haxe function. |
| uses `js.Browser` or `js.Syntax`, also through a function that Haxe writes as JavaScript text, such as `Std.parseFloat` | Do it in the edit view, and keep the result in a block attribute. |
| calls a `dynamic` function | Remove `dynamic` from the function. |
| calls a method through an interface | Call the method on a class type. |
| uses a class as a value, as reflection (`Type`, `Reflect`) does | Call the class's functions by name. |
| uses a value whose type the compiler does not know (`Dynamic`, `haxe.DynamicAccess`) | Give the value a type. |
| uses `haxe.extern.EitherType` when the two alternatives do not both reduce directly to strings, numbers or booleans | Use a concrete type or handle the cases of an enum with a `switch`. |
| converts a value without a check (`cast`) to a class that it is not | Remove the conversion, and use a value of the type. |
| catches an exception, whose message and moment differ between browsers | Check the value before using it, instead of catching the error. |
| calls a function held in a value that it did not make, such as a callback prop | Call a named function instead. |
| calls `Lambda.has(tags, "vegan")` on an `Array<String>` | Use `tags.contains("vegan")` to match an exact string. WordPress checks that the attribute is an array but can preserve non-string items. The JavaScript emitted for `Lambda.has` can convert these items to text during comparison. |
| loops over an iterator type, such as `Iterator<T>`, a type parameter or a `Map` | Loop over an `Array`. |
| turns into text, also with `Array.join`, a structure, a type parameter or an object without `toString` | Build the text from its fields. |
| turns an enum value into text | Write a `switch` that gives the text of each constructor. |
| renders an editor component, such as `<PlainText>` | Use HTML elements and your own components in a save view. |
| is not a static function or a function written in place | Pass a static function by name, as `save: Views.save`. |

For example, Haxe lets a value of type `EitherType<String, Stamp>` pass
directly to a parameter of type `String`. If the value is a `Stamp`, even
`"" + value` inside the helper can run `Stamp.toString()` on each save.
Assigning the same value to a `String` local also hides the object.
The check therefore rejects the use of the union while its type is still
visible, even if one particular call would only pass a string.

For `migrate` and `isEligible`, the error is `WPX6123` and names the
migration or the `isEligible` function and its deprecation, as in
``The migration `Notes.migrate` of deprecation 0.9.0 calls `Math.random`.``;
where the table says to keep a value in a block attribute from the edit view,
the fix is to compute the result from the input only.

What the check covers, and what it does not:

- **Checked at compile time:** the compiler refuses a save view, `migrate`
  or `isEligible` that, through any function it runs, writes state that
  outlives the call or reads a value that can differ between runs, except
  through the functions listed above.
- **A gap is a bug:** a save view, `migrate` or `isEligible` that the check
  admits but that has an effect is a bug in the check; report it.
- **Not checked:** that a save view ends (a loop that never stops is not
  refused); that it does not throw, which WordPress reports as an invalid
  block; what the listed functions, React and `useBlockProps.save` do beyond
  their specification; and that code elsewhere does not change a value that
  a save view reads through an unchecked conversion (`cast`), `untyped` code
  or reflection, which this repository's rules forbid, or replace a module of
  the Haxe standard library on its class path. A block that other code
  registers, such as with an extern of `registerBlockType`, is not checked;
  the registration that `StaticBlock.register` writes is private, so other
  code needs `@:privateAccess` to call it, which skips the check. Nor what
  `Std.string` writes for an object whose `toString` returns
  `"[object Object]"`: Haxe's JavaScript runtime then writes its fields.
- **Separate claims.** `EditProps` and `SaveProps` keep the editor setter out
  of save code. The SDK-061 gate replays the native bytes of its fixture. The
  effect check covers the code of every save view, `migrate` and
  `isEligible` in the compile. Block transforms are not checked.

`test-negative-static-block/save_effect_*` holds one refused save view for
each row, and `migrate_effect_*` and `eligible_effect_*` refused migrations
and `isEligible` functions, each pinned to its position and message by
`test-static-block.sh`. The
recipe card of [`test/save-effects-fixture`](test/save-effects-fixture/src/recipes/RecipeViews.hx)
is a save view in ordinary typed Haxe that the check admits: components,
helpers, an abstract with an operator and a conversion, an enum, a class with
a getter and `toString`, a custom iterator, `using`, a regular expression,
and array and string code on copies. Its deprecation 1.0.0 stored the tags
as one string; its `migrate` splits them with a helper. The same gate serializes the card with WordPress's own
`@wordpress/blocks`, twice in each of two separate builds, requires
WordPress's validation to accept the result, migrates the 1.0.0 bytes, and
compares the bytes with
[`test/expected/save-effects.json`](test/expected/save-effects.json), written
by hand from the source. Without `--skip-wordpress`, the gate also opens the
callout's 0.9.0 bytes in the WordPress 7.0 editor, whose `migrate` the check
reads: the editor must migrate them with no invalid-block warning, and save
the current bytes.

### When a deprecation is eligible

WordPress tries a block's deprecations when the stored markup is not what the
current save view writes. When the markup did not change, only the block's
attributes did, WordPress finds the old block valid and does not migrate it,
unless the deprecation's `isEligible` returns true. Most deprecations
therefore need no `isEligible`.

WordPress calls `isEligible` with the attributes of the block comment as they
are stored, not with the old attributes that `migrate` gets: unchecked,
without defaults, and without the attributes read from the block's HTML. It
asks about current blocks too. In JavaScript, or typed as the old attributes,
`old.pinned.toLowerCase()` throws on a current block that stores `pinned` as
`true`, and a test of an attribute read from the HTML gives every block the
same answer. The parameter's type is therefore `CommentAttributes<Old>`:

```haxe
// 1.0.0 stored `pinned` as the text "yes"; the current form stores a Bool.
public static function isEligible(comment:CommentAttributes<OldRecipeNote>):Bool {
	return comment.pinned.toLowerCase() == "yes";
}
```

`comment.pinned` has the type of `OldRecipeNote.pinned`. It is the stored
value when that value has the type, and the attribute's default otherwise, so
a read does not throw. An `Int` must be a whole number within 32 bits, an enum
value one of its `@:wpValue` strings, and every item of an array of the item
type. An array is a copy, so `isEligible` may sort it. The compiler refuses:

- an `isEligible` that does not take `CommentAttributes` of the deprecation's
  own class or does not return `Bool` (`WPX6117`);
- a read of an attribute that WordPress does not save in the block comment,
  because it is read from the HTML (`@:wpSource`) or local (`@:wpRole`), and a
  read of a name that the class does not declare (`WPX6124`).

Three things are not covered. An `isEligible` that answers true for a current
block compiles; WordPress then runs `migrate` on that block if the old save
view also writes its markup. A read does not tell an attribute that is missing
from one that holds its default or a value of another type, and it cannot read
an attribute that only the current class declares. WordPress's further
arguments, the inner blocks and the parsed block, are not available.

`test-static-block.sh` pins each refusal
(`test-negative-static-block/eligible_*`). It parses two current recipe notes
and one 1.0.0 note
([`NoteViews.hx`](test/save-effects-fixture/src/recipes/NoteViews.hx)) with
`@wordpress/blocks` 15.13.0, and requires that WordPress passes `isEligible`
the stored comments, that the answers are false, false and true, and that only
the 1.0.0 note is migrated. It also reads one attribute of each type from
comments with stored, missing and wrong values, against the hand-written
[`comment-attributes.json`](test/expected/comment-attributes.json). No
`isEligible` runs in the WordPress editor test.

### Inner blocks and block references

A static block holds other blocks with WordPress's `useInnerBlocksProps`.
The edit view spreads `InnerBlocksProps.edit` on the element that holds them,
and the save view spreads `InnerBlocksProps.save` on the same element:

```haxe
public static function edit(props:EditProps<CardList>):BrowserNode {
  return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({className: "card-list"}), {
    template: [Template.block(Card, {title: "First card"}), Template.block(Card, {title: "Second card"})],
    templateLock: Insert,
    orientation: Horizontal
  })} />;
}

public static function save(props:SaveProps<CardList>):BrowserNode {
  return <ul {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list"}))} />;
}
```

The calls compile to `useInnerBlocksProps(useBlockProps({className}), {template,
templateLock, orientation})` and `useInnerBlocksProps.save(...)` unchanged. The
first argument, the view's own props, is read only at compile time: it tells
which block holds the inner blocks, also when a helper of another class makes
the call. The second is the element's props: `BlockProps.edit` or
`BlockProps.save` for the block's own element, or `{className: ...}` for an
element inside it. Browser HXX takes the element's children from the spread,
and an element that also has children of its own is `WPX3231`.

- `template` is an array literal of `Template.block` entries: a block's
  attributes class or a `CoreBlock` value, the attributes it starts with
  (checked as `EditAttributes.set` checks them, `WPX6102`/`WPX6103`), and its
  own entries. An entry becomes WordPress's `[name, attributes]`, with its
  entries third only when it gives some: where a template applies again, an
  empty list removes the blocks that the block holds, and a missing one leaves
  them (`synchronizeBlocksWithTemplate`). A WordPress block takes no
  attributes yet (`WPX6136`).
- `templateLock` is `All`, `Insert`, `ContentOnly`, or `Unlocked`, which writes
  `false` and lifts the lock of the block around it (write `Unlocked`, not
  `false`); leaving it out inherits that lock, as in WordPress.
- `orientation` is `Vertical` or `Horizontal`.

A dynamic block shows inner blocks with `InnerBlocksProps.edit` too, and has
no save view: every dynamic block registers `save` as WordPress's
`InnerBlocks.Content`, as `core/post-template` does. Its comment then holds
its inner blocks and no HTML of its own, and a block without inner blocks
stays the self-closing comment that Gutenberg's default `save` writes.
WordPress renders the inner blocks and gives them to the render function as
`BlockContent`, so a dynamic block whose edit view shows inner blocks needs a
render function that takes one (`WPX6140`, reported by the builds of `wphx
build` and `wphx dev`, not by the editor's own diagnostics). A render function that takes
`BlockContent` while the edit view shows none is valid: the inner blocks may
come from a template, a pattern or stored content.

`parent`, `ancestor` and `allowedBlocks` of a block declaration take block
references too: `allowedBlocks: [Card, Paragraph]`. A class names the block
that `WordPress.plugin` declares with it, also one declared later in the list
(`BlockReferences`); a name such as `Paragraph`, or `CoreBlock.Paragraph`,
names WordPress's own block; `ForeignBlock.named("woocommerce/product-image")`
names a block of another plugin. None needs an import in `Site.hx`. `CoreBlock`
has one value for each block that WordPress 7.0 registers, from
[`profile/wp70-release.core-blocks.json`](src/wordpress/hx/gutenberg/profile/wp70-release.core-blocks.json),
which lists each `block.json` below `src/wp-includes/blocks` at the 7.0 tag
with its Git blob. `block.json` gets the block names, and the inserter reads
them from there (`canInsertBlockTypeUnmemoized` in the block editor's store),
so the edit view passes no `allowedBlocks` to `useInnerBlocksProps`.
`allowedBlocks: []` is valid and differs from leaving it out: WordPress then
admits only the blocks whose `parent` names the container. A foreign name is
checked for its form only (`namespace/name`, not `core/`, and not a block that
the plugin declares, though another block in its namespace is valid); whether
that plugin is installed is known only on the site.

The compile errors, each at the reference, the call or the template entry:

| Code | Mistake |
| --- | --- |
| `WPX6130` | The profile's core block list is missing or does not match WordPress 7.0. |
| `WPX6131` | A block named by string (the fix for another plugin's block is `ForeignBlock.named`), by a cast, by a `CoreBlock` whose value is not a constant (a `static final` is) or is not a block that WordPress registers, or by something that is neither a block's attributes class nor a `CoreBlock` value. |
| `WPX6132` | A class that is not the attributes class of a block of `WordPress.plugin`, or that two blocks share. |
| `WPX6133` | A bare name, such as `Quote`, that is both a `CoreBlock` value and the class name of a block of the plugin; write `CoreBlock.Quote` or the class with its package. A class that is not a block does not count. |
| `WPX6134` | `parent`, `ancestor` or `allowedBlocks` that is not an array literal or names a block twice, or a `parent` or `ancestor` that is empty. |
| `WPX6135` | `InnerBlocksProps.edit` or `.save` with props of no one block (a type parameter), with options that are not an object literal, or with an option other than the three; `allowedBlocks` belongs in the declaration. |
| `WPX6136` | `Template.block` outside a template, with attributes for a WordPress block, or a template that is not an array literal of `Template.block` entries. |
| `WPX6137` | A block that sets `allowedBlocks`, that another block names in `parent` or `ancestor`, or that a template gives blocks of its own, but whose edit view never calls `InnerBlocksProps.edit`: the editor would place nothing in it. |
| `WPX6138` | A block whose edit view shows inner blocks that no save view writes: saving the post would drop them. A deprecation's save view does not count, unless it is the current save view too, as when only the attributes changed. |
| `WPX6139` | A template entry that the editor would not let an author insert where the template puts it: the container's `allowedBlocks` or the entry's `parent` is set, and neither admits the entry there (the list does not name the entry, the `parent` does not name the container; an empty list admits only by the `parent`). WordPress does not check templates; WordPressHx does. `ancestor` is not checked here, because the blocks around the template's block are not known. |
| `WPX6140` | A dynamic block whose edit view shows inner blocks, while its render function takes no `BlockContent`: the page would never show them. The editor compile sees the markup package without types, so the builds of `wphx build` and `wphx dev` tell it which render functions take none; an editor's request does not know, and reports nothing. |
| `WPX6141` | `InnerBlocksProps.edit` with the props of a class that is not one block's attributes class: no block's, or two blocks'. |
| `WPX6142` | `ForeignBlock.named` without one string literal, with a name that is not `namespace/name` in lowercase, with a `core/` name or the name of a block that the plugin declares (write the `CoreBlock` value or the class), in a template, or outside `parent`, `ancestor` and `allowedBlocks`. |
| `WPX6143` | An internal error of WordPressHx: a template resolved before `WordPress.plugin` declared the plugin's blocks outside an IDE request, or a malformed `-D wordpress_hx_render_without_block_content`. Report it. |

`WPX6137` to `WPX6141` run after typing, when every view and helper has been
typed. A view that an editor's request types before the entry point names a
plugin block before `WordPress.plugin` has declared the blocks; such a template
entry is resolved after typing too, so the editor gets no false error.
A template holds only the plugin's own blocks and WordPress's, and without
`WordPress.plugin` a reference names only WordPress's blocks or another
plugin's. The template check reads the plugin's own lists, not those
of WordPress's blocks. WordPress's insertion rule is `ancestor` met, and then the container's
`allowedBlocks` names the block, or the block's `parent` names the container,
or neither list is set; so a block's `parent` is enough, and a container's
`allowedBlocks` that leaves out a child whose `parent` names it is not an
error.

### Layout and spacing supports

`supports.layout` and `supports.spacing` of a block declaration are typed
against the pinned `block.json` schema (`schemas/json/block.json` at
Gutenberg a2a354cf) and the layouts of `packages/block-editor/src/layouts`
(`BlockSupports`). The values are names of `LayoutType`, `Justification`,
`Orientation`, `FlexWrap`, `VerticalAlignment` and `SpacingSide`, written
alone or with the abstract's name; they are read without typing, so
`WordPress.plugin` needs no import.

```haxe
supports: {
  layout: {type: Flex, flexWrap: NoWrap, justifyContent: Center, allowOrientation: false},
  spacing: {padding: [Top, Bottom], margin: [Vertical], blockGap: true}
}
```

`block.json` gets `"layout": {"default": {"type": "flex", "flexWrap": "nowrap",
"justifyContent": "center"}, "allowOrientation": false}`: the type and its
properties under `default`, and the `allow` settings beside it. They are the
layout a new block starts with. An author can change them in the Layout panel
unless an `allow` setting, or `allowEditing: false`, hides that control.
`layout: true`
is the flow layout. Each layout type reads its own properties: flex reads
`justifyContent` (`Left`, `Center`, `Right`, and `SpaceBetween` when
horizontal or `Stretch` when vertical), `orientation`, `flexWrap` and
`verticalAlignment` (`Top`, `Center`, `Bottom`, and `Stretch` when horizontal
or `SpaceBetween` when vertical); constrained reads `justifyContent` (`Left`,
`Center`, `Right`), `contentSize` and `wideSize`; grid reads
`minimumColumnWidth` and `columnCount`. Of the `allow` settings, flex reads
`allowOrientation`, `allowWrap`, `allowVerticalAlignment`,
`allowJustification` and `allowSizingOnChildren`; constrained reads
`allowJustification`, `allowCustomContentAndWideSize` and `allowInheriting`;
grid reads `allowSizingOnChildren`; flow reads `allowInheriting`; every type
reads `allowSwitching` and `allowEditing`. A setting for another type is
valid only when an author can switch to it: with `allowSwitching: true`, or
from flow to constrained through the "Inner blocks use content width"
toggle, unless `allowInheriting: false` hides it.

| Code | Mistake |
| --- | --- |
| `WPX6029` | One of the mistakes listed below the table. |
| `WPX6144` | A block with `layout` whose edit view shows no inner blocks: the layout has no blocks to lay out. |
| `WPX6145` | A dynamic block with `layout`: WordPress puts its layout classes on the first element of the render output, which WordPressHx does not check yet. |
| `WPX6146` | A block with `layout` whose save view writes the inner blocks in an element that WordPress would not find: one without a class, one whose class the block's own `wp-block-<namespace>-<name>` class contains, or one whose props the compiler cannot read in the call. WordPress gives the layout classes to the first element of the block whose class contains the class of the last element with a class before the inner blocks (`wp_render_layout_support_flag`); the block's own element (`BlockProps.save`) always gets them. The check does not see other classes that WordPress compares (another class on the block's own element, an element before the inner blocks, a class an author adds), so give the inner element a class prefixed with the block's name, such as `gallery__items`. Save views of deprecations are not checked; if posts already store the block, keep the old save view in `deprecations`, since a class added to the element changes the saved markup. |

`WPX6029` for `layout`:

- a property without `type`, or of another layout type;
- a justification or vertical alignment that the layout does not offer for its
  orientation;
- a size that is not a CSS length: a number with a unit, or one balanced
  `var()`, `calc()`, `min()`, `max()` or `clamp()`;
- a column count that is not a whole number from 1;
- an `allow` setting that the layout type does not read and an author cannot
  switch to (with `allowSwitching: true`, or from flow to constrained through
  the content width toggle unless `allowInheriting: false`);
- `"default"` written as in `block.json`, an unknown name or key, a key
  written twice, and `layout: {}`.

`WPX6029` for `spacing`: `padding` or `margin` that is empty, repeats a side,
or mixes sides (`Top`, `Right`, `Bottom`, `Left`) with axes (`Vertical`,
`Horizontal`); a key other than `margin`, `padding` and `blockGap`; and
`spacing: {}`. A support that the profile knows but WordPressHx does not type
yet (`shadow`, `background`, `position`, `ariaLabel`, `interactivity`) is `WPX6029` too: "`supports.shadow`
is not typed yet".

In the editor, Gutenberg puts the layout classes on the element that
`useInnerBlocksProps` spreads; on the page, WordPress puts them on the element
that its class identifies.

Limits: the constrained and flow layouts, `blockGap`, and the `allow`
settings other than `allowOrientation` are checked at compile time only. Flow and constrained controls, the content width, and
`blockGap` depend on the theme's `theme.json` (`settings.layout`,
`settings.spacing.blockGap`). A classic theme shows none of them. Flex and
grid work in any theme.

### Block styles

`styles` of a block declaration is `block.json`'s `styles` (`BlockStyles`):
an array literal of `{name, label, isDefault}`, written to `block.json` in the
order written, with `isDefault` only on the default style.

```haxe
styles: [{name: "plain", label: "Plain", isDefault: true}, {name: "framed", label: "Framed"}]
```

The editor's Styles panel lists them by label and adds `is-style-<name>` to
the block's `className` attribute when an author chooses one; the default
style is the one shown as chosen while the block has no `is-style-` class
(`packages/block-editor/src/components/block-styles` at Gutenberg a2a354cf).
`styles` is among the profile's allowed metadata keys, as the pinned
`block.json` schema lists it.

| Code | Mistake |
| --- | --- |
| `WPX6035` | One of the mistakes listed below the table. |

`WPX6035` for `styles`:

- `styles` that is not an array literal (for a stylesheet's path, the fix
  names the `style` option) or is empty;
- `styles` on a block whose `supports.customClassName` is `false`: the
  chosen style would not be saved;
- a style that is not an object literal, has a key other than `name`,
  `label` and `isDefault` (a CSS key's fix names the block's `style`
  stylesheet and the selector `.wp-block-<namespace>-<name>.is-style-<style>`),
  sets a key twice, or lacks a `name` or `label`;
- a `name` or `label` that is not a string literal (WordPress translates
  `block.json` labels itself, so `tr` is not needed), or is single-quoted
  with `$`;
- a blank label, or one with a control character;
- a name with a character other than ASCII letters, digits, `-` and `_`;
- a name that ends with `-`, has `--` before a digit, or starts with
  `default` other than `default` itself: WordPress reads those classes
  differently, so a theme's styles for the style in theme.json would not
  apply;
- `default` on a style that is not the default;
- a name written twice, a second `isDefault: true`, and an `isDefault` that
  is not `true` or `false`.

Limits: a style's CSS goes in the block's `style` stylesheet (`inline_style`
and `style_handle` are not typed); no styles for WordPress's or other
plugins' blocks.

### Block variations

`variations` of a block declaration is `block.json`'s `variations`
(`BlockVariations`): an array literal of `{name, title, description, icon,
attributes, innerBlocks, scope, isActive, isDefault}`, written to
`block.json` in the order written, with `isDefault` only on the default.

```haxe
variations: [
    {name: "note", title: "Note panel", icon: "info", attributes: {tone: "note"},
        innerBlocks: [Template.block(Paragraph)], isActive: ["tone"], isDefault: true},
    {name: "quiet", title: "Quiet panel", attributes: {tone: "quiet"}, scope: [Transform], isActive: ["tone"]}
]
```

Each value in `attributes` is typed against the block's attributes class, as
`EditAttributes.set` types a value, and must be a literal or an inline
constant; an enum attribute takes a constructor, such as `accent: Alert`;
`block.json` gets its `@:wpValue` string. `innerBlocks`
are `Template.block` entries, written as WordPress's `[name, attributes,
inner blocks]` arrays, and checked by the template rules (`WPX6136`,
`WPX6137`, `WPX6139`). `scope` is a list of `VariationScope` values:
`Inserter` (the inserter), `Block` (the variation picker of a block's
placeholder) and `Transform` (the toolbar's block switcher); a variation
without `scope` has `Inserter` and `Block`. The editor reads them as the
pinned Gutenberg (a2a354cf) does: the inserter lists the variations of the
`inserter` scope and leaves out the block when one of them is the default
(`getInserterItems`); the active variation, whose title labels the toolbar's
switcher, is the one whose `isActive` attributes all have the values that its
`attributes` set, the most of them winning (`getActiveBlockVariation`).
`variations` is among the profile's allowed metadata keys, as the pinned
`block.json` schema lists it.

In the module of `WordPress.plugin` (`Site.hx`), write `Template.block`
without an import, as `Paragraph` is written: the server compile also reads
that module and has no Gutenberg types, so importing `Template` there fails
`wphx build` with `Type not found`. Block metadata reads `Template.block` by
how it is written.

| Code | Mistake |
| --- | --- |
| `WPX6036` | One of the mistakes listed below the table. |

`WPX6036` for `variations`:

- `variations` that is not an array literal (`block.json` also takes a PHP
  file's path, which WordPressHx does not) or is empty;
- a variation that is not an object literal, sets a key twice, or lacks a
  `name` or `title`;
- a key other than `name`, `title`, `description`, `icon`, `attributes`,
  `innerBlocks`, `scope`, `isActive` and `isDefault`; `category`,
  `keywords` and `example` are "not typed yet";
- a `name`, `title`, `description` or `icon` that is not a non-empty string
  literal, or is single-quoted with `$`; a blank title or description, or
  one with a control character; an `icon` that is not a Dashicon-style name;
- in `attributes`, and in the attributes of an `innerBlocks` entry of a
  plugin block: an attribute that the block does not have (one that a
  support adds, such as `className`, is named as such), one set twice, a
  value of another type, `null`, a value that is not a literal or an inline
  constant, a value with a type conversion or an untyped block in it, and a
  value that comes out in `block.json` as another type than the attribute's;
- `attributes` that is not an object literal;
- `innerBlocks` on a variation whose `scope` has no `Inserter` (the switcher
  sets only attributes, and the placeholder's picker is not wrapped), and
  `innerBlocks` that differ from a template that the edit view of the block,
  or of a plugin block inside them, locks with `templateLock: All` or
  `ContentOnly` (the editor makes them follow the template; an entry that
  the template writes with an empty list is emptied);
- `scope` that is not an array literal, is empty, names a scope twice,
  names something that is not a `VariationScope`, or is `[Block]` alone
  (a WordPressHx block shows no variation picker, so the variation would be
  offered nowhere);
- `isActive` that is not an array of string literals or is empty; a name in
  it written twice, that is not an attribute of the block, that the
  variation's `attributes` do not set (it would never match), that is an
  array attribute (the editor compares arrays by identity, so it stops
  matching after a reload), or that has the local role (not saved); and two
  variations with the same `isActive` attributes and the same values for
  them (the block toolbar would show only the first as active);
- a name written twice, two defaults without `isActive` whose scopes share
  `Block` or `Transform` (the editor shows the first as active when no
  variation matches, and a variation picker takes the last), and an
  `isDefault` that is not `true` or `false`.

Limits: `isActive` takes attribute names only (no function, no
`"query.postType"` path); a variation sets only the block's own attributes,
not those that supports add, such as `className` or `style`; an
`innerBlocks` entry gives no attributes to WordPress's blocks; no
`category`, `keywords` or `example` (`wordpresshx-sdk-065.16`); no variations
for WordPress's or other plugins' blocks; and no WordPressHx block shows the
`Block` scope's picker yet.

### Block transforms

`transforms` of a static block (`BlockTransforms`) is `{from: [...], to:
[...]}` of `block` transforms between the plugin's own blocks, each
`{block: Card, transform: NoteTransforms.fromCard}`. `block` names the other
block by its attributes class; the function maps the source's attributes
class to the target's (for `from`, the other block's to this one's; for
`to`, this one's to the other's), or an array of the source's to the target's
to merge several selected blocks (`isMultiBlock`). The editor script gets
them in `registerBlockType`'s settings through `StaticBlockRuntime`
(`blockTransform` and `multiBlockTransform`, which call the function and
`createBlock` with the source's inner blocks); `block.json` has no
`transforms`, and a block without them keeps its registration. The editor
reads them as the pinned Gutenberg does (`switchToBlockType` and
`getPossibleBlockTransformations` in `@wordpress/blocks` 15.13.0): `blocks`
names the source of a `from` transform and the target of a `to` transform;
for one selected block the first transform that fits is used, a `to`
transform of the source before a `from` transform of the target, and for
several the first that merges several.

| Code | Mistake |
| --- | --- |
| `WPX6037` | One of the mistakes listed below the table. |

`WPX6037` for `transforms`:

- `block` that names a class that no block of `WordPress.plugin` has, the
  block itself, WordPress's block (typed core attributes are
  `wordpresshx-sdk-065.6`) or another plugin's block;
- a function whose type is not the source's attributes class, or an array
  of it, to the target's;
- a transform from a block with a rich-text attribute (the editor holds it
  as a `RichTextData` value, not the declared `String`);
- a function that returns `Null<Target>`;
- a transform from a block that holds inner blocks into one whose edit view
  shows none or locks its template with `All` or `ContentOnly`, unless the
  transform takes one block whose own edit view locks a template that fits
  the target's (checked after typing, with the edit views: `wphx build` and
  `wphx dev` report these; the editor's own diagnostics do not);
- a transform into a block with `supports: {inserter: false}` from a block
  that holds no inner blocks: the switcher never lists the target
  (`getBlockTransformItems`), and pasting into it uses only the inner blocks
  that a transform gives (`useClipboardHandler`); checked after typing too;
- a transform that the editor never uses: after a transform that always
  fits first, by the order above;
- `transforms` on a dynamic block;
- `transforms` that is not an object literal or is empty, a key other than
  `from` and `to` (`ungroup` is "not typed yet"), a `from` or `to` that is
  not an array literal or is empty, a transform that is not an object
  literal, sets a key twice, lacks `block` or `transform`, or writes
  `type`, `isMultiBlock`, `blocks`, `isMatch` or `priority`.

Limits: only `block` transforms between the plugin's blocks (no `raw`,
`shortcode`, `prefix`, `enter`, `files` or `ungroup`, no `isMatch`,
`priority` or wildcard `*`); no WordPress or other plugins' blocks; no
transforms declared on a dynamic block; no rich-text source
(`wordpresshx-sdk-065.20`); the function makes the target's attributes
only, and the target gets the source's inner blocks as they are, without a
check of its `allowedBlocks`.

## Typed editor plugins and SlotFill

SDK-063 adds a Haxe-only editor extension on the same exact WordPress 7.0
profile. Plugin, sidebar, and post-type identities are distinct branded types;
valid literals are checked during compilation and runtime input has explicit
parsers. The public surface wraps native `registerPlugin`, `unregisterPlugin`,
`useSelect`, `PluginSidebar`, `PluginSidebarMoreMenuItem`, `PanelBody`, and
`ToggleControl` APIs. WordPress still owns the registry, editor store, SlotFill
runtime, components, and focus model.

A wphx plugin declares a sidebar in one line,
`Editor.sidebar(Runway.render, {title: "Todo Studio readiness", postTypes: ["post"]})`
(see [`examples/editor-sidebar`](../../examples/editor-sidebar/README.md)),
and `wphx build` replays it as a call to `EditorSidebar.register` in this
package, which renders the Options-menu entry and the `PluginSidebar` around
the view, as its own component, for the listed post types. Without wphx, the
same surface is ordinary Haxe/HXX, as in the raw-SDK fixture
`test/editor-plugin-fixture`:

```haxe
private static final pluginName =
  PluginName.literal("wordpresshx-todo-readiness");
private static final sidebarName = SidebarName.literal("todo-readiness");

private static function render():ReactNode {
  return <if {CurrentPost.isType(PostTypeName.literal("post"))}>
    <Main.ReadinessSidebar/>
  <else><></></if>;
}

private static function ReadinessSidebar():ReactNode {
  final required = useState(false);
  final menuItem:ReactNode =
    <PluginSidebarMoreMenuItem target={sidebarName}>
      Todo Studio readiness
    </PluginSidebarMoreMenuItem>;
  final sidebar:ReactNode =
    <PluginSidebar name={sidebarName} title="Todo Studio readiness">
      <PanelBody title="Before this ships">
        <ToggleControl
          label="Require editorial review"
          checked={required.value}
          onChange={next -> required.set(next)}
        />
      </PanelBody>
    </PluginSidebar>;
  return [menuItem, sidebar];
}
```

The Array at the root is React's typed sibling-node form. Haxe 4's inline
markup lexer cannot use a fragment literal as the outermost expression;
nested `<>...</>` fragments remain supported. There is no authored JS/TS
registration file, browser HXX parser, private Gutenberg import, or recreated
SlotFill implementation.

`bash packages/gutenberg/scripts/test-editor-plugin.sh` checks this surface on
that fixture without WordPress: formatting and the weak-type scan, two
identical Genes compiles, the negative fixtures, strict TypeScript, and two
official bundles. The plugin built from the example with `wphx build` is
installed and used in WordPress 7.0 and Chromium by
`bash scripts/examples/test-editor-examples.sh` (keyboard opening through the
`menuitemcheckbox` SlotFill, bounded keyboard focus entry, keyboard and mouse
state changes, focus-preserving close through the pinned toolbar control, zero
serious/critical axe findings, post-only visibility, public unregister
behavior, a German title, and zero console/page errors).

### Panels that edit typed post meta

`PostMetaPanel.register` renders a `PluginDocumentSettingPanel` of the
editor's Document settings for one post type, with a `TextControl`, a number
`TextControl`, a `SelectControl` or a `ToggleControl` per `PostMetaField`, bound to the post's
meta with core-data's `useEntityProp`. It shows only the fields that the
plugin's PHP names as writable for the opened post in the editor settings,
read with the `core/editor` selector `getEditorSettings`, and nothing when
the user may write none. Each edit passes the whole meta record, which Redo
replays as it is, and leaves out a key that the record holds as null: the
REST API reads a stored value that the schema refuses as null and answers a
save of null with 500. For a panel built with `Editor.metaPanel`, generated
controls explain the displayed default when the saved meta in the third
item of `useEntityProp` contains null for that key. The explanation remains
while an unrelated edit omits the value and clears on a replacement.
A number input error takes precedence. If the next input restores the
displayed number in one step, the error clears and the explanation
returns. Each input counts separately. If you clear a default of `12`
and type `1` then `2`, the first digit is already a valid number and
replaces the fallback.
`wphx build` replays `Editor.metaPanel(Task, {title})`
as a call to it, with a record type of the class's meta keys. A panel with
`controls` is `PostMetaPanel.registerWithControls` instead, with a
`PostMetaControl` per field: `Generated` (the panel's own control),
`Omitted` (`Hidden`: no control, while the field still counts for the
null rule above) or `OwnText`, `OwnInt` or `OwnBool` with the plugin's
component, which receives the field's `MetaControl<T>` (`value`, `set` and
`label`) and is rendered as its own component; its `set` writes only a value
of the field's type, so for an `Int` only a whole number in 32 bits. A
component for a closed set is wrapped with `MetaChoice.control`, which gives it
the constants instead of their words. A panel
without `controls` keeps the first call.

When calling either registration macro directly, use an anonymous record
of optional fields for the meta, for example `typedef Ticket = { final ?due:String; }`.
An edit copies a partial record into a plain object. It can leave fields out
and cannot carry class methods. The compiler reports `WPX6306` at the field
list for a class, an abstract or a record with required fields. Decode the
plugin setting with `PostMetaAccess.decode` in the access callback.
If you need to pass registration as a function, wrap the call in a closure
so Haxe can check the concrete record at the call site. `Editor.metaPanel`
already supplies the record and decoder. For the same explanation on
generated controls, pass a translated string as the optional sixth
argument (`fallbackHelp`) to either macro. Direct calls that omit it
display no explanation.

The editor-plugin catalog admits these from the exact WordPress 7.0 sources, with
their npm provenance: `PluginDocumentSettingPanel` (`@wordpress/editor`
14.40.0), `TextControl` and `SelectControl` (`@wordpress/components` 32.2.0,
which require `__next40pxDefaultSize`: WordPress 7.0 logs a deprecation without it),
`useEntityProp` (`@wordpress/core-data` 7.40.0, the script handle
`wp-core-data`), and `getEditorSettings`. `scripts/test-editor-plugin.sh`
checks a `TextControl` without its size, with a wrong value or an unknown
prop, a `SelectControl` without its options or with one that has no label, and a panel without a title, each refused at its line.

The editor overlay is selected explicitly with
`-D wordpress_hx_browser_hxx_catalog=editor-plugin`. It composes with the
unchanged SDK-032 base catalog, so adding this vertical does not rewrite or
invalidate the earlier browser-HXX receipt. The define takes a comma-separated
list of catalogs, merged in order; `wphx build` selects every catalog of the
profile (`data-store,editor-plugin,static-block`). Several catalogs may admit
the same component, as `editor-plugin` and `data-store` both admit
`PanelBody`, `PluginDocumentSettingPanel`, `PluginSidebar`,
`PluginSidebarMoreMenuItem`, `SelectControl` and `TextControl`, and those two and
`static-block` all admit `ToggleControl`, only with
identical entries (Haxe type, props type, children rule, request and export);
otherwise the compile fails with `WPX3202` naming both catalogs, and an
unknown catalog fails with `WPX3201`. `scripts/test-hxx.sh` compiles
`test/catalog-fixture` with every catalog and checks both failures.

## Compile-time-validated WordPress data stores

SDK-064 builds on the editor surface with a typed facade over native
`@wordpress/data`. The application declares one state type, one closed action
type, an initial value, and a pure reducer. `DataStore.define` validates their
relationship during Haxe compilation and returns a branded native store
descriptor:

```haxe
private static final key =
  StoreKey.literal("wordpresshx/todo-studio-lab");

private static final store:TypedDataStore<TodoState, TodoAction> =
  DataStore.define(key, TodoDomain.initial(), TodoDomain.reduce);
```

Invalid namespaced keys, reducers that return another state, actions without a
string-compatible `type` discriminator, and dispatches from the wrong action
domain fail at the Haxe source position. Runtime validation remains appropriate
for values that can only be known from the installed site or current request;
it is not used as a substitute for a statically knowable store contract.

The first public facade deliberately keeps a narrow, precise shape:

- `DataStores.register` installs the descriptor in WordPress' registry;
- `snapshot` and `useSnapshot` return the exact state type;
- `send` and `useSender` accept only the exact action type; and
- `subscribe` keeps the native WordPress subscription lifecycle.

Applications layer meaningful command and selector names over those primitives
in ordinary Haxe. WordPress remains runtime owner of Redux registration,
dispatch, selection, subscriptions, and React updates; WordPressHx adds the
compile-time contract and Haxe/HXX authoring surface.

A wphx plugin registers a store with `Editor.store(TodoStore.store)` in
`WordPress.plugin({editor: [...]})`, as
[`examples/todo-data-store-lab`](../../examples/todo-data-store-lab/README.md),
the beginner-oriented walkthrough, does; `wphx build` replays it as
`DataStores.register`.

```sh
bash packages/gutenberg/scripts/test-data-store.sh
```

checks this surface without WordPress on the raw-SDK fixture
`test/data-store-fixture` (`src/` and its reducer unit test in `test/`):
formatting and the weak-type scan, two identical Genes compiles, two runs of
the unit test, the negative fixtures, strict TypeScript, and two official
bundles. The example's plugin, built with `wphx build`, is installed and used
in WordPress 7.0 and Chromium by `bash scripts/examples/test-editor-examples.sh`.
