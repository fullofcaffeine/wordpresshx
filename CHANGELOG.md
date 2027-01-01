# Changelog

All notable project changes will be recorded here once versioning policy is accepted. The format is provisional while the SDK remains pre-release.

## Unreleased

### Fixed

- The Gutenberg HXX and differential tests now use parse5 8.1.1 through
  jsdom 28 and its types. The separate WordPress build tools and Recipe
  Cards benchmark still use parse5 7 through Jest.

- The block compiler now flags `EitherType` values that can hide an object
  in a save view or migration. For example, passing a `Stamp` to a string
  helper through `EitherType<String, Stamp>` could run `Stamp.toString()`
  each time WordPress saved the same block. Use a concrete type or an enum.

- When a block save view or migration changes a field on a shared object,
  the compiler now explains why copying the array leaves the object shared
  and suggests creating a new object with the fields you need.

- Block save views and migrations can update `rows[i].label` when a local
  array comprehension builds each row as a new record and the array stays
  local with its elements in place. Copying a list of existing records
  still leaves those records shared.

- Block save views and migrations can now fill an array they created through
  a function literal with one required array parameter. Call it immediately
  or give it a local name and use that name only for direct calls in the
  same function. Reading or writing a local `static var` now fails with
  `WPX6122` or `WPX6123` because its value survives between calls.
  Mutating an attribute array still fails.

- Run `wphx init plugin [name]` or `wphx init theme [name]` in an existing
  folder to build an installable plugin or classic theme. Without a name the
  folder supplies it. Bare `init` and `new site` now stop before writing
  files. If an old script passed `plugin` or `theme` as the name to `init`,
  that word now selects the kind. Pass the name separately. Scripts that
  read scaffold plans should expect `init-plugin` or `init-theme` and the
  existing permissions in a managed `.gitignore` update.

- Gutenberg build tools and the Recipe Cards PHP benchmark now use patched
  versions of `js-yaml` (3.15.3 and 4.3.3) and `ws` (7.5.16 and 8.23.4).
  The HXX test tools also use `ws` 8.23.4. The next `wphx` build picks up
  the updated tooling without changing the WordPress 7.0 profile.

- The Gutenberg build tools and the Recipe Cards PHP benchmark now install
  `node-forge` 1.6.0 to address two high-severity advisories. The next
  `wphx` build picks up the updated lock file.

- A build after `rm -rf dist`, or after one built file was deleted, writes the
  files again. Before, every later `wphx build` and `wphx clean` stopped, and
  the fix that they printed did not work. For a built file that was changed by
  hand, a file in the way of the build, and a lock that a stopped `wphx` left,
  they now name the file and say how to go on, and end with status 3, not 5.
- Two `wphx` in one project, such as `wphx dev` and the `wphx build` of an AI
  agent, take turns. Before, the second one undid the write of the first when
  both wrote at the same moment, and the first ended with an error. After a
  killed build, only one of them repairs the built files.

### Added

- `wphx lock` accepts a changed `wordpress-hx.json`, or another version of
  `wphx`: it writes the project lock again and says which tools change. Before,
  any edit of `wordpress-hx.json` made every command refuse the project, and no
  command could repair it. A project whose lock comes from a `wphx` with other
  tools is now refused (`WPHX1019`) until its author runs the command.
- `wphx <command> --help` shows what a command does and its options, and a
  mistyped command or option gets a suggestion. `wphx new` says what to do next
  in place of a list of checksums, and the README of a new project is in plain
  words. With `--json`, the plan of `wphx new` has no field `limitations` any
  more: its two entries were out of date.
- `wphx trace <file>` shows the Haxe line of an error in the browser, and of a
  PHP error from WordPress's `debug.log`. Each build writes the source maps that
  it reads to `dist/<slug>-source-maps/`, beside the ZIP and not in it. In the
  site of `wphx dev`, the browser's developer tools
  show Haxe by themselves.
- The npm package of `wphx` has the licence texts of the work of others in it,
  in `third-party-licenses.txt`.
- `wphx` runs from an npm package, on a computer that has no checkout of this
  repository. `packages/cli/scripts/pack.sh` makes the package (it is not
  published), and the new command `wphx setup` downloads, once for each
  computer, the tools that a build runs. A build that lacks them stops before it
  compiles and names the command. The package builds Recipe Cards, a new plugin
  and a new theme to the same bytes as the checkout. `wphx doctor` says which of
  the tools are there and in which folder.
- reflaxe comes through Lix, as the other Haxe libraries do. A build of `wphx`
  no longer installs it with Haxelib, which could change the version that other
  Haxe projects on the computer use.
- WordPressHx has a licence: GPL-2.0-or-later. No package is published yet.
- Independent SDK repository bootstrap and policy skeleton.
- PRD-derived beads roadmap with gate, ADR, evidence, dependency, risk, and stop-condition metadata.
- Repository layout and bootstrap validation check.
- Exact-profile diff and upgrade diagnostics with correction-aware migration output.
- Accepted finite release/support policy and machine-checked governance rehearsal; no release or support claim is made.
- An inventory of the licences of all build inputs, and the notices for the work
  of others in the repository.
- Immutable `actions/checkout` v7.0.0 upgrade using its Node 24 action runtime,
  with the security lane's full-history checkout preserved and every other lane
  retaining the action's default shallow checkout.
- Deterministic HXX dependency-lock cleanup by disabling detached automatic Git
  maintenance for short-lived exact-source fetches.
- Fail-closed G0 aggregate toolchain lock and gate receipt covering exact
  compiler, formatter, image, npm, Haxelib, profile, and empty Composer graph
  identities while preserving the separate licensing publication blocker.
- Accepted ADR-005 public/private PHP emission contract with semantic
  file/symbol/edge classification, structured native WordPress ABI, a bounded
  audited stock-Haxe private lane, direct-return server-HXX ownership, and
  fail-closed pre-G8 migration/removal triggers.
- First structured `wp70-release` public PHP profile: typed plugin headers,
  direct-access guard, local autoload, and stable native bootstrap, with
  deterministic artifacts, PHP 7.4/8.4 native-caller coverage, and real
  WordPress 7.0 discovery/activation over MySQL and MariaDB.
- Exact non-null Haxe String `<`, `<=`, `>`, and `>=` ordering in the generic PHP compiler.
  The compiler compares `strcmp(left, right)` with zero. This preserves lexical
  ordering for numeric-looking and multi-byte UTF-8 values. Null operands,
  coercion, locale rules, and normalization remain outside this
  claim.
- `externPhp` in `WordPress.plugin` names the PHP files of another plugin whose
  functions and classes the Haxe code uses through externs. The check of the
  generated PHP reads them. Before, a build refused every such call.
- `examples/existing-plugin`: a plugin in PHP and JavaScript that gets one part
  written in Haxe, and the check of it in WordPress 7.0.
- Helper code of markup and themes can use the everyday functions of Haxe's
  standard library for lists (`names[0] ?? ""`, `contains`, `slice`, `map`,
  `filter`, `sort` and others), text (`toUpperCase`, `substr`, `split`, `trim`,
  `replace` and others) and numbers (`Std.parseInt`, `Math.round`, division by a
  number known at run time), with the results that Haxe gives.
- Helper methods of markup can return a list or a record, a local can hold one,
  and a method can build a list with `push` and return it, for `<for>` or for
  another helper. A method changes only a list that it made, before another name
  has it; any other change is a compile error with advice.
- A loader can return an `Array<String>` to a block, a settings page intro or an
  admin page.
- `with: [Author, RenderedExcerpt, FeaturedImage(Medium)]` in `Posts.find` and `Posts.list` adds the author's
  name, the excerpt as a theme prints it, and the featured image to each post. The image has its
  `<img>` with `srcset` and `sizes`, and its URL, size and alternative text. A list reads the authors and the images with
  the same number of queries for any number of posts.
- A plugin fires its own declared hooks: `Shop.orderShipped.fire(orderId, true)` and
  `Shop.badge.apply("New", count)`, typed by the declaration that callbacks are registered on. The generated
  PHP has ordinary `do_action` and `apply_filters` calls. A filter result of another type leaves the value and is
  reported through `_doing_it_wrong()`.
- `PostTypes.of(Message, {hiddenFromVisitors: true})` declares a post type for what visitors send, such as messages and
  bookings: no pages, and not in the site's search, feeds, sitemaps or REST API. Users with `edit_others_posts` manage the
  posts in wp-admin. `Posts.find` and `Posts.list` give such a post, also a published one, only to its author and to who may
  edit it. Options that contradict it are compile errors (`WPHX7931` to `WPHX7933`, `WPHX7623`).
- `urlSlug` in `PostTypes.of` and `Taxonomies.of` chooses the public address:
  `PostTypes.of(Notice, {urlSlug: "front-desk-notices"})`. Without it, the address is still the class name, such as
  `/notice/`. All plugins of a site share these addresses, so two plugins with a class `Notice` need it. After an update that changes the
  address, save Settings > Permalinks on each site.
- `Posts.list` takes `author` and `parent`, and `orderBy: Modified`.
- `Posts.list` takes `ids`, which gives these posts in this order, and `exclude`, which leaves posts out:
  `Posts.list(Recipe, {author: recipe.authorId, exclude: [recipe.id]})`. An empty list of `ids` gives no posts.
- `Posts.listAll(Page, {orderBy: MenuOrder})` gives every post that matches, not a page of them, and
  `Posts.listAllWithoutPermissionCheck` does the same without a permission check.
- `status` of a list can be several: `{status: [Draft, Pending]}`. The posts and the total hold only what the current user
  may read. When another plugin suppresses the SQL filters of the query, which this needs, the list is empty.
- A list leaves out a post whose status it did not ask for, when a `pre_get_posts` action of another plugin asked for more.
- `include`, `post__in` and other argument names of `WP_Query` in `Posts.list` give a compile error that names the right option.
- A loader's record can hold a link, a `ValidatedUrl`, which markup takes in `href` and
  `src`: write `link: post.link`. The generated PHP checks each link when the block renders. A
  `javascript:` URL, `//host` or any other text that the rule for links refuses becomes an empty link, and
  `_doing_it_wrong()` reports the field.
- The rule for links takes more ordinary links, in a loader's result, a theme, an admin link and a literal: `?paged=2`,
  `index.php?p=3`, `mailto:`, `tel:` and `sms:` (in `href` only), a space inside a link, and up to 8,192 bytes. White space and
  line breaks around a link, such as in an option, are taken away.
- Loops in the helper code of markup: `for` over a list, a range in an array
  comprehension, a loop over an array literal, `++` and `--` in the condition of
  a `while`, `do`-`while`, and a local that gets its value in a later branch.
- `Posts.create` and `Posts.update` write a post's `excerpt`, `date`, `author`,
  `parent` and `featuredImage`, and the site's own categories and tags (`Category`
  and `Tag` in `terms`, which `Posts.list` and `Terms.forPost` take too). The status
  `Future` with a `date` schedules a post. A date is a `PostDate`, which says whether
  it is on the site's clock or in UTC.
- `Posts.restore` brings a post back from the trash.
- Helper classes of markup may call each other, such as `Menu` that calls `Item`,
  which calls `Menu` for its submenu. Before, the build stopped with an error that
  named no file.
- A function literal in `sort`, `map` and `filter` may have the form
  `if (...) return 1; else if (...) return -1; return 0;`, and may round a
  division of two numbers in the code, such as `Math.round(-1 / 2)`.
- `wphx build` writes a typed client for a plugin's REST routes, the npm package `dist/<slug>-client/`.
  A Next.js or React site or a Node script calls a route with
  `client.request("GET /recipes/{id}", {id: 7})`; TypeScript checks what it sends and reads, and the
  client checks each answer. Two routes with one method that differ only in the patterns of their values now
  stop the build (`WPHX7243`): the client would have one name for both, so rename a value.
- Haxe editor code calls the plugin's own REST routes by their handlers: `Rest.use(Recipes.find, {id: id})` in a
  view, with the states loading, failed and loaded, and `Rest.call` for a write. The values and the answer have
  the handler's types.
- A typed route can also be a WordPress ability, which other plugins and AI agents find and call:
  `Rest.get("/recipes/{id}", UserCan(EditPosts), Recipes.find, {ability: {name: "find-recipe", label: "...", description: "..."}})`.
  The plugin registers it with the route's own input, output and permission. Only PHP code can call it
  until `showInRest` or `showInMcp` is true, and neither compiles on a `Public` route.
- A post meta field can hold a closed set, an `enum abstract` over `String`: its constants are the REST schema's `enum`,
  the only values that the plugin stores, reads and filters by, and a list to choose from in `Editor.metaPanel`. A stored
  value that is none of them reads as the field's default.
- An attribute of a static or dynamic block can hold a closed set too, with the same type. `block.json` gets its
  `enum`, `EditAttributes.selectControl` gives a `SelectControl` its options, and a stored value that is none of them reads as
  the attribute's default.
- A hook callback can take the post that WordPress passes, as a `HookPost`:
  `onStatus(newStatus:String, oldStatus:String, post:HookPost)` on `CoreHooks.transitionPostStatus`. It has the values
  that were passed, such as the title before an update in `CoreHooks.postUpdated`. `post.as(Task)` is the post as a
  `PostOf<Task>`, with its meta, or null. 70 contracts in `CoreHooks` have one. An argument that is no `WP_Post` skips the
  callback with a report.
- `Hook.declareAction` and `Hook.declareFilter` take names of other plugins with a `/`, `-` or `.`, such as
  `acf/save_post`.

### Changed

- **Breaking:** in the JSON events of `wphx --json`, `policySha256` and `reportSha256`
  of the PHP checks are now `policyDigest` and `reportDigest`. The event schema says
  which fields each event always has, and no longer lists commands, fields and values
  that `wphx` never sends.
- The first errors that a new user meets say what to do in plain words: a name
  that is taken, a folder whose name cannot be a project name, and `wphx dev`
  without Docker. A name or a file that is taken ends `wphx new` and `wphx init`
  with status 2, not 5. With `--json`, `reference` is `wphx doctor` only for an
  error whose fix names that command; for others it links to the exit statuses.
- **Breaking:** a type of markup helpers with a `static function __init__` is a compile
  error at that function. Before, it compiled and the function never ran. Call a
  static method from the code that needs it instead.
- When PHPStan runs out of memory or stops for another reason without a finding,
  `wphx build` and `wphx check` report `WPHX3402` (no verdict) instead of
  `WPHX3400`, and say first what happened and how to report it. `wphx dev` prints
  it as a warning. A finding of PHPStan comes without the list of all files.
- `wphx build` accepts a function with a declared result type that ends in a
  complete `switch` whose cases all return, also inside the last `if` or `try`.
  Before, it stopped with `WPHX3400` and named generated PHP. The CLI's README
  names the forms that are still refused.
- `wphx build` also accepts a last `return` whose value ends in such a `switch`,
  as in `return due == null ? "none" : switch state { ... }`: in a branch of
  `? :` or `if`, in `try` or `catch`, in a case or the `default` of another
  `switch`, and after `??`, `&&` or `||`.
- `wphx build` no longer stops with `Uncaught exception Null Access` at a
  function with a declared result type that ends in a `switch` with an empty
  `default:`.
- After a save that leaves a plugin's editor script as it was, such as a change
  of server code, `wphx dev` uses the last editor bundle again instead of
  running webpack.
- **Breaking:** a refused write of `Posts` says why. `Refused` of `PostCreate`,
  `PostUpdate` and `PostRemoval` has a `PostRefusal`: a missing right, a term
  slug that does not exist, a post without any text, a site without a trash and
  others. `Failed` of `PostCreate` and `PostUpdate` has a `PostFailure`, whose
  `code` is WordPress's code for the error and safe to print. Write
  `case Refused(_)` instead of `case Refused`, `case Failed(_)` instead of
  `case Failed`, and `case Failed(post, _)` instead of `case Failed(post)`; the
  old forms are compile errors that show the new ones. A visitor still gets one answer for a post that is not
  there and one that they may not change.
- **Breaking:** the date of a post is `date`, a `PostDate`, on a `Post` and on a
  `PostOf`, and no longer the text `dateGmt`. That text was in UTC, and
  `PostDate.site(post.dateGmt)`, which reads it on the site's clock, compiled and moved the
  post by the site's offset. A draft without a date gave the time of its last save, and
  writing that back gave the draft a date for good. Now:

  | Before | After |
  | --- | --- |
  | `date: PostDate.gmt(post.dateGmt)` | `date: post.date` |
  | `post.dateGmt` in a text for a visitor | `post.date.formatDate()`, `post.date.formatTime()` |
  | `post.dateGmt > other.dateGmt` | `post.date > other.date` |
  | `"dateGmt":"2026-01-05T10:00:00"` in the answer of a route | `"date":"2026-01-05T10:00:00Z"`, and `""` for a draft without a date |

  A `PostDate` inside a text, `'On ${post.date}'`, is a compile error: say `formatDate()` or
  `gmtText()` there. `post.date.siteText()` fills a `datetime-local` field. A route that returns a `Post`
  answers the `date` too, and code that writes a `Post` record by hand must add the field:
  `date: PostDate.none()`.
- **Breaking:** a `Post` and a `PostOf` have `authorId`, `parentId`, `menuOrder` and `modified`. Code that writes such a
  record by hand must add them: `authorId: 0, parentId: 0, menuOrder: 0, modified: PostDate.none()`. A route that
  returns a `Post` answers them too, so a public one now shows the user ID of the author, as core REST does.
- **Breaking:** the `parent` of a `Term` is now `parentId`, as on a post: a field that holds an ID ends in `Id`. The
  answer of a route that returns a `Term` changes with it. Write `term.parentId` instead of `term.parent`.
- **Breaking:** `Posts.get`, `Posts.query` and `PostQuery` are gone. `Posts.find` and
  `Posts.list` do the same and more, and the compile error shows the new call:

  | Before | After |
  | --- | --- |
  | `Posts.get(id)` | `Posts.find(Post, id)`, or `Posts.find(Page, id)` for a page |
  | `Posts.query({type: Page, status: Draft, limit: 5})` | `Posts.list(Page, {status: Draft, perPage: 5})` |
  | `Posts.MAX_LIMIT` | `Posts.MAX_PER_PAGE` |
  | `Posts.list(Task).posts` | `Posts.list(Task)` |
  | `Posts.list(Task).total`, `.pages` | `Posts.listWithTotal(Task).total`, `.pages` |

  `Posts.listWithoutPermissionCheck` returns an array too, and has no total. Do not use
  `Posts.listWithTotal` in its place: that asks what the current user may read, and gives a
  cron job 0 drafts.
  A type that is a value, as in `Posts.query({type: kind})`, needs a `switch` with a
  `Posts.list` for each type. `Posts.get` found a post or a page: write
  `Posts.find(Post, id) ?? Posts.find(Page, id)` for that. The SQL filters with which a
  multilingual or membership plugin narrows a list now run for each list, as in core REST;
  `Posts.query` suppressed them. `Posts.list` returns the posts
  themselves and, as `Posts.query`, runs no query to count the matching ones;
  `Posts.listWithTotal` counts them and returns a `PostList`.
- `Posts.update(task, {status: Future})` for a scheduled post whose time has passed, because
  no cron job ran, is `Refused(DatePassed)`. Before, WordPress published the post and the
  answer was `Updated`. In the same way, `{status: Publish}` for a published post whose date is
  still to come is `Refused(DateAhead)`; before, WordPress took the post off the site.
- **Breaking:** a value that can be null, in a place that takes none, is a compile error in
  the source roots of a project: `wphx` turns on Haxe's null safety there. Before, one post with a
  password, or one missing value of any other type, in one record of a loader left the whole
  block empty for every visitor, without a message unless `WP_DEBUG` was on. Write what to use then:

  | Before | After |
  | --- | --- |
  | `return {title: Posts.find(Post, id).title}` | `final post = Posts.find(Post, id); if (post == null) return null;` and then `post.title` |
  | `content: Posts.renderedContent(post)` | `content: Posts.renderedContent(post) ?? Posts.noContent()` |

  `@:nullSafety(Off)` before a class or a function turns the check off there. The README of the CLI
  lists the correct code that Haxe refuses, and the nulls that it does not find.
- **Breaking:** `PostDate.site` and `PostDate.gmt` take a `String` and give a `PostDate`, and no longer
  give null for null. For a text that can be null, write what null means:
  `date: form.when == null ? null : PostDate.site(form.when)` leaves the date as it is.
- A block that shows a post's content (`Posts.renderedContent`) prints it on a page of the site as
  the post's own page does, with embedded videos, forms and inline SVG. Before, `wp_kses_post`
  removed them. It still filters content in the admin, in REST answers and in the
  editor's preview, content of a post type without pages of its own, and any text that WordPress did not
  render in the same request.
- **Breaking:** the default PHP namespace of a theme ends with `_Theme`: the theme
  `quiet-press` has `Quiet\Press_Theme`; before, `Quiet\Press`. A plugin of the same
  slug keeps `Quiet\Press`. With both active, the theme ran the plugin's version of
  each class that both have, and a page could stop with "Call to undefined method".
  PHP of your own that names a generated class or function of the theme, such as a
  child theme's `remove_action( 'wp_enqueue_scripts', 'Quiet\Press\enqueue' )`, needs
  the new name. To keep the old one, write `namespace: "Quiet\\Press"` in
  `WordPress.theme`, if no active plugin has it.
- **Breaking:** the handles of a theme's two stylesheets start with `wphx-`, as those of
  a plugin's scripts do. Before, `style.css` had the bare slug. WordPress has styles of
  its own called `media`, `forms` or `login`, and ignores a second registration of a
  name, so a theme with such a slug loaded WordPress's file instead of its own.

  | File of the theme `quiet-press` | Before | After |
  | --- | --- | --- |
  | `style.css` | `quiet-press` | `wphx-quiet-press-base` |
  | the `stylesheet` option's file | `quiet-press-theme` | `wphx-quiet-press-theme` |

  Code of your own that names a handle, such as the dependencies of a child theme's
  stylesheet, and CSS or scripts that find `#quiet-press-css`, need the new name.
- `Posts.renderedContent` renders at most two posts inside each other. Ten posts
  that each show all ten took almost a million renderings before.
- A plugin or theme loads each PHP class of its server HXX when a request first
  uses it, not on every request. A public page without the blocks of the
  example plugin Recipe Cards loads 12 of its PHP files; before, 16.
- The [benchmark](benchmarks/README.md) of Recipe Cards against a hand-written PHP and JavaScript plugin measures
  its own copy of the source, `benchmarks/recipe-cards-haxe`, so the example can grow and the published numbers keep
  comparing the same behavior. The copy builds to the same ZIP as the example did, byte for byte.
- The example plugin [Recipe Cards](examples/first-vertical/README.md) keeps real recipes: a post type with typed custom
  fields and an editor panel for them, and a taxonomy of courses. Its card shows a recipe that the author chooses from a
  list, and its routes, blocks and title filter read the same fields. A site with the earlier build sees its old card
  blocks as unsupported; the README lists what else changes.
- Recipe Cards also corrects a recipe: `PATCH /recipe-cards/v1/recipes/<id>` changes the fields that its body has, for
  a user who may edit that recipe, and the card's edit view calls it. Its third block, Ingredient, is a static block
  that writes a line such as "250 g flour (9 oz)" in the post.
- A theme, or a plugin with only blocks and markup, that uses `toUpperCase` or
  `toLowerCase` says so on a site without PHP's mbstring extension. Before, the
  first such call stopped the page with an error.
- `wphx build` no longer stops with WPHX3400 because PHPStan's analysis of a
  plugin's private PHP reached 512 MB of memory. It happened in a first build
  of a small plugin with a post type, while the WordPress stubs were not in
  the cache. The limit is now 768 MB, as for the public PHP.
- **Breaking:** a value that can be null, in a text, is a compile error in the source roots of a
  project: `"On " + value`, `text += value`, `'On $value'`. Before, the text held the word
  `null`: `Posts.storedContent(task) + "<p>Done.</p>"` stored `null<p>Done.</p>` in a post that
  the user may not edit. Say what to write then, `"On " + (value ?? "")`, or test the value
  first. `@:nullSafety(Off)` turns this off too.
- **Breaking:** the editor package of a project has the same check for values that can be null as its
  server code, with the same fixes: a value where the type takes none, and a value in a text. Before,
  the editor showed `null` or stopped with an error in the browser, and a helper that moved
  from the editor to the server got new errors. The check also refuses a value that can be null as a prop of an HTML
  element or a WordPress component, as a written `null` already was:

  | Before | After |
  | --- | --- |
  | `<Button className={title}>` | `<Button className={title ?? ""}>` |
  | `return null` from a component that returns `BrowserNode` | return `ReactNode`; in an edit or save view, `return <></>` |
  | `<for {item in props.items}>` with an optional `?items` | `<for {item in props.items ?? []}>` |
  | `<if {props.active}>` with an optional `?active:Bool` | `<if {props.active == true}>` |

- **Breaking:** `items.map(...)` and `items.filter(...)` of a list that can be null are compile errors, on the
  server and in the editor: write `(items ?? []).map(...)`, or test `items` first. Haxe's own check misses a
  list that is a field, such as `form.names`, and the code then stopped with an error when it ran.
- VS Code, and other editors that use the Haxe language server, show the errors of values that can be null when
  you save a file, in server code and in the editor package, with the fix that `wphx check` gives. Before, only `wphx check`,
  `build` and `dev` reported them. Run `wphx build` or `wphx dev` once in an existing project.
- A block's edit view can use a React component from a `.tsx` file of the project:
  `@:jsRequire("src/typed/news/editor/StarRating.tsx", "StarRating")` on a Haxe extern. `wphx check`, `build` and `dev`
  run TypeScript when the project has `.ts` or `.tsx` files, and a Haxe type that does not fit the component is
  `WPHX3509`. An `@:jsRequire` with a relative path is now a compile error (`WPHX7621`).
- `ReactNode` includes null, as React's own type does: `{title}` as a child and `return null` need
  no test. For the check, a value of type `ReactNode` can therefore be null where your code reads it,
  such as in a text; passing it on needs nothing.
- An optional prop of a component of your own takes a value that can be null
  (`<Panel.Note text={title}/>`), as it took a written `null`.
- **Breaking:** contracts in `CoreHooks` have more arguments: `CoreHooks.savePost` is
  `(postId:Int, post:HookPost, update:Bool) -> Void` and was `(postId:Int) -> Void`. A callback takes the first ones, so
  registrations compile as before. Code that writes the type of such a field, as in
  `final saved:ActionHook<(postId:Int) -> Void> = CoreHooks.savePost;`, does not: leave the type out.
- The build tools of `wphx build` and `wphx dev` have serialize-javascript 7.1.5 and domutils 4.1.2, which fix three
  known high advisories. The bundles they make did not change. The next `wphx` build installs them.
- A plugin whose name has a word that PHP reserves, such as `reading-list`, builds with server functions, and so does
  a class with such a name, such as `Echo`. Before, the build stopped with "WPHX5200: private PHP closure omitted its
  derived entry" and no position.
- `Posts.find` in a callback on a filter that WordPress runs while it makes the address of the same post, such as
  `CoreHooks.postTypeLink`, no longer runs until PHP has no memory: the post's `link` is `""` there.
- `wphx dev` no longer fails with "WPX6111: duplicate block registration" from the second or third save on. Plugins
  with a block failed when an editor entry used the class of the block's views, for example. Each kind of compile of a
  build now has a compile server of its own, started when it is first needed.
- A block's editor view, a sidebar and a view script can use React components and functions of npm packages, from
  Haxe through `@:jsRequire("chart-kit", "Sparkline")` or from a `.tsx` file. The package must be under
  `dependencies` in `package.json`, installed, and in the version of `package-lock.json` (`WPHX3510`), and its license
  must fit the GPL, or `package.json` names an exception (`WPHX3511`). React and WordPress's packages stay
  WordPress's own copies, and a second copy that npm installed, also under another name, is refused. The plugin gets
  `third-party-licenses.txt` with the licenses of the packages in its scripts. A script may now depend on WordPress's
  `react-dom`.
- A plugin whose scripts contain a helper of `@babel/runtime`, which Babel adds for some syntax, now has the license of
  that package in `third-party-licenses.txt`, also when it uses no npm package.
- A comment for webpack in an import, such as `/* webpackMode: "eager" */`, is read only when its values are plain.
  webpack would run any other as a program during the build.
- A `.tsx` file of a project that uses `import.meta.url` no longer builds (`WPHX3510`): the script contained the path of
  the file on the author's computer.
- `npm install <package>` works in a project, and an edit of `package.json` or `package-lock.json` no longer makes
  wphx refuse it. New projects do not name `@wordpress-hx/cli`, which is not published, and the project lock no
  longer holds the SHA-256 of the two files. An existing project still builds: to use npm in it, delete the
  `@wordpress-hx/cli` line from its `package.json`.
- **Breaking:** the exit status of `wphx` says what to repair. An error in your code ends `check` and `build` with 5
  (before: 6), as it already did for `wphx test`. A missing tool ends a command with 6 (before: 7), and a generated file
  that was changed by hand with 3 (before: 7).
- On Windows, `wphx setup` says that `wphx` builds only in WSL 2, in place of an error about missing programs.
- `wphx` with its output in a pipe to a program that stops reading, such as `head`, no longer ends with a stack trace
  of Node. The command finishes its work and keeps its exit status.
- The errors about a missing project file and `--profile` no longer name a command that wphx does not have.
- `wphx check`, `build` and `dev` no longer refuse a plugin because the PHP made from its own Haxe code and the
  libraries it uses is larger than 160 KiB. The limit was meant for the first prototype, and an ordinary plugin
  with some typed reads and writes reached it. The limit of 400 KiB for all PHP of a plugin is gone too.
- A call such as `Posts.find`, `Terms.forPost` or `apply` of the plugin's own filter works inside an object, such as
  `{first: Posts.find(Post, id), title: "Shelf"}`, also when the editor calls a route of the same class. Before, the
  build stopped with `Invalid_argument("List.map2")` and no position. Haxe itself still stops so at a `throw` that you
  write as a value in an object; the error now names the function and what to write.
- The commit hook no longer commits Haxe that Haxe Formatter 1.18.0 broke. A file whose markup the formatter would
  take apart stays as its author wrote it, and the commit stops and names the form to write.
- Ctrl-C in `wphx dev` stops a running build in every case. Before, a Ctrl-C that came between two steps of a build
  let it publish once more first.

### Release status

No artifact has been released and no compatibility claim has been made.
