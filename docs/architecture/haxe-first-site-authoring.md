# Haxe-first site authoring

- Status: accepted product direction; site foundation, native plugin bootstrap, and a classic theme (`WordPress.theme`: templates for seven hierarchy slots with pagination, post classes, page links and comments, header, footer, metadata) implemented
- Product owner clarification: 2026-07-17
- Tracking: `wordpresshx-hy6`
- Implements later through: `SDK-045`, `SDK-081`, `SDK-083`, `SDK-084`,
  `SDK-110`, `SDK-111`, and the `SDK-112` through `SDK-123` reference suite
- Does not claim: full theme/site production, block themes, public package installation, or production compatibility

## Outcome

WordPressHx must let a developer maintain a complete WordPress site through Haxe and HXX without requiring handwritten PHP, JavaScript/TypeScript, WordPress JSON metadata, or CSS configuration. Static assets such as images and fonts remain ordinary assets. Native source files remain visible build artifacts and optional interoperability surfaces, but they are not mandatory maintained inputs.

This is the application/site-level alternative to the full WordPressHx port. It aims for the same or similar Haxe-first authoring and refactoring experience over code the project owns while vanilla WordPress and Gutenberg remain the runtime. It does not replace WordPress Core, link a new distribution, or claim Core implementation ownership.

## Authoring contract

The greenfield happy path has one maintained authority:

```text
typed Haxe declarations + Haxe behavior + HXX markup + static assets
```

The CLI and build system derive every native projection required by WordPress and its normal tools:

```text
PHP / HTML / TS / TSX / JS / JSON / CSS / POT / asset metadata / ZIPs
```

Generated projections are manifest-owned, deterministic, staged atomically, and rejected when manually changed. A developer may inspect and debug them, but regeneration never requires copying a fix back into PHP or JavaScript. Source correlation maps generated failures to the originating Haxe span.

Existing projects use the same architecture incrementally. They may keep native implementations authoritative behind typed contracts, introduce one Haxe-owned module, or progress to the complete Haxe-only authoring surface without adopting the full port.

The full-port repository remains useful as bounded prior evidence, not as an SDK dependency. Its typed admin/theme markup pilots already demonstrate typed domain inputs, explicit escaped-value ownership, deterministic WordPress-compatible bytes, file-segment manifests, caller-scope boundaries, and narrow oracle claims. WordPressHx may adapt those concepts and later oracle fixtures with exact per-file provenance. It does not copy the port's Core linker or replacement model, inherit its parity claims, or treat its hand-built markup AST as the SDK's inline-HXX implementation. Receipt `SDK-080-HXX-PARSER-PROTOTYPE` records the first such review.

## Conventional project tree

The exact package and API names remain subject to ADR-003 and ADR-016. The intended user-facing shape is:

```text
acme-site/
├── src/acme/site/
│   ├── Site.hx                    # solution identity, profile, and modules
│   ├── shared/
│   │   ├── Models.hx              # portable DTOs and enums
│   │   ├── Validation.hx          # portable validation rules
│   │   └── Contracts.hx           # server/browser codecs and references
│   ├── content/
│   │   ├── PostTypes.hx
│   │   ├── Taxonomies.hx
│   │   ├── Fields.hx
│   │   └── TestSeed.hx            # optional local/test content seed
│   ├── plugin/
│   │   ├── CorePlugin.hx
│   │   ├── Hooks.hx
│   │   ├── RestApi.hx
│   │   ├── Admin.hx
│   │   └── Upgrades.hx
│   ├── theme/
│   │   ├── Theme.hx               # identity, supports, menus, assets
│   │   ├── Design.hx              # theme.json, tokens, generated styles
│   │   ├── templates/
│   │   │   ├── Index.hx
│   │   │   ├── FrontPage.hx
│   │   │   ├── Single.hx
│   │   │   └── NotFound.hx
│   │   ├── parts/
│   │   │   ├── Header.hx
│   │   │   └── Footer.hx
│   │   └── patterns/
│   │       └── Hero.hx
│   ├── blocks/
│   │   └── hero/
│   │       ├── Block.hx            # attributes, supports, registration
│   │       ├── Edit.hx             # browser HXX
│   │       └── Render.hx           # server HXX
│   └── browser/
│       └── Interactivity.hx
├── assets/                          # images, fonts, and other static bytes
├── test/                            # Haxe plus real WordPress/browser tests
├── .wphx/                           # generated locks and CLI projections
├── build/                           # generated native artifact trees
└── dist/
    ├── acme-core.zip
    ├── acme-theme.zip
    └── deployment.json
```

`Site.hx` is the application authority. Tool bootstrap files that must exist before Haxe macro execution are created and maintained by the CLI under a documented generated boundary. The user should not have to maintain a duplicate JSON module graph.

## Illustrative Haxe surface

This example communicates the desired ownership and type shape. It is not a committed API or valid evidence that these symbols exist:

```haxe
class Site {
  public static final definition = WordPress.site({
    id: SiteId.of("acme-site"),
    profile: Wp70Release,
    modules: [
      CorePlugin.definition,
      AcmeTheme.definition,
      HeroBlock.definition
    ]
  });
}
```

A theme definition owns native WordPress concepts instead of hiding them:

```haxe
class AcmeTheme {
  public static final definition = Theme.define({
    slug: ThemeSlug.of("acme"),
    supports: [TitleTag, PostThumbnails, EditorStyles],
    templates: [
      Template.frontPage(FrontPage.render),
      Template.single(Single.render),
      Template.notFound(NotFound.render)
    ],
    design: Design.definition
  });
}
```

ADR-011 selects Haxe 4 inline markup as the primary HXX surface. A typical component keeps typed data, control flow, and markup together without a string-template wrapper:

```haxe
typedef PostCardProps = {
  final post:PostSummary;
}

class PostCard {
  public static function render(props:PostCardProps):ServerNode {
    return <article class={Styles.card}>
      <h2><WpLink href={props.post.url}>{props.post.title}</WpLink></h2>
      <PostExcerpt value={props.post.excerpt} />
    </article>;
  }
}

class FrontPage {
  public static function render(model:FrontPageModel):ServerNode {
    return <main class={Styles.page}>
      <SiteHeader navigation={model.navigation} />
      <section class={Styles.posts} aria-label={Messages.latestPosts}>
        {for (post in model.posts)
          <PostCard post={post} />
        }
      </section>
    </main>;
  }
}
```

The exact API names remain illustrative. The contract is not: component props, children, named slots, attributes, refs, profile capabilities, and embedded expressions are compile-time checked; target-specific return types select server or browser lowering; generated output contains native structure and framework calls rather than a component registry or HXX runtime.

High-density abstractions cover recurring WordPress concepts such as navigation, template parts, loops, pagination, post fields, nonces, admin notices, forms, block wrappers, media, translations, theme parts/patterns, design tokens, and Gutenberg components. Server abstractions extend the generic typed PHP-markup capability in `reflaxe.php`; the WordPress compiler profile maps them to native semantics. Each abstraction must compile to proportionate, recognizable PHP/HTML or Genes TSX. Concise Haxe is not successful if it produces opaque scaffolding.

Escape hatches follow an explicit checked hierarchy: typed facade first, checked existing native template/component, typed external contract, policy-produced trusted fragment, then a waivered unsafe raw target segment. Escape API names reveal the boundary, and the complete Haxe/HXX happy path requires none of them.

## Build and development flow

```text
Site.hx + module declarations + HXX
                  │
                  ▼
       profile-validated semantic plan
          │             │              │
          │             │              └─ metadata/style emitters
          │             │                 theme.json, block.json, CSS,
          │             │                 translations, asset manifests
          │             │
          │             └─ Genes ──────► strict TS/TSX/JS
          │
          └─ PHP compiler/profile ─────► PHP and PHP/HTML templates
                  │
                  ▼
       ownership manifest + source maps
                  │
                  ▼
       ordinary plugin/theme/block ZIPs
                  │
                  ▼
          unmodified WordPress runtime
```

Start with a plugin or a theme. The complete site starter is deferred until
it can package a working site.

```text
wphx new plugin acme-plugin --profile wp70-release
cd acme-plugin
wphx dev
wphx check
wphx test
wphx inspect
wphx package
```

[ADR-016](../adr/016-project-and-cli-configuration.md) accepts these `wphx`
names and makes `dev` the one-command initial-build, effective-input watch,
WordPress/Next service, readiness, and reload loop. Typed service declarations
stay in Haxe; a small generated bootstrap exists only for pre-Haxe discovery.
For a generated plugin, its existing `WordPress.plugin()` declaration also
derives the provider, fresh install and activation, readiness, and development-
only full-page reload adapter. No `Dev.wordpress()` call or user-authored PHP,
JavaScript, Compose, ports, or capability configuration is required.
`Dev.wordpress()` remains the explicit typed service surface for other project
kinds and advanced overrides.
`dev` retains the last complete ownership generation on failure and introduces
no production application kernel or proprietary PHP hot-reload protocol.

The first private behavior surface is typed WordPress hooks. Callbacks stay
beside the plugin definition, and the author writes no PHP, namespace,
adapter, autoloader, or package configuration:

```haxe
final class Site {
    public static final definition = WordPress.plugin({
        hooks: [
            Hook.action(Hooks.init, countInit),
            Hook.filter(Hooks.theTitle, filterTitle),
            Hook.filter(Hooks.theTitle, bracketTitle, Priority.of(5))
        ]
    });

    static var initCalls = 0;

    public static function countInit():Void {
        initCalls++;
    }

    public static function bracketTitle(title:String):String {
        return "[" + title + "]";
    }

    public static function filterTitle(title:String, postId:Int):String {
        return postId > 0 ? title + " · Typed" : title;
    }
}
```

`Hooks` lists reviewed WordPress 7.0 hook contracts: the hook kind, the
ordered arguments WordPress passes, and, for a filter, the filtered value
type. Haxe checks each callback against that contract at compile time and
reports a positioned error for a filter that returns the wrong type or
`Void`, an action that returns a value, too many or mistyped parameters, an
anonymous function, a callback outside the project source roots, a
non-constant priority, or a duplicate registration. The wphx plan reader
checks every registration again against the same contract table, because a
project macro can rewrite the plan file. It also refuses, as `WPHX3301`, a
callback parameter named `this` or after a PHP superglobal such as `_GET`,
which PHP does not accept as a parameter name.
`accepted_args` is the callback's parameter count, so a callback may take a
prefix of the hook arguments. Priorities are signed integers; registrations
with equal priority keep their listed order.

The build derives a stable private prefix, compiles only the reachable PHP
closure, discards the stock front controller, generates an exact package-local
class map, one native static adapter method per callback, and ordinary
`add_action`/`add_filter` calls with `array( PrivateBridge::class, 'method' )`
callables that other plugins can find with `has_filter` and remove with
`remove_filter`. An adapter accepts its arguments loosely and checks them
against the callback's Haxe types, because themes and plugins sometimes call a
hook with fewer arguments or with null. When the arguments do not match, a
filter returns its first argument unchanged and an action does nothing, and
the adapter reports the call through `_doing_it_wrong()` (shown only with
`WP_DEBUG`). Everything is published through the existing ownership
transaction. Omitting `hooks` omits the entire private lane. Hooks outside the
reviewed list, custom and dynamic hooks, typed removal, and lifecycle APIs
remain separate typed surfaces to add only as their runtime boundaries pass
evidence.

The second private behavior surface is typed REST routes. A route is one
endpoint with an HTTP method (`Rest.get`, `Rest.post`, `Rest.put`,
`Rest.patch` or `Rest.delete`), a path template, an explicit permission, and a
named public static handler:

```haxe
final class Site {
    public static final definition = WordPress.plugin({
        routes: [Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show)]
    });
}

typedef Todo = {
    final id:Int;
    final title:String;
    final done:Bool;
}

final class Todos {
    public static function show(id:Int):Null<Todo> {
        return id > 100 ? null : {id: id, title: "Todo " + id, done: false};
    }
}
```

The permission is required, because WordPress 5.5 and later report a route
without a `permission_callback`. `Public` generates WordPress's documented
`__return_true`; `UserCan(capability)` generates one adapter method that calls
`current_user_can()`. `Capability` is a closed enum abstract of reviewed
WordPress 7.0 capabilities that need no object ID, shared with settings pages;
`Capability.custom("<name>")` names another one with a literal in the
capability alphabet. When the check fails, WordPress answers 401 to visitors
and 403 to logged-in users.

Every route of a plugin is in one REST namespace: `restNamespace` in
`WordPress.plugin`, or the plugin slug followed by `/v1`, as WordPress's REST
handbook advises. The namespaces in which WordPress 7.0 registers its own
routes (`wp`, `oembed`, `wp-site-health`, `wp-block-editor`, `wp-abilities`,
and `batch/v1`, read from its `register_rest_route` calls) are refused,
written or derived from the slug; other `wp-` names are allowed, at the risk
that a later release takes one. A route that an earlier route matches
entirely is refused, because WordPress calls the first route that matches;
routes with a raw pattern are not compared. Each `{name}` of the path template reaches the handler parameter of
the same name, typed `Int` or `String`, and every handler parameter before the
settings needs one. The macro writes the WordPress route pattern from the
template: literal text (letters, digits, `/`, `-`, `_`, `.`, `~`, with `.`
escaped), and for each value a named group whose pattern is `\d+` for an
`Int`, `[^/]+` for a `String`, or the PCRE the template gives as
`{name:pattern}`. The plan records that pattern, so the reader and the emitter
see the native route as before. Each value becomes a native `args` schema entry
(`integer` bounded to the Haxe `Int` range, or `string`). WordPress validates
and converts these arguments before the permission and the handler run, and
answers 400 `rest_invalid_param` for a value outside the schema. The adapter
reads each parameter from the matched path only (`get_url_params()`), because
`get_param()` would prefer a query-string value with the same name; it also
rejects a string that is not valid UTF-8. The resulting pattern must stay in a
subset of PCRE in which every named group captures whenever the route matches:
plain, `(?:...)`, and lookaround groups, with no optional or alternated named
group and no `\Q...\E`, `\c` control escapes, comments, inline flags, or
POSIX classes. The build also compiles each route that has a pattern of its
own with PHP's `preg_match`, as `WP_REST_Server::match_request_to_handler`
matches it, and refuses a pattern that PCRE refuses at the route.

The handler returns a record or an `Array`. Inside it a value is a `String`,
an `Int`, a `Bool`, an enum abstract over `String` or `Int`, a record, or an
`Array` of these; the plan records this as a recursive response type
(`PluginResponse`), in which an enum abstract is its underlying value type
and its constants. The adapter compares an enum abstract's value strictly
with each constant and answers 500 for any other value; an enum abstract
that converts `from` its underlying type is refused at compile time.
Enum abstracts are admitted in responses only; hook arguments and path values
stay `String`, `Int`, and `Bool`. The adapter rebuilds the Haxe result as
plain PHP arrays, field by field and item by item, from what the private
runtime returns (an anonymous structure read through `(array)`, and the
runtime's `Array_hx` read through `->arr`), checks every value's PHP type, and
returns it as a `WP_REST_Response`; WordPress sends it as a JSON object or
array. A value that does not match at any depth answers 500. Every array,
the handler's own result included, is read through one private adapter
method, `haxe_items`, which returns the items of an `Array_hx` and null for
any other value; a null `Array` result therefore answers 500 from the
adapter's own check, not from Haxe's error handler. The private compile
checks that each handler returns the answer type the plan records
(`wordpress-hx-private-responses`), with each record's fields in name order,
so the comparison does not depend on how a record lists them. A record keeps
its declaration order in JSON; fields from several files, as in an extended
typedef, are ordered by each file's path inside its class path, never by the
absolute path. A type that contains itself is refused; a generic typedef
applied to other parameters, such as `Box<Box<Int>>`, is not a cycle. A handler that
returns `Null<Record>` may return null, and the adapter then answers 404 with
the error code `wordpresshx_not_found`; the plan records this as the
handler's `nullable` flag, which only a record may have, because an empty
array is already `[]`. Haxe reports a positioned error
for a missing permission, a template value without a handler parameter or a
handler parameter without a value, another parameter type, a template whose
literal text holds a pattern character, a value pattern that names its own
group, a response type with no JSON encoding (a `Float`, a nullable or
optional value inside the answer, an empty record, `Null<Array<T>>`), an
invalid or core namespace, a
capability that is not a constant, or a duplicate route (compared the way
WordPress stores and matches routes, without the names of the groups). The
routes are registered with `register_rest_route()` from one removable
`array( PrivateBridge::class, 'registerRestRoutes' )` callback on the reviewed
`rest_api_init` action contract. The wphx plan reader checks every route again
with the same rules (`RestRules`, in the `wordpresshx.plan` rules module that
the macro also uses) and the same contract table, so a plan that
a project macro damaged cannot produce malformed PHP. The reader cannot see the
source, so it does not stop a macro that deliberately swaps a permission or
two parameters of the same type; project macros already run with full compiler
authority.

A route of another method than `GET` registers only that method: `POST` and
`DELETE` as `WP_REST_Server::CREATABLE` and `DELETABLE`, `PUT` and `PATCH` by
name, since `EDITABLE` would also admit `POST`. The plan records the method
(`PluginRouteMethod`). WordPress stores routes by pattern, keeping the routes
of one pattern together in the place of the first, and calls the first route
whose pattern matches and that serves the request's method; so the duplicate
and unreachable-route checks compare routes with the same method only, in
that order, and refuse a later route that joins an earlier pattern and so
hides a route declared between them. Its handler may take the request's JSON
body in a parameter named `body`, after the path values: a record whose
fields have the shapes of an answer, and whose own fields may be optional.
The plan records it as the handler's `body`, a list of fields with an
`optional` flag (`PluginBodyField`). The adapter decodes the raw body only for a
JSON content type, keeping JSON objects as objects (`json_decode( $body,
false )`) so that a record and an `Array` stay apart, after WordPress has
checked the permission, and answers 400 for anything
but a JSON object, an undeclared field, a missing required field, or a value
of another type at any depth; it builds the decoded record as the private
runtime's own values (`HxAnon` for a record, `Array_hx::wrap` for an
`Array`). The private compile checks the handler's real `body` against the
plan (`wordpress-hx-private-bodies`). WordPress's `rest_cookie_check_errors`
runs a cookie request without the REST nonce as a visitor's, and the
generated permission check reads only `current_user_can()`, so a logged-in
browser's write needs the nonce for every method.

A handler of any method may also take the query string's values in a
parameter named `query`, after the path values and before `body`: a record
of `String`, `Int`, `Bool` and enum abstract fields, each required, optional
(`?name`, read as null) or with a `@:default(value)`. The plan records them
as the handler's `query`, a list of fields with a `presence`
(`PluginQueryField`). The route registers each field as an `args` entry with
its JSON schema type, an enum's constants, and `required` or `default`, so
WordPress itself checks and converts the text of the query string before the
permission check, answers 400 with its own codes, and describes the route in
its REST index. The adapter reads only `get_query_params()`, because
WordPress's required check also accepts a value from the body, applies the
defaults, checks each type again, and builds the record as an `HxAnon`. A
handler without `body` answers 400 for a query name in a JSON or form body,
since WordPress checks that value but the handler would not read it. A
query field may not have the name of a path value or a body field, since
WordPress keeps one schema per name, nor a name that WordPress reads itself
(`rest_route`, names that start with `_`). The private compile checks the
handler's real `query`, defaults included, against the plan
(`wordpress-hx-private-queries`). Lists and `Float` values in the query
string, typed error responses other than 404, `Float` and map values, more
than one REST namespace per plugin, and a generated browser client remain
separate surfaces.

The third private behavior surface is an admin settings page. The author
declares the settings as the fields of one class, and lists the class as a
page; a sanitize method is the only other code, and only where one is needed:

```haxe
@:structInit final class GreetingSettings {
    @:label("Greeting text") public final text = "Hello";
    @:label("Shout the greeting") public final shout = true;
}

final class Site {
    public static final definition = WordPress.plugin({
        settings: [SettingsPage.of(GreetingSettings, {title: "Greeting settings", sanitize: {text: Greeting.cleanText}})]
    });
}

final class Greeting {
    public static function cleanText(value:String):String {
        return value.length > 40 ? value.substr(0, 40) : value;
    }
}
```

Each field is one option: its name is the plugin's option prefix and the field
in snake case (`greeting_settings_text`), its type picks a text field
(`String`) or a checkbox (`Bool`), and its initializer is the default. The page
slug (the plugin slug for the first page), the menu entry, and the
`manage_options` capability are derived. The generated plugin uses the
WordPress Settings API as the Plugin Handbook describes it:
`add_options_page` on `admin_menu`; `register_setting` (with a generated
sanitize callback and the default) on `init`, as core registers its own
settings, so the sanitizer and the default also apply to front-end, cron, and
REST code; and `add_settings_section` and `add_settings_field` on
`admin_init`. The page prints the standard form, so `settings_fields` writes
the settings group and its nonce and WordPress `options.php` checks the
capability and the nonce before it stores anything. The text field's stored
value goes through `esc_attr`; the checkbox prints only a fixed `checked`
attribute. Every setting has the generated sanitize callback: it passes a
value of the setting's type to the typed method, or stores it as it is when
the setting has none; for anything else, such as an array submitted for a text
field, it keeps the stored value and, where WordPress has loaded
`add_settings_error` (admin requests), reports a settings error, as core's
own `sanitize_option` does. WordPress sanitizes twice on an option's first
save (`update_option`, then `add_option`), so a sanitize method must return
the same value when applied to its own result.

Plugin code reads the settings through a parameter of the settings class,
after the values WordPress passes: a hook callback, a route handler, a
dynamic block's render function, or the page's intro. One generated method
per setting reads the option back, with the default for an option never saved
and for a stored value of another PHP type. Code that stock Haxe compiled
receives an instance of the class; code in the markup package, which
reflaxe.php compiles, receives a record (a PHP array). The two lanes never pass
a settings value to each other.

The compiler reports a positioned error for unknown field metadata, a field
without a constant default, a text default outside printable ASCII, a type
other than `String` or `Bool`, a field name that would not read back from its
option, two fields that store one option, an option that WordPress itself
stores (one that `populate_options()` creates in WordPress 7.0, such as
`page_on_front` for plugin `page` and field `onFront`, or one that ends in
`user_roles`, where WordPress keeps the roles after the table prefix, or
another option core writes or builds, such as `sidebars_widgets`,
`widget_<id>`, `theme_mods_<theme>`, or `<taxonomy>_children`), a
settings class with `@:native`, a page slug that collides or is one of
WordPress's own settings groups (`general`, `discussion`, `media`, `reading`,
`writing`, `misc`, `options`, `privacy`: saving the page would save every
core option in the group), a title or label with characters WordPress would
print as markup, a sanitize method of another type or for a field the class
does not have, a callback that takes a settings class the plugin does not
list, and a hook callback or route handler whose name collides with a
generated adapter method. The wphx plan reader checks the same rules again.
The plan cannot record which class field a value comes from in a way the
reader could verify, so every build also runs a plan check: a compile without
output of the configured entry point class, which must declare the plugin,
where `WordPress.plugin` compares the settings it derives with the plan's,
page by page and field by field, including each sanitize method. A plan
rewritten to swap fields, change a default, drop a sanitize method, or remove
a page fails there at the field, the `sanitize` entry, or the page; a plan
that names another file as the declaration fails in the reader. This catches
plan drift, not an adversary: a project macro runs arbitrary code in both
compiles, so a hostile one could hide a rewrite in both.

A page can also print author markup above that form: `intro` names a server
HXX function in the plugin's markup package (`<entry package>.markup`, which
`wphx build` compiles through reflaxe.php). The function takes the page's
settings class and returns `ServerMarkup`; the page method prints it between
the heading and the form. The compiler reports a positioned error for an
intro outside the markup package, one that does not return exactly
`ServerMarkup`, and one that does not take the page's class, and the
reflaxe.php compile of the markup package checks the intro again. The form,
with its nonce, fields, and submit button, stays the Settings API's own: an
intro cannot replace it, and the fields do not render through HXX. Top-level
menus, capabilities other than `manage_options`, a page body that is entirely
HXX, settings exposed over REST, and other field kinds are later work.

## Native artifact mapping

| Haxe authority | Native generated artifacts | Runtime authority |
|---|---|---|
| Site and module declarations | project/build plan, deployment manifest, checksums | WordPress install and activation rules |
| Plugin definition and hooks | root plugin PHP, autoload/bootstrap, callbacks, upgrade units | WordPress plugin lifecycle and hook dispatcher |
| Theme definition | `style.css` header, `functions.php`, setup and asset units | WordPress theme activation and setup hooks |
| Server HXX templates | hierarchy-named `.php` and mixed PHP/HTML templates | WordPress native template hierarchy and include behavior |
| Block-template declarations | native block-theme `.html` templates/parts where supported | WordPress block-template parser and editor |
| Block declarations | `block.json`, PHP render adapter, editor/frontend entries | WordPress block registry and Gutenberg |
| Browser HXX and behavior | strict TS/TSX, then normal JS bundles | React, Gutenberg packages, and the browser |
| Design declarations | profile-valid `theme.json`, token projections, CSS | WordPress global styles and the browser cascade |
| Message declarations | POT, Jed JSON, PHP translation metadata | Native WordPress internationalization APIs |

The generated files must remain recognizable to a WordPress developer. Public PHP uses stable project-controlled names and normal WordPress calls. A production server receives no Haxe compiler, SDK CLI, HXX parser, Node toolchain, or proprietary template runtime.

## Server HXX rules

Server HXX is a compile-time typed AST and lowerer, not a runtime templating system.

The default public authoring form is a typed render/template method that returns inline markup directly (`return <main>...</main>`). Its declared server-markup result type or enclosing HXX-enabled component/template contract selects server lowering at compile time. Explicit calls such as the SDK-080 prototype's `ServerHxx.render(...)` are internal macro boundaries or advanced escape hatches, not the normal site-authoring API. Implicit lowering is scoped to declared HXX contexts so unrelated Haxe expressions are never reinterpreted.

- Template identities map to real WordPress hierarchy paths.
- Locals, loop items, component props, children, helpers, and partial refs are typed.
- Text, attribute, URL, JavaScript, JSON, and raw-HTML contexts are distinct.
- Normal interpolation emits visible context-correct native escaping.
- Unsafe raw output requires a narrow explicit unsafe value or waiver.
- Loops and conditionals lower to deterministic PHP control flow and native markup.
- Generated/external ownership is checked before any file is written.
- Source maps and diagnostics point back to the Haxe/HXX source.
- No parser, virtual DOM, router, or template resolver ships with the theme.

WordPress remains the only runtime dispatcher. For example, WordPress selects `front-page.php`; that file calls or contains the generated implementation for the Haxe `FrontPage` template. The SDK does not intercept the request to choose a Haxe template itself.

## Browser HXX rules

Browser components and editor surfaces lower through the pinned Genes compiler into strict TS/TSX and then use the configured normal WordPress browser toolchain. React and Gutenberg component semantics stay visible. Server-only services cannot enter browser modules, and browser APIs cannot enter server modules through shared code.

Shared domain models may cross targets when their codec and behavior contracts are proved on both targets. Theme/server components and React components are target-specific by default; similar syntax does not make their runtime semantics interchangeable.

## Gradual ownership model

The unit of adoption is a bounded application interface:

1. **Typed interface only.** Generate or curate Haxe externs/contracts for existing PHP, plugin, Composer, JavaScript, or TypeScript APIs. Native code remains authoritative.
2. **Haxe-owned island.** Implement one service, contract, callback, block, or template in Haxe and expose a stable native facade to existing callers.
3. **Haxe-owned deployable.** Maintain a complete plugin, theme, or block collection in Haxe while interoperating with native dependencies.
4. **Haxe-only site authoring.** Maintain all owned behavior, templates, metadata, and styling declarations in Haxe/HXX and emit independent native deployables.

Moving forward is optional and reversible at module boundaries. The SDK must not imply that wrapping an API ports its implementation, or that a Haxe-authored plugin owns the WordPress API it calls.

Escape hatches remain available but explicit:

- external PHP templates through typed path/local contracts;
- native PHP/JavaScript externs and stable generated facades;
- third-party assets and normal package dependencies;
- narrow unsafe/raw boundaries with diagnostics and manifest evidence.

The happy path must not require any escape hatch.

### Third-party plugin adoption and companion layers

Installed WordPress plugins remain owned by WordPress and their native package,
setup, storage, hook, block, update, and removal lifecycles. WordPressHx does not
port or vendor their implementation merely to make them pleasant from Haxe. It
adds a typed layer in two stages:

1. An app-local adoption command inventories the exact SDK-117-admitted plugin
   artifact without executing provider code. SDK-070 and SDK-072 consume the
   strongest deterministic metadata available—headers, hashes, authoritative
   PHP stubs/signatures, declared REST and block metadata, package exports and
   types, and checked source declarations—and emit precise contracts plus an
   explicit omission/review report.
2. A stable integration used by more than one application may graduate into a
   reusable companion package. That package owns Haxe facades, macros, HXX
   ergonomics, generators, examples, and boundary tests; the native plugin
   remains the runtime owner. Compiler core understands only generic adoption,
   facade, capability, and no-emit contracts. It never branches on a plugin or
   companion package name.

An uncertain provider member is omitted rather than emitted as `Dynamic`,
`Any`, `cast`, `Reflect`, or `untyped`. SDK-073 couples every usable facade to
the exact provider identity/version and a runtime-scoped capability proof; a
serialized or process-stale capability is not authority. Tests cover
deterministic inventory, generated Haxe shape, positive and negative Haxe
compilation, and thin real WordPress seams for present, absent, wrong-version,
conditional-symbol, update, and removal behavior. They test the WordPressHx
boundary, not the provider's entire upstream behavior.

This adapts the runtime-owner, deterministic-first inventory, app-local
contract, reusable-companion, and boundary-testing concepts from
`../haxe.ruby` commit `a74818e996b68e467621a76cfaae520f553c6960`:

- `docs/railshx-gem-layers.md`, blob
  `ab73886476402f981d0e0d2c020f082961699dec`, SHA-256
  `23db884aadffa4f26148ce5d81d994fdd20ad17bea825204570746835481a8bf`;
- `docs/railshx-gem-layer-testing.md`, blob
  `800cdc47759da8eb912c794a430e0f59f47c9053`, SHA-256
  `cfa223461662a14360f78abc490e55462e3d63883fdc1cdd78a4b7fdab9308a1`;
  and
- `lib/hxruby/generators/adopt.rb`, blob
  `ab962580344903a6ccf7956ad9034d346d62885b`, SHA-256
  `d9a6aeffef602ef7823362097b27a1532488a3fe6469608cc70511097a6e3a54`.

No source or fixture bytes are copied, and WordPressHx gains no dependency on
RubyHx. The stricter WordPressHx rule removes the review-marked weak placeholder
lane that Ruby source sometimes needs: incomplete plugin contracts stay visibly
incomplete.

## Unified Haxe solution family

WordPressHx should remain composable with the maintainer's broader Haxe compiler and framework family without becoming a monorepo-wide runtime or importing sibling internals.

```text
portable Haxe domain and contracts
        ├─ WordPressHx  → WordPress PHP/themes/plugins + Genes browser assets
        ├─ Ruby/RailsHx → Ruby/Rails artifacts + Genes browser assets
        ├─ NextJsHx     → Next.js TS/TSX adapters
        ├─ reflaxe.go   → Go artifacts
        └─ reflaxe.rust → Rust artifacts

future control-plane tooling may compose versioned manifests and evidence
```

Candidate family contracts include portable result/schema types, compiler metadata, semantic-plan fragments, generated-artifact manifests, source correlation, deterministic packaging vocabulary, and evidence states. A contract becomes shared only after at least two real consumers demonstrate compatible semantics. Until then, the WordPress SDK owns its WordPress-shaped contract.

Cross-project integration requires a public versioned package, schema, or CLI contract; an immutable version/commit and content hash; independent consumer evidence; and a rollback identity. Floating sibling worktrees and private implementation imports are forbidden release dependencies. Cafetera or other future composition tooling may consume published manifests and evidence as a control plane, but it does not become a WordPress runtime dependency.

## Reference application portfolio

The example strategy has two complementary scales. Focused recipes teach and
regress one public capability with the smallest useful Haxe source. Integrated
applications prove that the same contracts compose across WordPress PHP,
server HXX, Gutenberg/Genes, persistence, security, packaging, and—only where
the example explicitly selects it—NextJsHx.

Native WordPress is the primary product lane. A Next.js frontend is an optional
adapter and useful cross-target pressure; it is not required for a native theme,
plugin, block collection, editor extension, or complete WordPressHx site. Each
example names its lanes, and only those named lanes gate completion.

The maintained lane definitions, application-to-architecture mapping, and
dated third-party plugin research shortlist live in
[`reference-application-architectures.md`](reference-application-architectures.md).
That matrix distinguishes native server rendering, block themes, hybrid
islands, admin and front-end SPAs, offline PWA behavior, headless SSR/SSG/ISR,
BFFs, dual delivery, widgets, multisite, and event-driven integration without
pretending they share identical runtime semantics.

| Bead | Maintained example | Principal contract pressure |
|---|---|---|
| `SDK-122` | **Flagship Todo Studio** | Complete multi-user task application across native persistence, schema/REST/security, server HXX, Genes interactions, Gutenberg authoring, theme/package lifecycle, and optional typed visual-plugin companions |
| `SDK-111` | Complete Haxe-managed WordPress site | Theme, plugin, blocks, hierarchy, metadata, styles, packaging, and deployment with no required handwritten target source |
| `SDK-114` | Core-only observatory landing site | Editable core-block content, native theme/HXX, focused conversion, and optional dual rendering |
| `SDK-115` | Editorial field journal | Posts, authors, taxonomies, media, search, preview, feeds, block trees, and cache invalidation |
| `SDK-116` | WooCommerce workshop | Products, variants, money, stock, cart, checkout, orders, webhooks, and provider lifecycle |
| `SDK-118` | Paid architecture-session booking | One typed payment-to-eligibility-to-slot state machine reused by server, admin, REST, browser, and optional Next rendering |
| `SDK-119` | Gutenberg extension workbench | Static/dynamic blocks, migrations, InnerBlocks, editor sidebar, data store, patterns/styles, accessibility, and native validation |
| `SDK-120` | Capability recipe catalog | Small runnable examples and a public-capability-to-example conformance matrix |
| `SDK-123` | Community Events Atlas | Native block/hybrid experience plus a decoupled Genes explorer, with independently admitted calendar, community, and federation companions |

Todo Studio is the portfolio flagship and primary integration-pressure
application. It is a production-shaped project and personal-work studio rather
than a local-state checklist: typed task/project/user state, capture, list,
board, calendar, and focus views, filters/search, collaboration boundaries,
optimistic success/conflict/offline recovery, keyboard and drag/drop behavior,
and package/data lifecycle must agree across WordPress PHP, REST, Genes, and
Gutenberg. The maintained source is Haxe/HXX; native artifacts stay inspectable.
Its core experience works with WordPress and Gutenberg alone. At least one
useful visual open-source plugin is integrated only after SDK-117 admission and
through the app-local/companion contract above, with exact absence and removal
fallback. Reusable improvements discovered while building it move into the SDK,
not an example-only compiler branch.

The paid-booking example must never trust a checkout redirect or client-owned
flag. WordPress verifies an exact paid/completed order and request identity,
then issues request-scoped booking eligibility. Typed states cover unpaid,
eligible, booked, rescheduled, cancelled, refunded, expired, and conflict
outcomes. Slot claims, retries, webhooks, time zones, daylight-saving changes,
and uninstall/data-retention policy are explicit. Automated evidence uses an
offline test payment method; a live gateway or third-party booking provider is
admitted only through the exact open-source provenance and capability policy in
`SDK-117`.

The Gutenberg workbench is deliberately native-WordPress evidence. It must
exercise public Haxe APIs for `block.json`, edit/save/render boundaries,
serialization and migration, server preview, editor SlotFill, a typed data
store, nested blocks, and exact-profile optional capabilities. It cannot use
private Gutenberg imports, example-only compiler branches, or snapshots as a
substitute for real editor and frontend behavior.

### Cohesive Gutenberg authoring surface

`SDK-121` owns the public authoring experience across the Gutenberg capability
families implemented by `SDK-060` through `SDK-067` and the theme/design work in
`SDK-084`. The objective is not just to make one custom block compile. A site
author should be able to build a polished editor and frontend experience in
Haxe/HXX without repeatedly hand-synchronizing PHP registration, React code,
block metadata, serialized markup, theme configuration, styles, translations,
and package dependencies.

The exact-profile catalog covers these families as their native evidence is
admitted:

- core-block references, typed attributes, nested block trees, templates,
  allowed-child/parent/ancestor contracts, locking, and block context;
- static and dynamic custom blocks, edit/save/render separation, supports,
  deprecations, migrations, variations, styles, transforms, and bindings;
- registered starter patterns and categories, synced-pattern content handles,
  templates, template parts, rich-text formats, media flows, design tokens,
  `theme.json`, and generated styling;
- `BlockControls`, `InspectorControls`, toolbars, panels, accessible WordPress
  components, editor plugins, SlotFill surfaces, and profile-stable commands,
  notices, and preferences;
- typed WordPress data stores, selectors, actions, resolution/error states,
  undo-aware updates, and declared dependencies; and
- the native Interactivity API only in profiles and maturity tiers whose SSR,
  state-codec, hydration, navigation, security, and performance behavior has
  passed its separate gate.

Every admitted capability has two layers. A generated low-level facade retains
the exact upstream names, packages, props, metadata, and runtime semantics. A
concise Haxe/HXX abstraction derives duplicated identifiers, registrations,
schemas, assets, and native projection files where the type system can do so
soundly. Authors can drop to the typed facade when the higher-level abstraction
does not fit. Unsupported or private behavior uses an explicit interop or
unsafe boundary; it never widens the normal API to arbitrary strings or weak
values.

The SDK reuses Gutenberg and WordPress components, data registries, editor
state, parser, style engine, and frontend runtime. It does not clone them into a
Haxe component library, state manager, renderer, or site runtime. Ergonomic
Haxe is successful only when its generated PHP, metadata, block markup, and
Genes output remain recognizable and proportionate to those native APIs.

Pattern abstractions preserve WordPress's own lifecycle distinctions. A
source-owned registered pattern is typed HXX plus metadata projected to normal
pattern registration/files. A synced pattern is a persisted WordPress content
entity addressed through a typed ID/status/capability contract; it is not
silently copied into source control or mistaken for a static pattern. Block
templates and template parts likewise compile to their native theme artifacts
and parser-valid block markup. The Haxe layer derives names, categories,
dependencies, attributes, translations, and package placement once, while
still exposing the exact typed low-level registration surface when a site needs
native behavior beyond the concise abstraction.

Reusable models, codecs, identifiers, state machines, components, design
tokens, and provider adapters move to their owning SDK packages. Examples keep
only the subject, content, composition, and art direction that make their user
job concrete. A capability with no sound public typed surface is marked
deferred in the `SDK-120` matrix rather than imitated with raw PHP, JavaScript,
weak types, or hidden test APIs.

## Reference-site design evidence

The user-facing Todo Studio, landing, editorial, commerce, paid-booking, and
Gutenberg workbench reference applications use the canonical
[Anthropic frontend-design rubric](https://github.com/anthropics/skills/blob/fa0fa64bdc967915dc8399e803be67759e1e62b8/skills/frontend-design/SKILL.md)
at commit `fa0fa64bdc967915dc8399e803be67759e1e62b8`, blob
`decdff43d05908b4c1fc2cfd2d80fc5743440934`. The rubric is a design-process
reference, not a runtime/build dependency and not copied SDK code.

Each site must pin a concrete subject, audience, and single page job; define a
subject-grounded four-to-six-color palette and deliberate display/body/utility
type roles; compare layout sketches; select one justified signature element;
and critique away choices that could belong to any generic site. Copy uses real
domain content. Responsive, keyboard-focus, reduced-motion, accessibility, and
overflow checks are blocking. Desktop/mobile screenshots and a post-build
critique are retained as evidence. The applications must not converge on one
template, palette, type pair, or fashionable default aesthetic.

## Implementation and evidence sequence

- `SDK-045.1` proves the Site.hx-centered site foundation and generated ownership boundaries.
- `SDK-045.2` proves the concise typed plugin declaration through ordinary PHP, deterministic packaging, compile/watch reuse, and clean WordPress activation.
- `ADR-011` and `SDK-080` select and prototype the exact compile-time HXX parser boundary; native lowering remains later work.
- `SDK-081` implements typed server HXX and contextual output lowering.
- `SDK-083` proves a Haxe-authored native theme and hierarchy path before the MVP release gate.
- `SDK-084` expands theme metadata, design tokens, patterns, parts, and generated styling.
- `SDK-110` implements the complete multi-deployable solution workspace.
- `SDK-111` is the P0 acceptance vertical: a complete site with zero handwritten PHP, JS/TS, WordPress JSON metadata, or CSS configuration.
- `SDK-112` through `SDK-117` build and verify the reusable reference-site
  foundation plus distinct landing, editorial, and WooCommerce integrations.
- `SDK-118` proves a real paid consultation funnel whose server-authoritative
  order and booking state is shared safely across the declared layers.
- `SDK-119` turns the Gutenberg surface into a maintained native editor/block
  workbench rather than treating a visual compiler proof as an application.
- `SDK-120` keeps every public capability connected to a smallest runnable
  recipe and at least one integrated example, or records it as deferred.
- `SDK-121` unifies the exact-profile block, pattern, theme, editor-component,
  data, and interactivity capabilities into one coherent Haxe/HXX authoring
  surface without replacing Gutenberg runtime semantics.
- `SDK-122` composes those foundations into the flagship Todo Studio and uses
  the SDK-070/072/073/117 adoption lane to prove an optional visual plugin
  without surrendering runtime ownership or the core-only experience.

Each bead advances only its named evidence. This document defines intended architecture; it does not promote any capability to `typed`, `generated`, `runtime-tested`, or `production-supported`.
