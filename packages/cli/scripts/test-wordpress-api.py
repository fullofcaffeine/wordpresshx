#!/usr/bin/env python3
"""Check wordpresshx.api, the typed WordPress API for plugin code.

The API lives in project-api/wordpresshx/api/. Its public modules (Posts,
Post, PostDate, PostType, PostStatus, SiteInfo, and for the plugin's own
post types PostOf, PostList, PostListOptions, PostOrderBy, PostPart with its records, PostCreate, PostUpdate, PostRemoval, PostRefusal,
SortOrder, Term and Terms) use only Haxe types; the PHP backend is in wordpresshx.api._php,
compiled only for the PHP target. This script checks, with fixtures in
test/wordpress-api/:

1. Backend neutrality. Every public module types for the Haxe interpreter,
   where Haxe refuses the `php` package and the `#if php` backend does not
   exist; a fixture whose public function returns `php.NativeArray`,
   compiled the same way, fails. That alone does not cover a declaration
   that only the PHP compile sees, so the public types that Haxe's `-xml`
   writes for the target-less compile and for the PHP compile must be equal
   (their metadata and file names aside): no public signature differs by
   target, and none names a PHP type.
2. One signature in every compile. The fixtures type in the target-less
   compile that `wphx` and an editor run (`--no-output`, no `-php`),
   including an entry
   class named `Site`, as `wphx new` names it, that imports `SiteInfo`.
3. Wrong argument types are compile errors at the line that causes them; the
   line, the source text under the error and the message are written below
   by hand.
4. The markup package cannot use the API: the check that the reflaxe.php
   compile of the markup package runs (WordPress.rejectApiInMarkup) reports a
   positioned error at the markup code, both for a direct call and for a
   call of other project code that uses the API, which it names.
   test-plugin-markup.py checks it in the real markup compile, where it must
   come before reflaxe.php's own error.
5. Narrowing. apitest.Driver is compiled by the stock Haxe PHP target with a
   php-prefix, as the private runtime is, and run against harness.php, whose
   stand-ins return values of every wrong type, posts of other types and
   statuses, and drafts the user may or may not read. Its output and the
   calls it makes are written below by hand. It runs on the host's PHP and
   in the pinned PHP 7.4 and 8.4 images (docker/images.lock.json); a PHP
   notice or warning fails it. apitest.Reads, which it calls, reads the
   post type class apitest.Task and the taxonomy apitest.Topic with
   Posts.find, Posts.list and Terms.forPost, compiled with the plan's post
   types and taxonomies of planned-content.txt, as wphx compiles the private
   runtime; the WP_Query arguments of each option are written by hand below.
   apitest.Contents finds posts by a slug and a meta value, reads them without
   a permission check, and reads their content.
   apitest.Parts reads posts with their author, excerpt and featured image, and lists
   posts by an author and a parent. apitest.Lists reads posts by their IDs, without some
   posts, without pages, and of several statuses.
   apitest.Writes writes meta with Posts.update: every check comes before the
   first write, the sanitize callback runs once for each value, and a value
   that WordPress did not store is told from one that was stored already.
   apitest.Passed prints the posts that a hook passes and what `as` and `hasType` say of them.
   apitest.PostWrites creates, changes and removes posts, for a post type and
   a taxonomy that name their own capabilities; post-writes.expected.txt has
   each answer with the WordPress calls behind it.
   apitest.Fires fires the plugin's own hooks (wordpresshx.WordPress), whose
   filters answer with values of every type, and the PHP of four of its
   functions is written by hand below.
   apitest.HiddenReads is a program of its own, compiled as a plugin whose
   post type apitest.Task has `hiddenFromVisitors`: a published task is only
   for its author and for who may edit it.
6. Plans that differ from the source. apitest.PlannedRead is compiled for
   PHP with each plan of test/wordpress-api/planned, and with none; each
   fails at the read, by line, source text and message.

scripts/scaffold/test-plugin-queries.py checks the reads of core's posts and pages and of
post type classes in WordPress 7.0, and test-first-vertical.py those of the recipes, through
the Recipe Cards routes.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ElementTree
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
sys.path.insert(0, str(REPOSITORY / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

API = PACKAGE / "project-api"
# The class paths of the compile-time API: its own modules, and the reader of closed sets, which wphx packages from packages/build.
API_PATHS = ("-cp", str(API), "-cp", str(PACKAGE.parent / "build/src"))
FIXTURES = PACKAGE / "test/wordpress-api"
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): characters (?P<start>\d+)-(?P<end>\d+) : (?P<message>.*)$")

# case: (line, source text under the error range, message). Haxe's own
# messages for a value of the wrong type, an unknown field and an extra
# argument, and WordPressHx's for a function that is gone.
NEGATIVE_CASES: dict[str, tuple[int, str, str]] = {
    # The reads before Posts.find and Posts.list: the call shows the new form, with what was asked for.
    "OldGet": (7, "Posts.get(id)", "WPHX7925: `Posts.get` is gone. Fix: Write `Posts.find(Post, id)`, or `Posts.find(Page, id)` for a page."),
    "OldQuery": (
        7,
        "Posts.query({type: Page, status: Draft, limit: 2 * 3})",
        "WPHX7925: `Posts.query` is gone. Fix: Write `Posts.list(Page, {status: Draft, perPage: 2 * 3})`.",
    ),
    "OldQueryAll": (7, "Posts.query()", "WPHX7925: `Posts.query` is gone. Fix: Write `Posts.list(Post)`."),
    # The post type is not known here, so the message names both, and does not drop it.
    "OldQueryKind": (
        7,
        "Posts.query({type: kind, limit: 5})",
        "WPHX7925: `Posts.query` is gone. Fix: Write `Posts.list(Post, {perPage: 5})` or `Posts.list(Page, {perPage: 5})`, "
        "whichever `kind` says, such as in a `switch`.",
    ),
    "OldQueryValue": (
        8,
        "Posts.query(query)",
        "WPHX7925: `Posts.query` is gone. Fix: Write `Posts.list(Post, {perPage: 5})`, or `Posts.list(Page, ...)` for pages, "
        "with the options of `query` in the call; `limit` is `perPage`.",
    ),
    # A list does not count the posts that match, so it has no total to read.
    "ListTotal": (7, "total", "Array<wordpresshx.api.Post> has no field total"),
    "DateInText": (7, "return 'On ${post.date}, at ${post.id}.'", "wordpresshx.api._PostDate.PostDateInText should be String"),
    # A date is no text, so none is read on the wrong clock.
    "DateAsText": (7, "post.date", "wordpresshx.api.PostDate should be String"),
    "DateToMeta": (7, "return post.date", "wordpresshx.api.PostDate should be String"),
    "TextAsDate": (7, 'return "2027-01-05T09:00"', "String should be wordpresshx.api.PostDate"),
    "OldDate": (7, "dateGmt", "wordpresshx.api.Post has no field dateGmt"),
    "SiteInfoOption": (7, '"blogname"', "Too many arguments"),
    # PostStatus has no implicit conversion to String, so a misspelt status
    # name cannot silently never match.
    "StatusTypo": (7, 'post.status == "publised"', "String should be wordpresshx.api.PostStatus"),
}

# module: (line, message). LatestCard calls the API itself; ViaReader calls
# acme.site.Reader, ordinary plugin code outside the markup package that uses
# the API correctly, so the error is at ViaReader and names Reader's API use.
MARKUP_CASES: dict[str, tuple[int, str]] = {
    "LatestCard": (
        8,
        "WPHX7702: `acme.site.markup.LatestCard` uses `wordpresshx.api.Posts`, which reads WordPress, but code in the "
        "markup package only renders the values it is given. Fix: Call `wordpresshx.api.Posts` in a loader instead, and "
        "take what it returns as a parameter of the render function or intro.",
    ),
    "ViaReader": (
        6,
        "WPHX7702: `acme.site.markup.ViaReader` uses `acme.site.Reader`, which uses `wordpresshx.api.Posts` at line 8 of "
        "`acme.site.Reader`, but code in the markup package only renders the values it is given. Fix: Call "
        "`acme.site.Reader` in a loader instead, and take what it returns as a parameter of the render function or intro.",
    ),
    "ViaFinisher": (
        10,
        "WPHX7704: `acme.site.markup.ViaFinisher` uses `acme.site.Finisher`, which writes to WordPress with `Posts` at "
        "line 9 of `acme.site.Finisher`, but code in the markup package only renders the values it is given. Fix: Move the "
        "write out of the code that markup calls, to the action of a form, a write route or a hook callback.",
    ),
    "DateLine": (
        8,
        "WPHX7705: `acme.site.markup.DateLine` has a `PostDate` in a text, which would show the date in UTC. Fix: Let the loader "
        "give the markup a text of the date, such as a field `day: post.date.formatDate()` in the record that it returns.",
    ),
    "SaveTask": (
        10,
        "WPHX7704: `acme.site.markup.SaveTask` writes to WordPress with `Posts`, but code in the markup package only "
        "renders the values it is given. Fix: Move the write out of the code that markup calls, to the action of a form, a "
        "write route or a hook callback.",
    ),
    "FiresHook": (
        8,
        "WPHX7706: `acme.site.markup.FiresHook` fires a hook, but code in the markup package only renders the values it is "
        "given. Fix: Fire the hook in a loader or a hook callback, and give the markup what a filter returns as a value of the "
        "loader's record.",
    ),
    "ViaLabels": (
        6,
        "WPHX7706: `acme.site.markup.ViaLabels` uses `acme.site.Labels`, which fires a hook at line 10 of `acme.site.Labels`, "
        "but code in the markup package only renders the values it is given. Fix: Fire the hook in a loader or a hook "
        "callback, and give the markup what a filter returns as a value of the loader's record.",
    ),
}

# What apitest.Driver prints against harness.php, derived by hand from the
# stand-ins' values and the rules in Posts, PhpPosts and SiteInfo:
# - posts typed: of the 19 items, ID 3 is kept; '4' is a string; PHP_INT_MAX,
#   2147483648 and 0 are outside 1..2147483647, while 2147483647 is kept; ID 5
#   keeps its post with title and slug "" (an array and an int); ID 22, whose
#   title was unset, keeps its post with title ""; the post whose ID was unset
#   is dropped, with no PHP warning in either case; the
#   attachment, the trashed post, the custom type and the null type are
#   outside PostType or PostStatus; the draft 17 is dropped (read_post false)
#   and the private 9 kept (read_post true); a plain object, null, a string and
#   an int are not WP_Post objects.
# - perPage 500 reads 100 and perPage 0 reads 1.
# - posts private: the readable private 9 is kept, the draft 17 dropped.
# - find post: 7 is published; 8 has no post; 0 and -1 are not positive, so
#   get_post is not called; the revision 10, the attachment 11 and the custom
#   type 12 are outside PostType; the draft 13 is not readable; the future 14
#   is readable; the trashed 15 is outside PostStatus although read_post
#   would allow it.
# - The first post is read before the action setup_theme, so it has no link; get_permalink gives the others.
# - name is the stored text; the tagline stand-in returns the int 42, read
#   as "".
EXPECTED_OUTPUT = [
    'posts typed: [3|post|publish|Lemon <b>pancakes</b> & "syrup"|lemon||, 2147483647|post|publish|largest|l|https://example.test/?p=2147483647|, 5|post|publish|||https://example.test/?p=5|, 22|post|publish||y|https://example.test/?p=22|]',
    "pages draft over the limit: [30|page|draft|page draft|pd|https://example.test/?p=30|]",
    "posts private: [9|post|private|mine|m|https://example.test/?p=9|]",
    "find post 7: 7|post|publish|Seven|seven|https://example.test/?p=7|",
    "find post 8: null",
    "find post 0: null",
    "find post -1: null",
    "find post 10: null",
    "find post 11: null",
    "find post 12: null",
    "find post 13: null",
    "find post 14: 14|post|future|soon|s|https://example.test/?p=14|2026-12-18T09:30:00Z",
    "find post 15: null",
    "name: Harness & <Co>",
    "description: ",
    "heading: Harness & <Co>: ",
] + [
    # apitest.Reads: Posts.find, Posts.list and Terms.forPost against the same stand-ins, derived by
    # hand from harness.php and the rules in PostOf, PhpTypedReads and TypedReads. A task prints as
    # id|status|title|slug|link|date|due|done|estimate|pinned; the defaults are "", false, 1, true.
    # - find 50: every value stored in its canonical form; the date is post_date_gmt, with its zone.
    "find 50: 50|publish|Write <b>docs</b>|write-docs|https://example.test/?p=50|2026-12-18T09:30:00Z|Friday|true|42|false",
    # - find 51: a post of another type; 52: a draft the user may not read; 55: trashed; 0: not positive.
    "find 51: null",
    "find 52: null",
    # - find 53: a readable draft that nobody gave a date, so it has none, whose
    #   values have other forms: an array, 'yes', '042' and 'true' read as the defaults.
    "find 53: 53|draft|Mine|mine|https://example.test/?p=53||soon|false|1|true",
    # - find 54: no link (get_permalink false) and no date; no due row; true, the int 5 and the int 0.
    "find 54: 54|publish|No link|no-link|||soon|true|5|false",
    "find 55: null",
    "find 0: null",
    # - list default: 56 has a link of the wrong type, '' for false, '-7' and the int 1 for true; 57 has
    #   no date, the int 1 for true, an int outside Haxe's Int and false. The post, the plain object and
    #   the unreadable draft 61 are left out; found_posts 5 fills 3 pages of the 2 posts that a
    #   pre_get_posts action made the page size, as core REST counts them.
    "list default: [56|publish|Fifty-six|fifty-six||2026-12-01T08:00:00Z|x|false|-7|true, "
    "57|publish|Fifty-seven|fifty-seven|https://example.test/?p=57|||true|1|false] 5/3",
    # - list draft: posts that are not an array read as none; page 1 is not counted again.
    "list draft: [] 0/0",
    # - list past the end: page 3 is empty, and the count without the page finds 2 posts, 2 pages of 1.
    "list past the end: [] 2/2",
    # - list pinned: found_posts outside Haxe's Int reads as 0; '0' and '' are false, '2147483647' is the largest Int.
    "list pinned: [58|publish|Fifty-eight|fifty-eight|https://example.test/?p=58|2026-12-02T10:00:00Z|soon|false|2147483647|false] 0/0",
    # - list due: a date that is no `Y-m-d H:i:s` reads as none; '+5' is not canonical; no pinned row; a
    #   page size '3' in query_vars is not an int, so 11 posts are 2 pages of the 10 asked for.
    "list due: [59|publish|Fifty-nine|fifty-nine|https://example.test/?p=59|| Friday|false|1|true] 11/2",
    # - list empty slug: "" is no term filter, as null is: no tax_query, and the taxonomy is not looked up.
    "list empty slug: [] 0/0",
    # - Before init: the post type api_test_note and the taxonomy api_test_label are not registered, so
    #   nothing is read. A visitor's list of pending posts is empty without a query.
    "find note: null",
    # - the lists without a total: the page as it is, and no second query for a page past the end.
    "list, no total: 59|publish|Fifty-nine|fifty-nine|https://example.test/?p=59|| Friday|false|1|true",
    "list pages, no total: 0",
    "list note: 0 0/0",
    "list label: [] 0/0",
    "list visitor pending: [] 0/0",
    # - list post: the page 6 is of another type; the private 9 is readable, but the list is of published posts; 3 posts are 2 pages of 2.
    "list post: [3|post] 3/2",
    "find post 7: Seven",
    "find page 7: null",
    # - terms 50: the plain object is not a WP_Term, '7' is not an int id, an array name reads as "" and
    #   a string parent as 0. 54: false is no terms; 53: a WP_Error; 52: no post; 7: not an array.
    "terms 50: [5|Kitchen &amp; bath|kitchen|0, 6|Sub|sub|5, 8||x|0]",
    "terms 54: []",
    "terms 53: null",
    "terms 52: null",
    "terms post 7: []",
] + [
    # apitest.Contents: finds by a key, unchecked reads and content, derived by hand from harness.php and the rules in
    # PhpTypedReads.findBy and PhpPostContent. A task prints as id|status|slug.
    # - by due: 56 stores 'x' and 58 NULL, so they are not the task, whatever the query found; 50 stores 'Friday'.
    "by due: 50|private|fifty",
    # - by done: false is the field's default, which every post without a value reads, so it finds nothing.
    "by done: null",
    # - null, and text that is empty once WordPress sanitized it, find nothing, without a query.
    "by no estimate: null",
    "by an empty due: null",
    # - the field's default, once WordPress sanitized the value, is no key either.
    "by the default due: null",
    "by an empty slug: null",
    # - by slug: the draft 52 is not the user's to read, and 53 has another slug.
    "by slug: null",
    "by slug, unchecked: 52|draft|hidden",
    "page by slug: null",
    "note by slug: null",
    # - unchecked: the draft that the user may not read; the trash, another type and no ID as in find.
    "unchecked 52: 52|draft|hidden",
    "unchecked 55: null",
    "unchecked 51: null",
    "unchecked 0: null",
    "drafts: 0",
    # The public post that the query gives too is left out.
    "private posts: secret https://example.test/?p=17",
    "posts of no status: public",
    # Edit links are raw strings for the loader. An unreadable value, a wrong type or a post WordPress will not edit gives no link.
    "edit 50: https://example.test/edit/50",
    "edit 53: ",
    "edit 51: ",
    "edit 55: ",
    "edit 59: ",
    "edit 0: ",
    "edit -1: ",
    "edit 57: ",
    "no post: ",
    "core edit: ",
    "edit 54 threw: a link filter failed",
    "edit 54 threw: a link filter failed",
    # - stored: 50 is the user's to edit; 53 only to read; 51 is of another type.
    'stored 50: text \\ of "50"',
    "stored 53: null",
    "stored 51: null",
    "stored 0: null",
    'stored 53, unchecked: text \\ of "53"',
    "stored 55, unchecked: null",
    # - rendered 50: inside it, 50 again is null, 7 is rendered, and 50 is the global post again; 52 is not the user's to
    #   read; a filter answers an int for 53; 57 has a password.
    'rendered 50: text \\ of "50"[null|<p>text \\ of "7"</p>|50]',
    "rendered 52: null",
    "rendered 53: ",
    "rendered 57: null",
    # A filter that throws leaves nothing behind: the second time is no post inside itself.
    "rendered 54 threw: a block failed",
    "rendered 54 threw: a block failed",
    # Markup may print the content of 7, a post with a page of its own, but not that of a task, which has none, or a changed text.
    'own page <p>text \\ of "7"</p>: true',
    'own page text \\ of "50"[null|<p>text \\ of "7"</p>|50]: false',
    'own page <p>text \\ of "7"</p><script>: false',
    "own page : false",
] + [
    # apitest.Writes: Posts.update against the same stand-ins, derived by hand from harness.php and the rules in PostUpdate and
    # PhpTypedWrites. A task prints as updated|id|status|due|done|estimate|pinned.
    # - The stand-in for the sanitize callback of due trims, so the answer has the stored text, not the one given.
    "every field: updated|50|publish|O'Brien \\ \"24\"|false|-2147483648|true",
    "first row: updated|54|publish|Monday|true|5|false",
    # - WordPress answers false for a value that is stored already, which is no failure.
    "the same: updated|50|publish|O'Brien \\ \"24\"|false|-2147483648|true",
    "null: updated|50|publish|O'Brien \\ \"24\"|false|-2147483648|true",
    # - 53 is not the user's to edit; for 57 the user may not write estimate, so done stays true (the next line).
    "not the post: refused",
    "not one field: refused",
    "without the check: updated|57|publish||true|9|false",
    # - Another plugin's filter answers false for the estimate of 58: the write stops there.
    "stopped: failed",
    # - A post of another type, one in the trash, and no ID.
    "post 51: refused",
    "post 55: refused",
    "post 0: refused",
    "post 52: updated|52|draft|soon|true|1|true",
    # - Another plugin's filter that stores nothing, whatever it answers.
    "stopped, answering true: failed",
    "stopped, answering 0: failed",
    "database: failed",
    # - Another request added the row first: this one updates it.
    "two requests: updated|52|draft|soon|true|1|false",
    "no post: refused",
    "not registered: refused",
] + [
    # apitest.Parts, derived by hand from harness.php, PostPart and PostListOptions. A task prints as
    # id|author|parent|order|modified|due, a post as id|type|author|parent|order|modified, an image as id, URL, alt, size, HTML.
    # - 301: an excerpt of its own; the alternative text without tags, as wp_get_attachment_image reads it.
    'with all: 301|7|0|3|2026-12-20T10:00:00Z|soon by 7 Ada <b>L</b>, <p>Own <b>words</b></p>, '
    '90 https://example.test/jam-card.jpg A jar of "jam" 300x200 <img 301 card>',
    # - 302: a deleted user, a password that nobody gave, and a PDF; the last save on the site's clock, six hours behind UTC.
    "with all: 302|99|0|-2|2026-12-20T10:00:00Z|soon by nobody, no excerpt, no image",
    "with all: 303|0|0|0||soon by nobody, <p>words of 303</p>, no image",
    # - 305: numbers outside Haxe's Int or of other types read as 0; 306: a name that is no text.
    "with a total: 305|post|0|0|0| by nobody, 306|post|8|0|0|2026-12-20T10:00:00Z by 8  4/2",
    "drafts: soon 92 https://example.test/drawing.svg  0x0 <img 307 large>",
    "find 301: 301|7|0|3|2026-12-20T10:00:00Z|soon by 7 Ada <b>L</b>, "
    '90 https://example.test/jam-full.jpg A jar of "jam" 300x200 <img 301 full>',
    "find 55: null",
    # - 304: the excerpt inside its own content is null.
    "find 304: 304|page|8|12|1|2026-12-20T10:00:00Z <p>words of 304 [no excerpt]</p>",
    # - a null ID, and an author whom nobody can be, find nothing, without a query.
    "no author: 0",
    "no parent: 0",
    "no author, unchecked: 0",
    "the author 0: 0",
    "below 301: 302|99|0|-2|2026-12-20T10:00:00Z|soon no excerpt",
    "find 302: 302|99|0|-2|2026-12-20T10:00:00Z|soon by nobody",
    # - markup may print the image that WordPress made, but no other text, and it filters an excerpt.
    "own page <img 301 card>: true",
    "own page <img 301 card onerror>: false",
    "own page <p>Own <b>words</b></p>: false",
    # The plugin's own filters: harness.php answers by the value. A result of another type leaves the value.
    "caption unheard: unheard",
    "caption html: <b>html</b>",
    "caption null: null",
    "caption int: int",
    "caption array: array",
    "caption object: object",
    # 20, '-30' as its Int, then '040', ' 5', the largest Int, and values beyond it or of other types.
    "limit 1: 1",
    "limit 2: 20",
    "limit 3: -30",
    "limit 4: 4",
    "limit 5: 5",
    "limit 6: 2147483647",
    "limit 7: 7",
    "limit 8: 8",
    "limit 9: 9",
    "limit 10: 10",
    "limit 11: 11",
    "limit 12: 12",
    # true became false; 0 is no Bool.
    "visible: false false",
    "nested: <b>html</b> after html 4 x",
    "nested later: <b>html</b>",
    "caption throws threw: a callback failed",
    "caption report throws threw: an error handler threw",
    "caption null: null",
] + [
    # apitest.Lists, derived by hand from harness.php and PostListOptions: the IDs of the posts, then total/pages. The stand-in
    # answers what harness.php gives for each query, so what a list asks for is in EXPECTED_LIST_CALLS.
    "ids: 303, 301",
    # - All of them are one page.
    "ids, with the total: 303, 301 2/1",
    "ids without some, a page: 301 5/5",
    "without one: 302",
    "without none: 303",
    "ids by title: 302",
    "no ids: ",
    "no ids, all: ",
    "no ids, unchecked: ",
    "only ids of nothing: ",
    "all of the ids left out: ",
    "null ids: ",
    "no status:  0/0",
    "no status, unchecked: ",
    "all: 301, 302, 303",
    "all, unchecked: 301, 307",
    "two statuses: 307, 301",
    "two statuses, a visitor: 301",
    "no public status, a visitor: ",
    "three statuses, past the end:  4/1",
    # - 17 is pending, and the user may not read it.
    "all of two statuses: 307",
    # - The stand-in counts 9, which must not be told.
    "filters suppressed:  0/0",
    "filters suppressed, past the end:  0/0",
    # - The published 301 is not what the list asked for.
    "another status: 307",
    "another status than several: 307",
    "a page of another status: ",
] + [
    # apitest.Choices: a stored word reads as its constant when it is exactly that word. Other letter case, a space, an array,
    # an empty text, an unknown word, no row (407) and a bool read as the default. The lists after the first show the posts
    # that harness.php gives, so what each asks for is in EXPECTED_CHOICE_CALLS.
    "level read: 401 High Book, 402 Low Book, 403 Low Book, 404 Low Book, 405 Low Book, 406 Low Book, 407 Low Book, 408 Middle Book, 409 Low Book",
    "level low: 407 Low Book",
    "level high: 401 High Book",
    "level null: 408 Middle Book",
    "the only kind: 409 Low Book",
    # - The default is no key, as for the other fields.
    "found by the default level: null",
    # apitest.Passed: a post prints as id|type|status name|status|title|slug|content|excerpt|date|modified|author|parent|order, with
    # the texts that the hook passed, tags and all. The author and the parent are 7 and 0 where harness.php sets none.
    """passed task: 420|api_test_task|publish|publish|Fix <script>x</script> &amp; "go"|fix|<!-- wp:html --><script>x</script><!-- /wp:html -->|"""
    "It's <b>short</b>|2026-12-01T08:00:00Z|2026-12-02T08:00:00Z|8|419|3",
    """  a task: 420|publish|Fix <script>x</script> &amp; "go"|fix|https://example.test/?p=420|2026-12-01T08:00:00Z|Friday|false|1|true|8|419|3|2026-12-02T08:00:00Z""",
    "  a blog post: false, types: true false false",
    # A draft has no date, although its site date is the one of its last save.
    "passed draft: 421|api_test_task|draft|draft|Mine||||||7|0|0",
    "  a task: 421|draft|Mine||https://example.test/?p=421||soon|false|1|true|7|0|0|",
    "  a blog post: false, types: true false false",
    # Outside PostStatus: no PostOf, but the type is known.
    "passed trash: 422|api_test_task|trash|null|Gone|gone__trashed|||||7|0|0",
    "  a blog post: false, types: true false false",
    "passed new: 423|api_test_task|auto-draft|null|Auto Draft||||||7|0|0",
    "  a blog post: false, types: true false false",
    "passed page: 424|page|private|private|About|about|||||7|0|0",
    "  a page: 424|page|private|About|https://example.test/?p=424",
    "  a blog post: false, types: false true false",
    # Values of other types read as "" and 0, without a PHP warning.
    "passed odd: 425|||null|||||||0|0|0",
    "  a blog post: false, types: false false false",
    # A post whose texts WordPress escaped for a form has the stored ones; a proposed slug is the one that the hook passed.
    "passed edited: 426|api_test_task|publish|publish|AT&T <b>|at-t|text \\ of \"426\"|A & T|||7|0|0",
    "  a task: 426|publish|AT&T <b>|at-t|https://example.test/?p=426||soon|false|1|true|7|0|0|",
    "  a blog post: false, types: true false false",
    "passed sample: 426|api_test_task|publish|publish|AT&amp;T &lt;b&gt;|proposal|&lt;p&gt;AT&amp;T&lt;/p&gt;|A &amp; T|||7|0|0",
    "  a task: 426|publish|AT&amp;T &lt;b&gt;|proposal|https://example.test/?p=426||soon|false|1|true|7|0|0|",
    "  a blog post: false, types: true false false",
    # Nobody stores this one any more.
    "passed removed: 427|api_test_task|publish|publish|AT&amp;T &lt;b&gt;|proposal|&lt;p&gt;AT&amp;T&lt;/p&gt;|A &amp; T|||7|0|0",
    "  a task: 427|publish|AT&amp;T &lt;b&gt;|proposal|https://example.test/?p=427||soon|false|1|true|7|0|0|",
    "  a blog post: false, types: true false false",
    # A link filter that reads its own post finds no link there, and the read outside gets the whole link. 433 is another post.
    "link of 430: https://example.test/?p=430[linked ]",
    "link of 431: https://example.test/?p=431[linked ]{https://example.test/?p=433[linked ]}",
    "link of 432 threw: no address",
    "link of 432: https://example.test/?p=432[linked ]",
]


def fired(hook: str, *arguments: object) -> list[object]:
    return ["apply_filters", [f"api_test_{hook}", *arguments]]


def refused_result(hook: str, found: str, expected: str) -> list[object]:
    message = f"A callback of the filter api_test_{hook} returned a value of the type {found}, not {expected}. The value before the filter is used."
    return ["_doing_it_wrong", ["apply_filters", message, ""]]


def refused_limit(value: int, found: str) -> list[list[object]]:
    return [fired("limit", value), refused_result("limit", found, "an int from -2147483648 to 2147483647")]


# The calls of apitest.Fires, written by hand: `price` passes twice its count. Inside the report of a null, a listener
# fires the filter again, whose second null is not reported.
EXPECTED_FIRE_CALLS = [
    fired("caption", "unheard", 6, True),
    fired("caption", "html", 6, True),
    fired("caption", "null", 6, True),
    refused_result("caption", "NULL", "a string"),
    fired("caption", "null", 2, True),
    ["inside", ["null"]],
    fired("caption", "int", 6, True),
    refused_result("caption", "integer", "a string"),
    fired("caption", "array", 6, True),
    refused_result("caption", "array", "a string"),
    fired("caption", "object", 6, True),
    refused_result("caption", "object", "a string"),
    fired("limit", 1),
    fired("limit", 2),
    fired("limit", 3),
    *refused_limit(4, "string"),
    *refused_limit(5, "string"),
    fired("limit", 6),
    *refused_limit(7, "integer"),
    *refused_limit(8, "string"),
    *refused_limit(9, "double"),
    *refused_limit(10, "boolean"),
    *refused_limit(11, "NULL"),
    *refused_limit(12, "string"),
    fired("visibility", True),
    fired("visibility", False),
    refused_result("visibility", "integer", "a bool"),
    ["do_action", ["api_test_saved", 7, "O'Neil \\ $id"]],
    ["do_action", ["api_test_ready"]],
    fired("caption", "html", 1, False),
    fired("caption", "<b>html</b>", 4, True),
    # The arguments' own filters first: 20 for 2, false for true.
    fired("limit", 2),
    fired("visibility", True),
    fired("caption", "html", 20, False),
    fired("caption", "throws", 0, True),
    fired("caption", "report throws", 0, True),
    refused_result("caption", "boolean", "a string"),
    # The report that threw does not silence the next one.
    fired("caption", "null", 0, True),
    refused_result("caption", "NULL", "a string"),
    fired("caption", "null", 2, True),
    ["inside", ["null"]],
]

# What the PHP compile writes for the functions of apitest.Fires that only fire a hook, without comments: ordinary
# calls of do_action and apply_filters with the literal name, and the check of the result around a filter.
EXPECTED_FIRE_PHP = {
    "price ($label, $count)": [
        "$wphxValue = $label;",
        'return PhpHooks::text("api_test_caption", $wphxValue, \\apply_filters("api_test_caption", $wphxValue, $count * 2, true));',
    ],
    "limited ($count)": [
        "$wphxValue = $count;",
        'return PhpHooks::integer("api_test_limit", $wphxValue, \\apply_filters("api_test_limit", $wphxValue));',
    ],
    "visible ($shown)": [
        "$wphxValue = $shown;",
        'return PhpHooks::flag("api_test_visibility", $wphxValue, \\apply_filters("api_test_visibility", $wphxValue));',
    ],
    "announce ($id)": [
        '\\do_action("api_test_saved", $id, "O\'Neil \\\\ \\$id");',
        '\\do_action("api_test_ready");',
    ],
}


def task_query(**args: object) -> list[object]:
    """The WP_Query of Posts.listWithTotal for api_test_task: its arguments, with WordPress's own defaults written out."""
    base: dict[str, object] = {
        "post_type": "api_test_task",
        "post_status": "publish",
        "posts_per_page": 10,
        "paged": 1,
        "orderby": {"date": "DESC", "ID": "DESC"},
        "ignore_sticky_posts": True,
        "no_found_rows": False,
        "suppress_filters": False,
    }
    base.update(args)
    return ["WP_Query", [{key: value for key, value in base.items() if value is not None}]]


def meta_reads(post_id: int) -> list[list[object]]:
    """The four meta reads of one task, in the order of the class's fields."""
    return [["get_metadata_raw", ["post", post_id, key, True]] for key in ("_api_test_due", "_api_test_done", "_api_test_estimate", "api_pinned")]


def done_is(values: list[str], or_missing: bool) -> object:
    clause = {"key": "_api_test_done", "value": values, "compare": "IN", "type": "BINARY"}
    return {"relation": "OR", "0": clause, "1": {"key": "_api_test_done", "compare": "NOT EXISTS"}} if or_missing else [clause]


TASK_TYPE = ["post_type_exists", ["api_test_task"]]
CORE_POST = ["post_type_exists", ["post"]]
TOPIC_TAXONOMY = ["taxonomy_exists", ["api_test_topic"]]
USER = ["get_current_user_id", []]
FIND_50 = [TASK_TYPE, ["get_post", [50]], ["get_permalink", [50]], *meta_reads(50)]
FIND_52 = [TASK_TYPE, ["get_post", [52]], ["current_user_can", ["read_post", 52]]]
FIND_53 = [
    TASK_TYPE,
    ["get_post", [53]],
    ["current_user_can", ["read_post", 53]],
    ["get_permalink", [53]],
    *meta_reads(53),
]
FIND_54 = [TASK_TYPE, ["get_post", [54]], ["get_permalink", [54]], *meta_reads(54)]
PAST_THE_END = {
    "post_status": "private",
    "posts_per_page": 1,
    "paged": 3,
    "orderby": {"menu_order": "DESC", "ID": "DESC"},
    "perm": "readable",
    "meta_query": [{"key": "_api_test_estimate", "value": ["7"], "compare": "IN", "type": "BINARY"}],
}

# The calls of apitest.Reads, in order, after those of the other reads.
EXPECTED_READ_CALLS = [
    *FIND_50,
    TASK_TYPE,
    ["get_post", [51]],
    *FIND_52,
    *FIND_53,
    *FIND_54,
    TASK_TYPE,
    ["get_post", [55]],
    TASK_TYPE,
    task_query(),
    ["get_permalink", [56]],
    *meta_reads(56),
    ["get_permalink", [57]],
    *meta_reads(57),
    ["current_user_can", ["read_post", 61]],
    TASK_TYPE,
    TOPIC_TAXONOMY,
    USER,
    task_query(
        post_status="draft",
        posts_per_page=100,
        orderby={"title": "ASC", "ID": "ASC"},
        perm="editable",
        s="soup",
        tax_query=[{"taxonomy": "api_test_topic", "field": "slug", "terms": ["kitchen"]}],
        # false is the default, so a task with no stored value matches too.
        meta_query=done_is(["0", ""], True),
    ),
    TASK_TYPE,
    USER,
    task_query(**PAST_THE_END),
    # The count: no page, only ids, one post per page, no caches (WP_REST_Posts_Controller::get_items).
    task_query(**{**PAST_THE_END, "paged": None, "fields": "ids", "update_post_meta_cache": False, "update_post_term_cache": False}),
    TASK_TYPE,
    task_query(
        meta_query={
            "relation": "OR",
            "0": {"key": "api_pinned", "value": ["1"], "compare": "IN", "type": "BINARY"},
            "1": {"key": "api_pinned", "compare": "NOT EXISTS"},
        }
    ),
    ["get_permalink", [58]],
    *meta_reads(58),
    # The value as it is written, with its space: WordPress trims a value compared with '=', not with IN.
    TASK_TYPE,
    task_query(paged=2, meta_query=[{"key": "_api_test_due", "value": [" Friday"], "compare": "IN", "type": "BINARY"}]),
    ["get_permalink", [59]],
    *meta_reads(59),
    TASK_TYPE,
    task_query(posts_per_page=3),
    ["post_type_exists", ["api_test_note"]],
    TASK_TYPE,
    task_query(
        posts_per_page=1, paged=2, no_found_rows=True, meta_query=[{"key": "_api_test_due", "value": [" Friday"], "compare": "IN", "type": "BINARY"}]
    ),
    ["get_permalink", [59]],
    *meta_reads(59),
    ["post_type_exists", ["page"]],
    task_query(post_type="page", paged=3, no_found_rows=True),
    ["post_type_exists", ["api_test_note"]],
    TASK_TYPE,
    ["taxonomy_exists", ["api_test_label"]],
    TASK_TYPE,
    USER,
    ["post_type_exists", ["post"]],
    TOPIC_TAXONOMY,
    task_query(
        post_type="post", posts_per_page=2, s="", tax_query=[{"taxonomy": "api_test_topic", "field": "slug", "terms": ["news"]}]
    ),
    # A page is read into its record before the check that a post was asked for.
    ["get_permalink", [3]],
    ["get_permalink", [6]],
    ["current_user_can", ["read_post", 9]],
    ["get_permalink", [9]],
    ["get_post", [7]],
    ["get_permalink", [7]],
    ["get_post", [7]],
    ["get_permalink", [7]],
    *FIND_50,
    TOPIC_TAXONOMY,
    ["get_post", [50]],
    ["get_the_terms", [50, "api_test_topic"]],
    *FIND_54,
    TOPIC_TAXONOMY,
    ["get_post", [54]],
    ["get_the_terms", [54, "api_test_topic"]],
    *FIND_53,
    TOPIC_TAXONOMY,
    ["get_post", [53]],
    ["current_user_can", ["read_post", 53]],
    ["get_the_terms", [53, "api_test_topic"]],
    *FIND_52,
    TOPIC_TAXONOMY,
    ["get_post", [7]],
    ["get_the_terms", [7, "api_test_topic"]],
]



def key_query(**args: object) -> list[object]:
    """The WP_Query of Posts.find by a slug or a meta value: every status in PostStatus, the oldest post first."""
    base = {
        "post_type": "api_test_task",
        "post_status": ["publish", "future", "draft", "pending", "private"],
        "posts_per_page": 100,
        "orderby": {"ID": "ASC"},
        "ignore_sticky_posts": True,
        "no_found_rows": True,
        "suppress_filters": True,
    }
    return ["WP_Query", [{**base, **args}]]


def unchecked(**args: object) -> list[object]:
    """The WP_Query of Posts.listWithoutPermissionCheck: no `perm`, and no SQL filters."""
    return task_query(perm="", suppress_filters=True, no_found_rows=True, **args)


def stored(post_id: int, key: str) -> list[object]:
    return ["get_metadata_raw", ["post", post_id, key, True]]


TASK_VIEWABLE = ["is_post_type_viewable", ["api_test_task"]]


def the_content(post_id: int) -> list[object]:
    return ["apply_filters", ["the_content", f'text \\ of "{post_id}"', post_id]]


def record(post_id: int) -> list[list[object]]:
    """The calls that read a task without a date into its record."""
    return [["get_permalink", [post_id]], *meta_reads(post_id)]


DRAFTS = {"post_status": "draft", "posts_per_page": 5, "paged": 2}
# The calls of apitest.Contents, in order, after those of apitest.Reads.
EXPECTED_CONTENT_CALLS = [
    TASK_TYPE,
    ["sanitize", ["_api_test_due", " Friday "]],
    key_query(meta_query=[{"key": "_api_test_due", "value": ["Friday"], "compare": "IN", "type": "BINARY"}]),
    stored(56, "_api_test_due"),
    stored(58, "_api_test_due"),
    stored(50, "_api_test_due"),
    *record(50),
    TASK_TYPE,
    ["sanitize", ["_api_test_done", "0"]],
    ["sanitize", ["_api_test_done", ""]],
    TASK_TYPE,
    TASK_TYPE,
    ["sanitize", ["_api_test_due", "  "]],
    TASK_TYPE,
    ["sanitize", ["_api_test_due", " soon "]],
    TASK_TYPE,
    ["sanitize_title", [" "]],
    TASK_TYPE,
    ["sanitize_title", ["Hidden"]],
    key_query(suppress_filters=False, post_name__in=["hidden"]),
    ["current_user_can", ["read_post", 52]],
    ["current_user_can", ["read_post", 53]],
    TASK_TYPE,
    ["sanitize_title", ["Hidden"]],
    key_query(post_name__in=["hidden"]),
    *record(52),
    ["post_type_exists", ["page"]],
    ["sanitize_title", ["about"]],
    key_query(post_type="page", suppress_filters=False, post_name__in=["about"]),
    ["current_user_can", ["read_post", 6]],
    ["post_type_exists", ["api_test_note"]],
    TASK_TYPE,
    ["get_post", [52]],
    *record(52),
    TASK_TYPE,
    ["get_post", [55]],
    TASK_TYPE,
    ["get_post", [51]],
    TASK_TYPE,
    unchecked(**DRAFTS),
    ["post_type_exists", ["post"]],
    unchecked(post_type="post", post_status="private"),
    ["get_permalink", [17]],
    ["post_type_exists", ["post"]],
    unchecked(post_type="post", post_status="publish"),
    ["get_permalink", [16]],
    # Only the current post of the right type and status reaches get_edit_post_link. The filter on 50 cannot re-enter it.
    ["get_post", [50]],
    ["get_edit_post_link", [50, "raw"]],
    ["current_user_can", ["edit_post", 50]],
    ["get_post", [53]],
    ["get_edit_post_link", [53, "raw"]],
    ["current_user_can", ["edit_post", 53]],
    ["get_post", [51]],
    ["get_post", [55]],
    ["get_post", [59]],
    ["get_post", [57]],
    ["get_edit_post_link", [57, "raw"]],
    ["current_user_can", ["edit_post", 57]],
    ["get_post", [7]],
    ["get_permalink", [7]],
    ["get_post", [7]],
    ["get_edit_post_link", [7, "raw"]],
    ["current_user_can", ["edit_post", 7]],
    ["get_post", [54]],
    ["get_edit_post_link", [54, "raw"]],
    ["current_user_can", ["edit_post", 54]],
    ["get_post", [54]],
    ["get_edit_post_link", [54, "raw"]],
    ["current_user_can", ["edit_post", 54]],
    # storedContent: who may edit the post, not who may read it.
    ["get_post", [50]],
    TASK_TYPE,
    ["current_user_can", ["edit_post", 50]],
    ["get_post", [53]],
    TASK_TYPE,
    ["current_user_can", ["edit_post", 53]],
    ["get_post", [51]],
    ["get_post", [53]],
    TASK_TYPE,
    ["get_post", [55]],
    # renderedContent of 50, with the reads of its blocks inside, and 50 as the global post again after 7.
    ["get_post", [50]],
    TASK_TYPE,
    ["post_password_required", [50]],
    ["setup_postdata", [50]],
    the_content(50),
    ["get_post", [50]],
    TASK_TYPE,
    ["get_post", [7]],
    ["get_permalink", [7]],
    ["get_post", [7]],
    ["post_type_exists", ["post"]],
    ["post_password_required", [7]],
    ["setup_postdata", [7]],
    the_content(7),
    ["setup_postdata", [50]],
    ["is_post_type_viewable", ["post"]],
    TASK_VIEWABLE,
    ["get_post", [52]],
    ["current_user_can", ["read_post", 52]],
    ["get_post", [53]],
    ["current_user_can", ["read_post", 53]],
    TASK_TYPE,
    ["post_password_required", [53]],
    ["setup_postdata", [53]],
    the_content(53),
    TASK_VIEWABLE,
    ["get_post", [57]],
    TASK_TYPE,
    ["post_password_required", [57]],
    *[call for _ in range(2) for call in (
        ["get_post", [54]],
        TASK_TYPE,
        ["post_password_required", [54]],
        ["setup_postdata", [54]],
        the_content(54),
    )],
]


def written(post_id: int, key: str, slashed: str, given: str, first: bool = False, stored_already: bool = False) -> list[list[object]]:
    """One write: whether the post has a row, the write with slashed text, the one run of the sanitize callback on the text
    itself and, when WordPress answers false, the stored value again."""
    row = ["metadata_exists", ["post", post_id, key]]
    read = ["get_metadata_raw", ["post", post_id, key, True]]
    write = ["add_post_meta", [post_id, key, slashed, True]] if first else ["update_post_meta", [post_id, key, slashed]]
    return [row, write, ["sanitize", [key, given]], *([read] if stored_already else [])]


def may(post_id: int, *keys: str) -> list[list[object]]:
    """The checks before the first write: the post, then each key given."""
    return [["current_user_can", ["edit_post", post_id]], *(["current_user_can", ["edit_post_meta", post_id, key]] for key in keys)]


def answered(post_id: int) -> list[list[object]]:
    """The post read again after the writes."""
    return [["get_post", [post_id]], ["get_permalink", [post_id]], *meta_reads(post_id)]


DUE, DONE, ESTIMATE, PINNED = "_api_test_due", "_api_test_done", "_api_test_estimate", "api_pinned"
# The calls of apitest.Writes, in order, after those of the reads.
EXPECTED_WRITE_CALLS = [
    TASK_TYPE,
    ["get_post", [50]],
    *may(50, DUE, DONE, ESTIMATE, PINNED),
    *written(50, DUE, "  O\\'Brien \\\\ \\\"24\\\" ", "  O'Brien \\ \"24\" "),
    *written(50, DONE, "0", "0"),
    *written(50, ESTIMATE, "-2147483648", "-2147483648"),
    *written(50, PINNED, "1", "1"),
    *answered(50),
    TASK_TYPE,
    ["get_post", [54]],
    *may(54, DUE),
    *written(54, DUE, "Monday", "Monday", first=True),
    *answered(54),
    TASK_TYPE,
    ["get_post", [50]],
    *may(50, DUE, ESTIMATE),
    *written(50, DUE, "O\\'Brien \\\\ \\\"24\\\"", "O'Brien \\ \"24\"", stored_already=True),
    *written(50, ESTIMATE, "-2147483648", "-2147483648", stored_already=True),
    *answered(50),
    # A null value is neither asked about nor written.
    TASK_TYPE,
    ["get_post", [50]],
    *may(50),
    *answered(50),
    TASK_TYPE,
    ["get_post", [53]],
    *may(53),
    # done is allowed and estimate is not: no write at all.
    TASK_TYPE,
    ["get_post", [57]],
    *may(57, DONE, ESTIMATE),
    TASK_TYPE,
    ["get_post", [57]],
    *written(57, ESTIMATE, "9", "9"),
    *answered(57),
    TASK_TYPE,
    ["get_post", [58]],
    *may(58, DUE, ESTIMATE, DONE),
    *written(58, DUE, "Tuesday", "Tuesday"),
    *written(58, ESTIMATE, "3", "3", stored_already=True),
    TASK_TYPE,
    ["get_post", [51]],
    TASK_TYPE,
    ["get_post", [55]],
    TASK_TYPE,
    ["get_post", [52]],
    *written(52, DONE, "1", "1", first=True),
    *answered(52),
    TASK_TYPE,
    ["get_post", [54]],
    *may(54, PINNED),
    *written(54, PINNED, "1", "1", stored_already=True),
    TASK_TYPE,
    ["get_post", [52]],
    *written(52, ESTIMATE, "3", "3", first=True, stored_already=True),
    TASK_TYPE,
    ["get_post", [58]],
    *may(58, DONE),
    *written(58, DONE, "1", "1", stored_already=True),
    TASK_TYPE,
    ["get_post", [52]],
    *written(52, PINNED, "0", "0", first=True),
    ["wp_cache_delete", [52, "post_meta"]],
    ["metadata_exists", ["post", 52, PINNED]],
    *written(52, PINNED, "0", "0"),
    *answered(52),
    ["post_type_exists", ["api_test_linked"]],
]


def image(post_id: int, attachment_id: int, size: str) -> list[list[object]]:
    """The calls for one featured image: its tag, and its alternative text."""
    return [["get_the_post_thumbnail", [post_id, size]], ["get_metadata_raw", ["post", attachment_id, "_wp_attachment_image_alt", True]]]


def excerpt(post_id: int, stored: str, rendered: str) -> list[list[object]]:
    """The calls that render one excerpt; the content of a post without one is WordPress's own affair."""
    return [
        ["get_post", [post_id]],
        ["post_password_required", [post_id]],
        ["setup_postdata", [post_id]],
        ["apply_filters", ["get_the_excerpt", stored, post_id]],
        ["apply_filters", ["the_excerpt", rendered, post_id]],
    ]


RECORD_302 = [["get_permalink", [302]], ["get_gmt_from_date", ["2026-12-20 04:00:00"]], *meta_reads(302)]
NAME_OF_7 = ["get_the_author_meta", ["display_name", 7]]
# The calls of apitest.Parts, in order, after those of apitest.Writes.
EXPECTED_PART_CALLS = [
    TASK_TYPE,
    task_query(author=7, post_parent=0, no_found_rows=True, orderby={"modified": "DESC", "ID": "DESC"}),
    *record(301),
    *RECORD_302,
    *record(303),
    # The users of all the posts at once, and their images at once; 303 has neither.
    ["cache_users", [[7, 99]]],
    ["_prime_post_caches", [[90, 91], False, True]],
    NAME_OF_7,
    *excerpt(301, "Own <b>words</b>", "Own <b>words</b>"),
    *image(301, 90, "card"),
    ["get_userdata", [99]],
    ["get_post", [302]],
    ["post_password_required", [302]],
    *excerpt(303, "", "words of 303"),
    CORE_POST,
    task_query(post_type="post", posts_per_page=2, paged=2),
    ["get_permalink", [305]],
    ["get_permalink", [306]],
    # An ID outside Haxe's Int is no user.
    ["cache_users", [[8]]],
    ["get_the_author_meta", ["display_name", 8]],
    TASK_TYPE,
    unchecked(post_status="draft"),
    *record(307),
    ["_prime_post_caches", [[92], False, True]],
    *image(307, 92, "large"),
    # One post needs nothing read before.
    TASK_TYPE,
    ["get_post", [301]],
    *record(301),
    *image(301, 90, "full"),
    NAME_OF_7,
    TASK_TYPE,
    ["get_post", [55]],
    ["post_type_exists", ["page"]],
    ["get_post", [304]],
    ["get_permalink", [304]],
    *excerpt(304, "", "words of 304 [no excerpt]")[:4],
    # The block in the content of 304.
    ["post_type_exists", ["page"]],
    ["get_post", [304]],
    ["get_permalink", [304]],
    ["get_post", [304]],
    excerpt(304, "", "words of 304 [no excerpt]")[4],
    # No query for a null ID or the author 0.
    TASK_TYPE,
    task_query(post_parent=301, no_found_rows=True),
    *RECORD_302,
    # WordPress reads the author of a post whose excerpt it renders.
    ["cache_users", [[99]]],
    ["get_post", [302]],
    ["post_password_required", [302]],
    # No second get_userdata for a user who is gone.
    TASK_TYPE,
    ["get_post", [302]],
    *RECORD_302,
]

RECORD = {301: record(301), 302: RECORD_302, 303: record(303), 307: record(307)}
# A list without pages.
ALL = {"posts_per_page": -1, "nopaging": True, "paged": None}
EDIT_OTHERS = ["current_user_can", ["edit_others_tasks"]]
READ_PRIVATE = ["current_user_can", ["read_private_tasks"]]
PAST_THREE = {"post_status": ["publish", "draft", "private"], "paged": 9}


def condition(sql: str) -> list[object]:
    """The filter of the conditions adds this one, and nothing for a query inside this one."""
    return ["posts_where", [f" AND 1=1 AND ({sql})", " AND 2=2"]]


PAST_CONDITION = condition(
    "site_posts.post_status IN ('publish', 'draft') OR (site_posts.post_author = 7 AND site_posts.post_status IN ('private'))"
)
OPEN_CONDITION = condition("(site_posts.post_author = 7 AND site_posts.post_status IN ('draft', 'pending'))")
COUNTING = {"posts_per_page": 1, "paged": None, "fields": "ids", "update_post_meta_cache": False, "update_post_term_cache": False}


# The calls of apitest.Lists, in order, after those of apitest.Parts.
EXPECTED_LIST_CALLS = [
    # Every ID, not only 10 of them, in the order given; 0 and -301 are no IDs.
    TASK_TYPE,
    task_query(**ALL, no_found_rows=True, orderby="post__in", post__in=[303, 301, 303]),
    *RECORD[303],
    *RECORD[301],
    TASK_TYPE,
    task_query(**ALL, orderby="post__in", post__in=[303, 301]),
    *RECORD[303],
    *RECORD[301],
    # The IDs without those of `exclude`, in the pages that the call asks for.
    TASK_TYPE,
    task_query(posts_per_page=1, paged=2, orderby="post__in", post__in=[301, 302]),
    *RECORD[301],
    TASK_TYPE,
    task_query(no_found_rows=True, post__not_in=[301]),
    *RECORD[302],
    TASK_TYPE,
    task_query(no_found_rows=True),
    *RECORD[303],
    TASK_TYPE,
    task_query(**ALL, no_found_rows=True, orderby={"title": "ASC", "ID": "ASC"}, post__in=[302]),
    *RECORD[302],
    # No query for a list of no IDs; for one of no status, only the type is looked up.
    TASK_TYPE,
    TASK_TYPE,
    TASK_TYPE,
    task_query(**ALL, no_found_rows=True, orderby={"menu_order": "ASC", "ID": "ASC"}, post_parent=0),
    *RECORD[301],
    *RECORD[302],
    *RECORD[303],
    TASK_TYPE,
    unchecked(**ALL, post_status=["draft", "publish"]),
    *RECORD[301],
    *RECORD[307],
    # A user who may edit the drafts of others gets the posts of both statuses from everybody, and of no other status.
    TASK_TYPE,
    USER,
    EDIT_OTHERS,
    task_query(no_found_rows=True, post_status=["draft", "publish"]),
    condition("site_posts.post_status IN ('draft', 'publish')"),
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
    *RECORD[301],
    # A visitor gets the published ones, and no query for drafts and pending posts.
    TASK_TYPE,
    USER,
    task_query(no_found_rows=True),
    *RECORD[301],
    TASK_TYPE,
    USER,
    USER,
    # The count of a page past the last has the same condition as the page.
    TASK_TYPE,
    USER,
    USER,
    EDIT_OTHERS,
    READ_PRIVATE,
    USER,
    task_query(**PAST_THREE),
    PAST_CONDITION,
    EDIT_OTHERS,
    READ_PRIVATE,
    USER,
    task_query(**{**PAST_THREE, **COUNTING}),
    PAST_CONDITION,
    TASK_TYPE,
    USER,
    USER,
    EDIT_OTHERS,
    EDIT_OTHERS,
    USER,
    task_query(**ALL, no_found_rows=True, post_status=["draft", "pending"]),
    OPEN_CONDITION,
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
    ["current_user_can", ["read_post", 17]],
    # Suppressed filters: the condition is not asked, and nothing is read of the posts.
    TASK_TYPE,
    USER,
    EDIT_OTHERS,
    USER,
    task_query(post_status=["publish", "draft"]),
    TASK_TYPE,
    USER,
    EDIT_OTHERS,
    USER,
    task_query(post_status=["publish", "draft"], paged=9),
    EDIT_OTHERS,
    USER,
    task_query(post_status=["publish", "draft"], **COUNTING),
    # A post of another status than the list asked for is not read either.
    TASK_TYPE,
    USER,
    task_query(no_found_rows=True, post_status="draft", perm="editable"),
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
    TASK_TYPE,
    USER,
    USER,
    EDIT_OTHERS,
    EDIT_OTHERS,
    USER,
    task_query(no_found_rows=True, post_status=["draft", "pending"]),
    OPEN_CONDITION,
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
    ["post_type_exists", ["page"]],
    USER,
    task_query(post_type="page", no_found_rows=True, post_status="draft", perm="editable"),
    ["get_permalink", [13]],
]

HIDDEN_OUTPUT = [
    "a visitor finds 303: null",
    "a visitor, terms of 303: null",
    "a visitor lists 0: ",
    "a visitor lists two statuses: ",
    "a visitor, without the check: 303",
    "a visitor, one without the check: 303",
    "another user finds 301: null",
    "another user, terms of 301: null",
    "another user finds 303: null",
    "another user, terms of 303: null",
    "its author finds 301: 301",
    "its author, terms of 301: 0",
    "its author finds 302: null",
    "its author, terms of 302: null",
    "its author lists 1: 301",
    "its author lists two statuses: 301, 307",
    "an editor finds 303: 303",
    "an editor, terms of 303: 0",
    "an editor lists 1: 301",
    "an editor lists two statuses: 301, 307",
]


def edits(post_id: int) -> list[object]:
    return ["current_user_can", ["edit_post", post_id]]


def hidden_read(post_id: int, asked: list[list[object]], allowed: bool) -> list[list[object]]:
    """The calls of Posts.find, and of Terms.forPost for the post found without the check: both ask `asked`."""
    get = ["get_post", [post_id]]
    reads = RECORD[post_id]
    terms = [["get_the_terms", [post_id, "api_test_topic"]]] if allowed else []
    return [TASK_TYPE, get, *asked, *(reads if allowed else []), TASK_TYPE, get, *reads, TOPIC_TAXONOMY, get, *asked, *terms]


# The calls of apitest.HiddenReads. A list of published posts asks WP_Query for those that the user may edit, as a list of
# drafts does, so the database counts no other one.
HIDDEN_CALLS = [
    # A visitor: no query, and no question about a capability.
    *hidden_read(303, [USER], False),
    TASK_TYPE,
    USER,
    TASK_TYPE,
    USER,
    USER,
    TASK_TYPE,
    unchecked(),
    *RECORD[303],
    TASK_TYPE,
    ["get_post", [303]],
    *RECORD[303],
    *hidden_read(301, [USER, edits(301)], False),
    *hidden_read(303, [USER, edits(303)], False),
    *hidden_read(301, [USER], True),
    *hidden_read(302, [USER, edits(302)], False),
    TASK_TYPE,
    USER,
    task_query(perm="editable"),
    USER,
    *RECORD[301],
    TASK_TYPE,
    USER,
    USER,
    EDIT_OTHERS,
    EDIT_OTHERS,
    USER,
    task_query(no_found_rows=True, post_status=["publish", "draft"]),
    condition("(site_posts.post_author = 7 AND site_posts.post_status IN ('publish', 'draft'))"),
    USER,
    *RECORD[301],
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
    *hidden_read(303, [USER, edits(303)], True),
    TASK_TYPE,
    USER,
    task_query(perm="editable"),
    USER,
    edits(301),
    *RECORD[301],
    TASK_TYPE,
    USER,
    USER,
    EDIT_OTHERS,
    EDIT_OTHERS,
    task_query(no_found_rows=True, post_status=["publish", "draft"]),
    condition("site_posts.post_status IN ('publish', 'draft')"),
    USER,
    edits(301),
    *RECORD[301],
    ["current_user_can", ["read_post", 307]],
    *RECORD[307],
]

LOAN_TYPE = ["post_type_exists", ["api_test_loan"]]


def loans(meta_query: object = None) -> list[object]:
    """The WP_Query of Posts.list for api_test_loan."""
    return task_query(post_type="api_test_loan", no_found_rows=True, meta_query=meta_query)


def loan_record(post_id: int) -> list[list[object]]:
    return [["get_permalink", [post_id]], stored(post_id, "_api_test_level"), stored(post_id, "_api_test_kind")]


# The calls of apitest.Choices, in order.
EXPECTED_CHOICE_CALLS = [
    LOAN_TYPE,
    loans(),
    *[call for post_id in range(401, 410) for call in loan_record(post_id)],
    # The default: the posts that store none of the other words, so an unknown word too, and those without a row.
    LOAN_TYPE,
    loans(
        {
            "relation": "OR",
            "0": {"key": "_api_test_level", "value": ["middle", "high"], "compare": "NOT IN", "type": "BINARY"},
            "1": {"key": "_api_test_level", "compare": "NOT EXISTS"},
        }
    ),
    *loan_record(407),
    LOAN_TYPE,
    loans([{"key": "_api_test_level", "value": ["high"], "compare": "IN", "type": "BINARY"}]),
    *loan_record(401),
    # Null is no filter. Every post reads as the only constant of a set, so that is none either.
    LOAN_TYPE,
    loans(),
    *loan_record(408),
    LOAN_TYPE,
    loans(),
    *loan_record(409),
    # No query for the default.
    LOAN_TYPE,
    ["sanitize", ["_api_test_level", "low"]],
]

# The calls of apitest.Passed: the post is not read again, only the link and the meta, and only for a post of the type asked for.
# Nobody asks whether the user may read it, since the hook gave the post to the plugin.
EXPECTED_PASSED_CALLS = [
    *record(420),
    *record(421),
    ["get_permalink", [424]],
    # The texts were escaped, so the stored post is read.
    ["get_post", [426]],
    *record(426),
    *record(426),
    ["get_post", [427]],
    *record(427),
    # The filter reads the post once more, with its meta but without its link.
    TASK_TYPE,
    ["get_post", [430]],
    ["get_permalink", [430]],
    *meta_reads(430),
    *meta_reads(430),
    TASK_TYPE,
    ["get_post", [431]],
    ["get_permalink", [431]],
    TASK_TYPE,
    ["get_post", [431]],
    *meta_reads(431),
    TASK_TYPE,
    ["get_post", [433]],
    ["get_permalink", [433]],
    TASK_TYPE,
    ["get_post", [433]],
    *meta_reads(433),
    *meta_reads(433),
    *meta_reads(431),
    TASK_TYPE,
    ["get_post", [432]],
    ["get_permalink", [432]],
    TASK_TYPE,
    ["get_post", [432]],
    ["get_permalink", [432]],
    TASK_TYPE,
    ["get_post", [432]],
    *meta_reads(432),
    *meta_reads(432),
]

# The WordPress calls, in order. current_user_can runs only for a post whose
# type and status are allowed and whose status is not publish.
EXPECTED_CALLS = [
    CORE_POST,
    task_query(post_type="post", posts_per_page=5, no_found_rows=True),
    ["get_permalink", [2147483647]],
    ["get_permalink", [5]],
    ["get_permalink", [22]],
    ["current_user_can", ["read_post", 17]],
    ["current_user_can", ["read_post", 9]],
    ["get_permalink", [9]],
    ["post_type_exists", ["page"]],
    USER,
    task_query(post_type="page", post_status="draft", posts_per_page=100, perm="editable", no_found_rows=True),
    ["current_user_can", ["read_post", 30]],
    ["get_permalink", [30]],
    CORE_POST,
    USER,
    task_query(post_type="post", post_status="private", posts_per_page=1, perm="readable", no_found_rows=True),
    ["current_user_can", ["read_post", 9]],
    ["get_permalink", [9]],
    ["current_user_can", ["read_post", 17]],
    ["get_post", [7]],
    ["get_permalink", [7]],
    ["get_post", [8]],
    ["get_post", [10]],
    ["get_post", [11]],
    ["get_post", [12]],
    ["get_post", [13]],
    ["current_user_can", ["read_post", 13]],
    ["get_post", [14]],
    ["current_user_can", ["read_post", 14]],
    ["get_permalink", [14]],
    ["get_post", [15]],
    ["get_option", ["blogname", ""]],
    ["get_option", ["blogdescription", ""]],
    ["get_option", ["blogname", ""]],
    ["get_option", ["blogdescription", ""]],
    *EXPECTED_READ_CALLS,
    *EXPECTED_CONTENT_CALLS,
    *EXPECTED_WRITE_CALLS,
    *EXPECTED_PART_CALLS,
    *EXPECTED_FIRE_CALLS,
    *EXPECTED_LIST_CALLS,
    *EXPECTED_CHOICE_CALLS,
    *EXPECTED_PASSED_CALLS,
]


PLAN_FIX = (
    "Fix: Remove any project macro or `#if` that changes `WordPress.plugin` or the functions it names between builds; if there is "
    "none, report it at https://github.com/fullofcaffeine/wordpresshx/issues."
)

# The private PHP compile reads the post types and taxonomies of a read from the plan that wphx gives it
# (TypedReadMacros), which must agree with the source. apitest.PlannedRead is compiled with each plan of
# test/wordpress-api/planned, or with none: (plan, line, source text under the error, message).
PRIVATE_CASES: dict[str, tuple[str | None, int, str, str]] = {
    "no plan": (
        None,
        9,
        "Task",
        "WPHX7013: Haxe was started without `wordpress-hx-planned-content`, a value that wphx passes to it. Fix: Build the project with "
        "`wphx build`, `wphx check` or `wphx test` instead of running `haxe` yourself.",
    ),
    "no post type": (
        "no-task.txt",
        9,
        "Task",
        f"WPHX7005: The plugin plan has no post type `apitest.Task`, which `Posts.find` post type `Task` reads. {PLAN_FIX}",
    ),
    "fewer fields": (
        "fewer-fields.txt",
        9,
        "Task",
        "WPHX7005: The plugin plan lists the post meta fields `due, done, estimate` of `apitest.Task`, but the class declares "
        f"`due, done, estimate, pinned`. {PLAN_FIX}",
    ),
    "another default": (
        "other-default.txt",
        9,
        "Task",
        "WPHX7005: The plugin plan has the type and default `integer:2` for `apitest.Task.estimate`, but the class gives `integer:1`. "
        f"{PLAN_FIX}",
    ),
    "another key": (
        "other-key.txt",
        9,
        "Task",
        "WPHX7005: The plugin plan has the meta key `_api_test_pinned` for `apitest.Task.pinned`, but the class gives `api_pinned`. "
        f"{PLAN_FIX}",
    ),
    "no taxonomy": (
        "no-topic.txt",
        10,
        "Topic",
        f"WPHX7005: The plugin plan has no taxonomy `apitest.Topic`, which `Terms.forPost` taxonomy `Topic` reads. {PLAN_FIX}",
    ),
}


def haxe(*arguments: str, cwd: Path = FIXTURES) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["haxe", *arguments], cwd=cwd, text=True, capture_output=True, check=False)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def public_types(path: Path) -> dict[str, str]:
    """The public wordpresshx.api types in a Haxe -xml file, without metadata or file names."""
    types = {}
    for element in ElementTree.parse(path).getroot():
        name = element.get("path", "")
        if name.startswith("wordpresshx.api.") and not name.startswith("wordpresshx.api._php."):
            for parent in element.iter():
                for child in list(parent):
                    if child.tag == "meta":
                        parent.remove(child)
            element.attrib.pop("file", None)
            element.tail = None
            # Haxe indents a type by its place in the file, which differs between the two.
            types[name] = ElementTree.canonicalize(ElementTree.tostring(element, encoding="unicode"), strip_text=True)
    return types


def check_neutrality(scratch: Path) -> int:
    # An empty working directory, so include() finds no module outside the class paths.
    work = scratch / "neutrality"
    work.mkdir()
    result = haxe(*API_PATHS, "--interp", "--no-output", "--macro", "include('wordpresshx.api')", cwd=work)
    require(result.returncode == 0, f"wordpresshx.api does not type for the Haxe interpreter:\n{result.stderr}")
    leak = haxe("-cp", "leak", "--interp", "--no-output", "leak.LeakyApi")
    require(
        leak.returncode != 0 and "You cannot access the php package while targeting eval (for php.NativeArray)" in leak.stderr,
        f"a public signature that names a PHP type typed for the interpreter:\n{leak.stderr}",
    )
    include = "include('wordpresshx.api', true, ['wordpresshx.api._php'])"
    target_less = haxe(*API_PATHS, "--no-output", "--macro", include, "-xml", str(scratch / "target-less.xml"), cwd=work)
    require(target_less.returncode == 0, f"wordpresshx.api does not type without a target:\n{target_less.stderr}")
    php = haxe(
        *API_PATHS, "-php", str(scratch / "xml-php"), "--no-output", "--macro", include, "-xml", str(scratch / "php.xml"), cwd=work
    )  # fmt: skip
    require(php.returncode == 0, f"wordpresshx.api does not type for PHP:\n{php.stderr}")
    expected, actual = public_types(scratch / "target-less.xml"), public_types(scratch / "php.xml")
    require("wordpresshx.api.Posts" in expected and "wordpresshx.api.SiteInfo" in expected, f"public types missing: {sorted(expected)}")
    for name in sorted(set(expected) | set(actual)):
        require(expected.get(name) == actual.get(name), f"{name} differs between the target-less and the PHP compile:\n"
                f"  target-less: {expected.get(name)}\n  php: {actual.get(name)}")
    return len(expected)


# What wphx gives a compile of plugin code that reads post types: the project id, from which a post
# type class's meta keys are derived, and, in the PHP compile, the plan's post types and taxonomies.
READ_DEFINES = ["-D", "wordpress-hx-project-id=api-test"]
PLANNED_CONTENT = ["-D", f"wordpress-hx-planned-content={FIXTURES / 'planned-content.txt'}"]


def check_target_less_typing() -> None:
    for module in ("apitest.Driver", "acme.site.Site"):
        result = haxe(*API_PATHS, "-cp", "src", *READ_DEFINES, "--no-output", module)
        require(result.returncode == 0, f"{module} does not type without a target:\n{result.stderr}")


def check_unheard() -> None:
    """Where no WordPress runs, as in `wphx test`, an action does nothing and a filter gives the value it got."""
    result = haxe(*API_PATHS, "-cp", "src", *READ_DEFINES, "-main", "apitest.Fires", "--interp")
    require(result.returncode == 0 and result.stdout == "html 4 true\n", f"hooks fired without WordPress give:\n{result.stdout}{result.stderr}")


def first_error(result: subprocess.CompletedProcess[str], subject: str) -> re.Match[str]:
    require(result.returncode != 0, f"{subject}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    require(match is not None, f"{subject}: error has no Haxe source position:\n{result.stderr}")
    return match


def check_negative(case: str, line: int, token: str, message: str) -> None:
    match = first_error(haxe(*API_PATHS, "-cp", "src", "--no-output", f"negative.{case}"), case)
    path = f"src/negative/{case}.hx"
    require(match["path"] == path and int(match["line"]) == line, f"{case}: error at {match['path']}:{match['line']}, expected {path}:{line}")
    source_line = (FIXTURES / path).read_text(encoding="utf-8").splitlines()[line - 1]
    covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    require(covered == token, f"{case}: error range covers {covered!r}, expected {token!r}")
    require(match["message"] == message, f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def check_markup_refusal(module: str, line: int, message: str) -> None:
    # The arguments the markup compile gives this check (PluginMarkupCompiler):
    # the project's source root as reflaxe_php_source_root, the markup package,
    # and reflaxe.php's own define, under which `php` is not defined.
    result = haxe(
        *API_PATHS, "-cp", "markup", "--no-output",
        "-D", "reflaxe_php", "-D", "reflaxe",
        "-D", f"reflaxe_php_source_root={FIXTURES / 'markup'}", *READ_DEFINES,
        "--macro", 'wordpresshx.WordPress.rejectApiInMarkup("acme.site.markup")',
        f"acme.site.markup.{module}",
    )  # fmt: skip
    match = first_error(result, f"markup use of wordpresshx.api in {module}")
    path = f"markup/acme/site/markup/{module}.hx"
    require(match["path"] == path and int(match["line"]) == line, f"{module}: refusal at {match['path']}:{match['line']}, expected {path}:{line}")
    require(match["message"] == message, f"{module}: unexpected refusal:\n  actual:   {match['message']}\n  expected: {message}")


def check_endings(scratch: Path, main: str, expected: str, open_ends: list[str], maybe_absent: set[str]) -> None:
    """A program of `returns` prints `expected` on the interpreter and in PHP, and with ReturnSwitchMacros only `open_ends` have no last return."""
    program = [*API_PATHS, "-cp", "returns", "-main", main, "-dce", "full", "-D", "wordpress-hx-source-roots=returns"]
    result = haxe(*program, "--interp")
    require(result.returncode == 0 and result.stdout == expected, f"{main} gives on the interpreter:\n{result.stdout}{result.stderr}")
    returns = ["--macro", "wordpresshx._internal.ReturnSwitchMacros.nameResults()"]
    # As WordPress.requireNullSafety turns the null safety of a project on.
    safe = ["--macro", f'addGlobalMetadata("{main}", "@:nullSafety(Loose)")']
    for name, macros in (("plain", []), ("closed", returns), ("safe", [*returns, *safe])):
        output = scratch / f"{main}-{name}"
        result = haxe(*program, "-php", str(output), *macros)
        require(result.returncode == 0, f"{main} does not compile ({name}):\n{result.stderr}")
        printed = subprocess.run(["php", str(output / "index.php")], text=True, capture_output=True, check=False)
        require(printed.returncode == 0 and printed.stdout == expected, f"{main} gives in PHP ({name}):\n{printed.stdout}{printed.stderr}")
    source = (scratch / f"{main}-closed/lib/{main}.php").read_text(encoding="utf-8")
    names = re.findall(r"^\tpublic static function (\w+) .*?^\t}$", source, re.MULTILINE | re.DOTALL)
    closed = re.findall(r"^\tpublic static function (\w+) (?:(?!^\t}$).)*^\t\treturn [^\n]*;\n\t}$", source, re.MULTILINE | re.DOTALL)
    found = sorted(set(names) - set(closed) - maybe_absent)
    require(found == open_ends, f"the functions of {main} that do not end in a return are {found!r}:\n{source}")


def check_return_switches(scratch: Path) -> None:
    """The private PHP compile gives a complete `return switch` one return at the end, which PHPStan needs, with the same result."""
    output = scratch / "returns"
    result = haxe(
        *API_PATHS, "-cp", "returns", "-main", "Returns", "-php", str(output), "-dce", "full",
        "-D", "wordpress-hx-source-roots=returns", "--macro", "wordpresshx._internal.ReturnSwitchMacros.nameResults()",
    )  # fmt: skip
    require(result.returncode == 0, f"a complete return switch does not compile:\n{result.stderr}")
    printed = subprocess.run(["php", str(output / "index.php")], text=True, capture_output=True, check=False)
    expected = "stored 1 1\nstored\nstored\nrefused 2 null\nnothing\nnothing\nfailed 2 null\nnothing\nnothing\n"
    require(printed.stdout == expected, f"a complete return switch gives:\n{printed.stdout}{printed.stderr}")
    # text, chosen and typed end in a return outside the chain of ifs.
    ends = re.findall(r"^\t\treturn .*;\n\t}$", (output / "lib/Returns.php").read_text(encoding="utf-8"), re.MULTILINE)
    require(len(ends) == 3, f"{len(ends)} functions end in a return, expected 3")

    # The other endings give the same with and without the added return, also null for a size outside the enum abstract.
    expected = (
        "1 first small small small small\nown false3! null\nsmall small\nsmall large\nnull\n"
        "2 first large large! large large\nlarge null\nlarge small\ntoo large\ntoo large\n"
        "null first null null null null\nnull null\nnull\nnull\nnull\ndropped\n"
    )
    # Haxe may leave undeclared out, because its only call is inline.
    check_endings(scratch, "Endings", expected, ["handled", "main", "nothing", "shown"], {"undeclared"})
    # A value that ends in a switch, such as `c ? "x" : switch ...`, with each part that runs, in order.
    expected = (FIXTURES / "returns/values.expected.txt").read_text(encoding="utf-8")
    # inlined has no PHP of its own when Haxe leaves it out.
    check_endings(scratch, "Values", expected, ["emptyDefault", "line", "main"], {"inlined"})

    # A switch that leaves a number out, and a way without a return, stay errors at the author's line.
    for defines, error in (
        (["-D", "written"], "Incomplete.hx:10: characters 10-16 : Unmatched patterns: _"),
        ([], "Incomplete.hx:34: characters 10-16 : Unmatched patterns: _"),
        (["-D", "value"], "Incomplete.hx:19: characters 43-49 : Unmatched patterns: _"),
        (["-D", "missing"], "Incomplete.hx:25: lines 25-30 : Missing return: String"),
    ):
        result = haxe(
            *API_PATHS, "-cp", "returns-incomplete", "-main", "Incomplete", "-php", str(scratch / "incomplete"), *defines,
            "-D", "wordpress-hx-source-roots=returns-incomplete", "--macro", "wordpresshx._internal.ReturnSwitchMacros.nameResults()",
        )  # fmt: skip
        require(result.returncode != 0 and error in result.stderr, f"an incomplete switch: expected {error!r}, got:\n{result.stderr}")


# What one more `Posts.find` may add to the plugin's PHP, whatever the fields of the post type. By hand, for `Posts.find(Task, 7)`
# in an array: a line for the ID (`$wphxReadId = 7;`) and a line for its variable, about 25 bytes each; the call with the names of
# the function, the post type and its reader, about 90; and the array's line, about 10. With the four fields read in each call, as
# before, it was 385.
FIND_BYTES = 200
READS_SITE = """package growth;

final class Site {
	static function main():Void {
		trace(First.found());
		trace(Second.found());
	}
}
"""
READS_FIRST = """package growth;

import wordpresshx.api.Posts;

final class First {
	public static function found():Array<Null<wordpresshx.api.PostOf<apitest.Task>>> {
		return [FINDS];
	}
}
"""
# Every other way a call takes the reader, in a second module.
READS_SECOND = """package growth;

import wordpresshx.api.Posts;

final class Second {
	public static function found():Array<Bool> {
		final note = Posts.find(apitest.Note, 7);
		return [
			note == null,
			Posts.find(apitest.Task, {slug: "a"}) == null,
			Posts.list(apitest.Task).length == 0,
			Posts.create(apitest.Task, {title: "a"}).match(Created(_)),
			Posts.restoreWithoutPermissionCheck(apitest.Task, 7).match(Updated(_))
		];
	}
}
"""


def check_read_growth(scratch: Path) -> None:
    """The calls of a plugin share one reader for each post type, so a call costs the same for a type with many fields."""
    sizes = []
    for finds in (0, 1, 10):
        root = scratch / f"growth-{finds}"
        sources = root / "src/growth"
        sources.mkdir(parents=True)
        first = READS_FIRST.replace("FINDS", ", ".join(["Posts.find(apitest.Task, 7)"] * finds))
        for name, source in (("Site", READS_SITE), ("First", first), ("Second", READS_SECOND)):
            (sources / f"{name}.hx").write_text(source, encoding="utf-8")
        result = haxe(
            *API_PATHS, "-cp", "src", "-cp", str(root / "src"), "-main", "growth.Site", "-php", str(root / "php"),
            "-dce", "full", "-D", "real-position", *READ_DEFINES, *PLANNED_CONTENT,
        )  # fmt: skip
        require(result.returncode == 0, f"{finds} reads do not compile to PHP:\n{result.stderr}")
        php = [path.read_text(encoding="utf-8") for path in (root / "php/lib").rglob("*.php")]
        for key in ("_api_test_due", "_api_test_done", "_api_test_estimate", "api_pinned"):
            count = sum(source.count(f'"{key}"') for source in php)
            require(count == 1, f"the PHP of {finds} finds in one module and four reads and writes in another reads {key} in {count} places, not one")
        sizes.append(sum(len(source.encode()) for source in php))
    each = (sizes[2] - sizes[1]) / 9
    require(each <= FIND_BYTES, f"each further Posts.find adds {each:.0f} bytes of PHP, more than {FIND_BYTES}: {sizes}")


def check_private_case(scratch: Path, case: str, plan: str | None, line: int, token: str, message: str) -> None:
    planned = [] if plan is None else ["-D", f"wordpress-hx-planned-content={FIXTURES / 'planned' / plan}"]
    output = scratch / ("private-" + case.replace(" ", "-"))
    result = haxe(
        *API_PATHS, "-cp", "private", "-cp", "src", "-main", "apitest.PlannedRead", "-php", str(output), *READ_DEFINES, *planned
    )  # fmt: skip
    match = first_error(result, case)
    path = "private/apitest/PlannedRead.hx"
    require(match["path"] == path and int(match["line"]) == line, f"{case}: error at {match['path']}:{match['line']}, expected {path}:{line}")
    source_line = (FIXTURES / path).read_text(encoding="utf-8").splitlines()[line - 1]
    covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    require(covered == token, f"{case}: error range covers {covered!r}, expected {token!r}")
    require(match["message"] == message, f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def php_images() -> list[str]:
    images = json.loads((REPOSITORY / "docker/images.lock.json").read_text(encoding="utf-8"))["images"]
    return [images["php74Floor"]["reference"], images["php84Cli"]["reference"]]


def check_fire_php(source: str) -> None:
    """Each function of EXPECTED_FIRE_PHP has these lines and no others; Haxe's position comments aside."""
    for signature, expected in EXPECTED_FIRE_PHP.items():
        body = re.search(re.escape(f"function {signature} {{") + r"\n(.*?)^\t}$", source, re.MULTILINE | re.DOTALL)
        require(body is not None, f"apitest.Fires has no function {signature} in PHP:\n{source}")
        lines = [line.strip() for line in body[1].splitlines() if not line.strip().startswith("#")]
        require(lines == expected, f"the PHP of {signature} is:\n" + "\n".join(lines))


def check_narrowing(scratch: Path) -> int:
    output = scratch / "driver"
    result = haxe(
        *API_PATHS, "-cp", "src", "-main", "apitest.Driver", "-php", str(output),
        "-D", "php-prefix=wphx_internal.ptest", "-dce", "full", *READ_DEFINES, *PLANNED_CONTENT,
    )  # fmt: skip
    require(result.returncode == 0, f"apitest.Driver does not compile to PHP:\n{result.stderr}")
    check_fire_php((output / "lib/wphx_internal/ptest/apitest/Fires.php").read_text(encoding="utf-8"))
    harness = scratch / "harness.php"
    harness.write_bytes((FIXTURES / "harness.php").read_bytes())
    runs = [["php", str(harness), str(output / "index.php")]]
    for image in php_images():
        runs.append(
            [
                "docker", "run", "--rm", "--network", "none",
                "--mount", f"type=bind,src={scratch},dst=/work,readonly",
                image, "php", "/work/harness.php", "/work/driver/index.php",
            ]
        )  # fmt: skip
    for command in runs:
        executed = subprocess.run(command, text=True, capture_output=True, check=False)
        label = command[0] if command[0] == "php" else command[-4]
        require(executed.returncode == 0, f"{label}: the harness exited {executed.returncode}:\n{executed.stdout}\n{executed.stderr}")
        lines = executed.stdout.rstrip("\n").split("\n")
        writes = (FIXTURES / "post-writes.expected.txt").read_text(encoding="utf-8").splitlines()
        require(lines[:-1] == [*EXPECTED_OUTPUT, *writes], f"{label}: unexpected output:\n" + "\n".join(lines[:-1]))
        calls = json.loads(lines[-1])
        require(calls == EXPECTED_CALLS, f"{label}: unexpected WordPress calls:\n{json.dumps(calls)}")
    return len(runs)


def check_hidden_reads(scratch: Path) -> None:
    """The reads of a plugin with a hidden post type, on the host's PHP: `check_narrowing` runs the same functions on the others."""
    output = scratch / "hidden"
    result = haxe(
        *API_PATHS, "-cp", "hidden", "-cp", "src", "-main", "apitest.HiddenReads", "-php", str(output),
        "-D", "php-prefix=wphx_internal.ptest", "-dce", "full", *READ_DEFINES, *PLANNED_CONTENT,
        "-D", "wordpress-hx-hidden-post-types=api_test_loan,api_test_task",
    )  # fmt: skip
    require(result.returncode == 0, f"apitest.HiddenReads does not compile to PHP:\n{result.stderr}")
    command = ["php", str(FIXTURES / "harness.php"), str(output / "index.php")]
    executed = subprocess.run(command, text=True, capture_output=True, check=False)
    require(executed.returncode == 0, f"the harness exited {executed.returncode}:\n{executed.stdout}\n{executed.stderr}")
    lines = executed.stdout.rstrip("\n").split("\n")
    require(lines[:-1] == HIDDEN_OUTPUT, "unexpected reads of a hidden post type:\n" + "\n".join(lines[:-1]))
    calls = json.loads(lines[-1])
    require(calls == HIDDEN_CALLS, f"unexpected WordPress calls for a hidden post type:\n{json.dumps(calls)}")


def main() -> None:
    version = haxe("--version").stdout.strip()
    require(version == "4.3.7", f"the wordpresshx.api test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx"))
    require(fixtures == sorted(NEGATIVE_CASES), f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-wordpress-api-") as raw:
        scratch = Path(raw)
        public, php_runs, *_ = run_checks(
            [
                lambda: check_neutrality(scratch),
                lambda: check_narrowing(scratch),
                check_target_less_typing,
                check_unheard,
                *(lambda case=case, expected=expected: check_negative(case, *expected) for case, expected in NEGATIVE_CASES.items()),
                *(lambda module=module, expected=expected: check_markup_refusal(module, *expected) for module, expected in MARKUP_CASES.items()),
                lambda: check_return_switches(scratch),
                *(lambda case=case, expected=expected: check_private_case(scratch, case, *expected) for case, expected in PRIVATE_CASES.items()),
                lambda: check_read_growth(scratch),
                lambda: check_hidden_reads(scratch),
            ]
        )
    print(
        f"wordpresshx.api passed: {public} public types equal in the target-less and PHP compiles and typed without PHP, "
        f"{len(NEGATIVE_CASES)} positioned compile errors, {len(MARKUP_CASES)} markup refusals, "
        f"{len(PRIVATE_CASES)} reads compiled for PHP without a plan or with one that differs from the source, and narrowing on {php_runs} PHP runtimes"
    )


if __name__ == "__main__":
    main()
