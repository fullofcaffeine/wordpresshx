#!/usr/bin/env python3
"""Compile the editor half of WordPress.plugin with Genes, as `wphx build` does.

The editor compile of a plugin types the packaged `wordpresshx.EditorEntry`
with the project's sources and the Gutenberg Genes profile
(packages/gutenberg/profiles/hxx-common.hxml): its `main` replays the browser
registration of every block that `WordPress.plugin` declares in the entry
point, and the markup package is stubs (`WordPress.stubPackage`). The
arguments below are the ones PluginEditorBuild.compile passes.

The fixture test/editor-entry is a plugin whose entry point imports editor
views and a markup function by name, and a server class of a sub-package
that reads WordPress through wordpresshx.api and has a PHP-only body. The
test checks, with expected values written by hand:

- the entry point compiles for each of the plugin's two scripts: the block
  script's main registers the two blocks in declaration order and nothing
  else, and emits no editor entry module; the editor extensions script's
  compile (-D wordpress-hx-editor-extensions) runs the three editor entries
  in declaration order (the store, the onLoad call, the sidebar with its
  derived name, its title translated with the slug as the text domain, and
  its post types) and nothing else, writes the same entries to its editor
  plan, and emits no block view;
  neither the entry point, the server class, nor the markup class is emitted;
  each block's block.json names the plugin's editor script;
- shop.PanelSite, compiled as the project `2fa-shop`, registers its meta
  panel under a valid editor plugin name (`my-2fa-shop-ticket-meta`, as the
  slug starts with a digit), for the post type that `name` sets, reading the
  plugin's own settings key and each meta key, also the keyword `new`, with
  no control of the author;
- shop.ControlsSite registers a meta panel with `controls`: each field in
  the class's order, two with the author's components, one with the panel's
  own control, and one hidden; a control that takes the `MetaControl` of
  another type, a control that takes no argument, and a control that
  renders a component the editor profile does not admit each fail with one
  positioned error;
- an edit view outside the editor package, an edit view that is a markup
  function, an attributes class in the markup package, an edit view that
  calls a markup function, a block.json field the Gutenberg builder does
  not know, and a migration that reads a local of the code around
  `WordPress.plugin` fail with one positioned error each, in the file and
  line written below; so do a sidebar view that takes an argument, a sidebar
  view that is a markup function, a sidebar view outside the editor package,
  an onLoad function that takes an argument, a private onLoad function, and
  a store entry that names an Int.

The fixture's shop.NestedSite declares blocks that hold blocks: a book whose
`parent` is the shelf declared after it or another plugin's block in the
plugin's own namespace, a bookmark whose `ancestor` is the
shelf or another plugin's block, a shelf whose `allowedBlocks` is the book,
and a rack whose `allowedBlocks` are WordPress's paragraph, heading, image and
list blocks and another plugin's block (`Image` names `core/image` although a
class `shop.Image` is imported, and a `static final` holds `core/list`;
`ForeignBlock.named` names the other plugin's blocks). The test checks each block.json's `parent`,
`ancestor` and `allowedBlocks`, and that the edit and save views call
WordPress's `useInnerBlocksProps(blockProps, options)` and
`useInnerBlocksProps.save(blockProps)` with the template as WordPress's nested
`[name, attributes]` arrays, with inner blocks third only where an entry gives
them, and the lock (`Insert`, `ContentOnly`, and `Unlocked` as `false`) and the
orientation as their strings, also from a helper that the book's edit view
calls. The `shop.Nested*` entry points each fail with one positioned
error: a bare name that is both a plugin block's class and a WordPress block
(`Quote`, `Group`, `Button`, `List`, `Image`), a block named by string (also
another plugin's, whose fix is `ForeignBlock.named`), a `ForeignBlock.named`
that is not a block name (also one with a final line break), names WordPress's
or the plugin's own block, is in a template (also through an import alias) or
outside block metadata, a class that is not a block, an empty
`parent` or a repeated `allowedBlocks`, a block that admits
or is the `parent` of blocks but shows none, a block that shows inner blocks
and does not save them, template entries that `allowedBlocks` or `parent` keep
out (also an empty `allowedBlocks`, whose fix is the entry's `parent`), a
dynamic block with inner blocks, `Template.block` outside a template or
with attributes for a WordPress block or of the wrong type (also behind a
type check), inner blocks for
props of no particular block, of a class that is no block or that two blocks
share, a reference to such a shared class, a `CoreBlock` read from a variable, a
name that is neither a block class nor a WordPress block, a list, options or a
template not written in the call, a template entry that is not
`Template.block`, an `ancestor` or `parent` that shows no inner blocks (also a
dynamic one), a template that gives inner blocks to a block that shows none, a block
whose current save drops the inner blocks that only its deprecation writes, an
option the call does not admit, an element with the inner blocks and children
of its own, and a dynamic block that shows inner blocks while its render
function takes no `BlockContent` (as wphx build tells the compile).
shop.NestedReusedSave compiles: a deprecation that reuses
the current save view, and empty options; so does shop.NestedEmptyAllowed, a
shelf whose `allowedBlocks: []` stays empty in block.json and admits the books
of its template by their `parent`; and so does shop.NestedDynamicContent, a
dynamic crate that shows inner blocks and whose render function takes them,
which is a book's `parent`, a bookmark's `ancestor`, and an entry of a rack's
template that gives it a book of its own.

shop.SupportsSite declares typed block supports: a flow layout with a
constrained setting, spacing sides and axes, a vertical flex, a constrained
and a grid layout with their properties and `allow` settings, names bare and
qualified, and a `min()` size; the test checks each block.json's `supports`
against hand-written expectations. The `shop.Supports*` entry points each
fail with one positioned error: a layout property without a type or of
another type, a justification or vertical alignment that the layout does not
offer, an `allow` setting for another type (also a constrained one on a flow
layout whose content width toggle is off), a size that is not a CSS length, a
column count that is not a whole number from 1, an unknown layout type, an
empty layout, a layout's type under `default` as block.json writes it, a support
that is not typed yet (`shadow`), a repeated key, spacing sides mixed with axes, a repeated side,
an empty margin, an empty spacing object, an unknown spacing key, and a layout on a block that holds no
blocks, on a dynamic block, or on a block whose save view writes its blocks in
an element without a class, in one whose class the block's own class
contains, or with props the compiler cannot read.

shop.StylesSite declares block styles on a static rack and a dynamic banner
(single-quoted, with `isDefault: false`, and a default named `default`); the
test checks each block.json's `styles` against hand-written expectations. The
`shop.Styles*` entry points each fail with one positioned error: a name with a
space, ending with `-`, with `--` before a digit, starting with `default`, or
`default` on a style that is not the default, a name written twice, two
defaults, a CSS key, a misspelt key, a key set twice (once quoted), a style
without a label, a name or a label that is not a string literal (the label
translated with `tr`), a single-quoted label with `$`, a label of only a space
or with a line break, an `isDefault` that is not `true` or `false`, styles
that are not an array literal (a stylesheet's path), a style that is not an
object literal, an empty list, and styles on a block whose
`supports.customClassName` is `false`.

shop.EditValuesSite compiles: edit views that write ordinary attribute values
with `EditAttributes.set` (literals, a typed local, a local function's
parameter that the call types, a function's result, a nested record's field,
a conditional, arithmetic, a type check and arrays, and typed values at the
end of a type check, a branch, a switch case, a block, `??` and an array
item, and enum constructors),
and templates that give notes their text and gauges an enum.

The generated views check two diagnostics. `WPX6103` points to a type
conversion or an untyped block in `EditAttributes.set` or a conversion in
`Template.block`. `WPX6147` points to a static block's server preview,
whether the view selects a helper or calls the preview while constructing
a record. The dynamic banner can still use a preview when it shares a
record of edit functions with the static note.

The compiles share Haxe compile servers, as `wphx dev` does, a fresh one for
each batch of compiles. The batches run at the same time, one for each processor.
"""

from __future__ import annotations

import contextlib
import json
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
from collections.abc import Iterator
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
sys.path.insert(0, str(REPOSITORY / "scripts/lib"))
from parallel_checks import run_checks  # noqa: E402

GUTENBERG = REPOSITORY / "packages/gutenberg"
FIXTURE = PACKAGE / "test/editor-entry"
SOURCE = FIXTURE / "src"
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): (?:characters|lines) [0-9-]+ : (?P<message>.*)$")

# entry point: (file below src, line, message)
NEGATIVE_CASES = {
    "shop.SiteEditOutside": (
        "shop/SiteEditOutside.hx",
        13,
        "WPHX7602: `shop/banner` edit view `shop.server.Orders.count` is outside the editor package `shop.editor`, whose "
        "code runs in the browser. Fix: Move `shop.server.Orders.count` into `shop.editor`.",
    ),
    "shop.SiteEditMarkup": (
        "shop/SiteEditMarkup.hx",
        13,
        "WPHX7602: `shop/banner` edit view `shop.markup.BannerView.render` is in the markup package `shop.markup`, whose "
        "code runs only on the server. Fix: Move `shop.markup.BannerView.render` into `shop.editor`.",
    ),
    "shop.SiteAttributesMarkup": (
        "shop/SiteAttributesMarkup.hx",
        11,
        "WPHX7020: Attributes class `shop.markup.Badge` of `Blocks.staticBlock` is in the markup package `shop.markup`, "
        "which the browser code cannot use. Fix: Move `shop.markup.Badge` out of `shop.markup`.",
    ),
    # The call types against the stub's member, and the check after typing refuses it.
    "shop.SiteLeaky": (
        "shop/editor/Leaky.hx",
        11,
        "WPHX7601: `shop.editor.Leaky` uses `shop.markup.BannerView` of the markup package `shop.markup`, whose code runs "
        "only on the server. Fix: Move `shop.markup.BannerView` out of `shop.markup`, next to the entry point class.",
    ),
    "shop.SiteUnknownField": ("shop/SiteUnknownField.hx", 14, "WPX6110: unknown field editorStyle."),
    # Editor entries: the replay types each against the Gutenberg SDK, at the member it names.
    "shop.SiteSidebarViewType": (
        "shop/SiteSidebarViewType.hx",
        11,
        "(label : String) -> wordpress.hx.gutenberg.react.ReactNode should be () -> wordpress.hx.gutenberg.react.ReactNode",
    ),
    "shop.SiteSidebarMarkup": (
        "shop/SiteSidebarMarkup.hx",
        11,
        "WPHX7602: `Editor.sidebar` view `shop.markup.BannerView.render` is in the markup package `shop.markup`, whose "
        "code runs only on the server. Fix: Move `shop.markup.BannerView.render` into `shop.editor`.",
    ),
    "shop.SiteSidebarOutside": (
        "shop/SiteSidebarOutside.hx",
        11,
        "WPHX7602: `Editor.sidebar` view `shop.Helpers.view` is outside the editor package `shop.editor`, whose code runs "
        "in the browser. Fix: Move `shop.Helpers.view` into `shop.editor`.",
    ),
    "shop.SiteOnLoadArgument": ("shop/SiteOnLoadArgument.hx", 11, "(label : String) -> Void should be () -> Void"),
    "shop.SiteOnLoadPrivate": ("shop/SiteOnLoadPrivate.hx", 11, "Cannot access private field hidden"),
    "shop.SiteStoreType": (
        "shop/SiteStoreType.hx",
        11,
        "Int should be wordpress.hx.gutenberg.data.TypedDataStore<Unknown<0>, Unknown<1>>",
    ),
    # A meta panel's control: the editor compile types it against its field's `MetaControl`, and the HXX checks of
    # the editor profile apply inside it as in any other browser code.
    "shop.ControlsTypeSite": (
        "shop/ControlsTypeSite.hx",
        11,
        "WPHX7618: `Editor.metaPanel` control `shop.editor.ErrandControls.place` of the `Int` field `Errand.minutes` "
        "takes `MetaControl<String>`. Fix: Change `shop.editor.ErrandControls.place` to take "
        "`control:MetaControl<Int>` and return `BrowserNode`.",
    ),
    "shop.ControlsSetSite": (
        "shop/ControlsSetSite.hx",
        11,
        "WPHX7618: `Editor.metaPanel` control `shop.editor.ErrandControls.place` of the `Size` field `Errand.size` "
        "takes `MetaControl<String>`. Fix: Change `shop.editor.ErrandControls.place` to take "
        "`control:MetaControl<Size>` and return `BrowserNode`.",
    ),
    "shop.ControlsShapeSite": (
        "shop/ControlsShapeSite.hx",
        11,
        "WPHX7618: `Editor.metaPanel` control `shop.editor.ErrandControls.label` of the `String` field `Errand.place` "
        "takes no argument. Fix: Change `shop.editor.ErrandControls.label` to take `control:MetaControl<String>` and "
        "return `BrowserNode`.",
    ),
    "shop.ControlsUnadmittedSite": (
        "shop/editor/UnadmittedControls.hx",
        13,
        "WPX3207: <RangeControl> is neither an exact-profile component nor a typed Haxe function component.",
    ),
    # The editor entry's main replays the registration, where the local does not exist.
    "shop.SiteCapturedLocal": (
        "shop/SiteCapturedLocal.hx",
        22,
        "WPHX7409: Block `shop/note` reads the local variable `keep` of the code around `WordPress.plugin`, which the "
        "browser script that registers the block does not have. Fix: Replace `keep` with a static field or a literal.",
    ),
}

# Blocks that hold blocks. Each fails where the reference, the call or the template entry is written.
SIMILAR_CORE_NAMES = ("Quote", "Group", "Button", "List", "Image")
for name in SIMILAR_CORE_NAMES:
    lower = name.lower()
    NEGATIVE_CASES[f"shop.Nested{name}"] = (
        f"shop/Nested{name}.hx",
        22,
        f"WPX6133: `allowedBlocks` entry `{name}` names both WordPress's block `core/{lower}` and this plugin's block "
        f"`shop/{lower}`, whose class is `shop.blocks.{name}`. Fix: Write `CoreBlock.{name}` for WordPress's block, or "
        f"`shop.blocks.{name}` for the plugin's.",
    )
NEGATIVE_CASES.update(
    {
        "shop.NestedString": (
            "shop/NestedString.hx",
            18,
            'WPX6131: `parent` entry `"shop/shelf"` names a block by string. Fix: Write its attributes class, `Shelf`.',
        ),
        "shop.NestedUnknown": (
            "shop/NestedUnknown.hx",
            15,
            "WPX6132: `allowedBlocks` entry `Product` names the class `shop.Product`, which is not the attributes class of a "
            "block that `blocks` of `WordPress.plugin` declares. Fix: Add `Blocks.staticBlock(Product, ...)` to `blocks`, or "
            "name a block's attributes class, such as `Rack`, or a WordPress block, such as `Paragraph`.",
        ),
        "shop.NestedEmpty": (
            "shop/NestedEmpty.hx",
            14,
            "WPX6134: `parent` is empty, so the block may be placed nowhere. Fix: Name the blocks in `parent`, or remove it.",
        ),
        "shop.NestedTwice": ("shop/NestedTwice.hx", 32, "WPX6134: `allowedBlocks` names `shop/book` twice. Fix: Remove one of them."),
        # The checks after typing: every block's views are typed by then, helpers included.
        "shop.NestedNoInnerBlocks": (
            "shop/NestedNoInnerBlocks.hx",
            14,
            "WPX6137: `shop/note` sets `allowedBlocks`, but no edit view calls `InnerBlocksProps.edit` with its props, so it "
            "holds no blocks. Fix: Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on the element of its edit view "
            "that holds the blocks.",
        ),
        "shop.NestedParentPlain": (
            "shop/NestedParentPlain.hx",
            16,
            "WPX6137: `shop/book` names `shop/note` in `parent`, but no edit view calls `InnerBlocksProps.edit` with the props "
            "of `shop/note`, so the editor never places `shop/book` there. Fix: Spread "
            "`InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `Note`.",
        ),
        "shop.NestedUnsaved": (
            "shop/editor/UnsavedViews.hx",
            13,
            "WPX6138: `shop/rack` shows inner blocks in its edit view, but no save view calls `InnerBlocksProps.save` with its "
            "props, so saving the post drops them. Fix: Spread `InnerBlocksProps.save(props, BlockProps.save({}))` on the "
            "element of its save view that holds them.",
        ),
        "shop.NestedTemplateAllowed": (
            "shop/editor/TemplateNoteViews.hx",
            14,
            "WPX6139: WordPressHx requires every block of a template to be one that the editor lets an author insert there: "
            "the template of `shop/shelf` puts `shop/note` in `shop/shelf`, whose `allowedBlocks` leaves it out. Fix: Add "
            "`Note` to `allowedBlocks` of `Shelf`, or remove it from the template.",
        ),
        # An empty allowedBlocks admits only by the entry's parent, so that is the fix.
        "shop.NestedTemplateEmptyAllowed": (
            "shop/editor/ShelfViews.hx",
            15,
            "WPX6139: WordPressHx requires every block of a template to be one that the editor lets an author insert there: "
            "the template of `shop/shelf` puts `shop/book` in `shop/shelf`, whose `allowedBlocks` is empty, so it admits only "
            "blocks whose `parent` names it. Fix: Add `Shelf` to `parent` of `Book`, or remove it from the template.",
        ),
        "shop.NestedTemplateParent": (
            "shop/editor/TemplateBookViews.hx",
            14,
            "WPX6139: WordPressHx requires every block of a template to be one that the editor lets an author insert there: "
            "the template of `shop/rack` puts `shop/book` in `shop/rack`, and `parent` of `shop/book` does not name it. Fix: "
            "Add `Rack` to `parent` of `Book`, or remove it from the template.",
        ),
        # A dynamic block saves its inner blocks, and WordPress gives them to the render function, which must take them
        # (wphx build names the render functions without a BlockContent parameter, RENDER_WITHOUT_CONTENT below).
        "shop.NestedDynamic": (
            "shop/editor/CrateEditor.hx",
            13,
            "WPX6140: `shop/crate` shows inner blocks in its edit view, but its render function "
            "`shop.markup.CrateView.plain` takes no `BlockContent`, so the page never shows them. Fix: Take a "
            "`BlockContent` in `CrateView.plain` after its attributes (and its context, when the block declares one), "
            "and print it; or remove `InnerBlocksProps.edit`.",
        ),
        "shop.NestedOutside": (
            "shop/editor/OutsideViews.hx",
            13,
            "WPX6136: `Template.block` is outside the `template` of `InnerBlocksProps.edit`, so it places no block. Fix: Move "
            "it into `InnerBlocksProps.edit(props, BlockProps.edit({}), {template: [...]})`.",
        ),
        # Gutenberg's Template.block written in the module of the block metadata, which imports wordpresshx.WordPress:
        # Gutenberg's own error, so `Template` there is Gutenberg's type, not one of the project API.
        "shop.NestedTemplateMetadata": (
            "shop/NestedTemplateMetadata.hx",
            26,
            "WPX6136: `Template.block` is outside the `template` of `InnerBlocksProps.edit`, so it places no block. Fix: Move "
            "it into `InnerBlocksProps.edit(props, BlockProps.edit({}), {template: [...]})`.",
        ),
        "shop.NestedCoreAttributes": (
            "shop/editor/CoreAttributesViews.hx",
            14,
            "WPX6136: `Template.block` gives attributes to WordPress's block `core/paragraph`, whose attributes WordPressHx "
            "does not type yet. Fix: Remove the attributes, as in `Template.block(Paragraph)`.",
        ),
        "shop.NestedAttributeType": ("shop/editor/AttributeTypeViews.hx", 14, "WPX6103: attribute title expects String, found Int."),
        # A type check types as the type it names, whatever the value is: without the check a new book would start with
        # the number 5 as its String title.
        "shop.NestedTemplateTypeCheck": (
            "shop/editor/TemplateTypeCheckViews.hx",
            14,
            "WPX6103: attribute title expects String, found Dynamic.",
        ),
        "shop.NestedGeneric": (
            "shop/editor/GenericViews.hx",
            17,
            "WPX6135: `InnerBlocksProps.edit` takes the edit props of one block, but this call has "
            "`wordpress.hx.gutenberg.block.EditProps<body.Attributes>`, whose block the compiler cannot tell. Fix: Pass the "
            "`props` that the block's edit view receives.",
        ),
        "shop.NestedOption": (
            "shop/editor/OptionViews.hx",
            14,
            "WPX6135: `InnerBlocksProps.edit` has no option `allowedBlocks`: the blocks that a block admits are part of its "
            "declaration. Fix: Set `allowedBlocks` in the block's declaration in `WordPress.plugin`, which writes it to "
            "`block.json` for the inserter.",
        ),
        "shop.NestedChildren": (
            "shop/editor/ChildrenViews.hx",
            13,
            "WPX3231: <div> takes its children from a spread, and nested children would replace them. Fix: Remove the nested "
            "children.",
        ),
        "shop.NestedNotBlock": (
            "shop/editor/StrayViews.hx",
            17,
            "WPX6141: `InnerBlocksProps.edit` takes the props of `shop.editor.Shelf`, which is not the attributes class of a "
            "block of this plugin. Fix: Add `Blocks.staticBlock(Shelf, ...)` to `blocks` of `WordPress.plugin`, or remove the "
            "call.",
        ),
        "shop.NestedNeither": (
            "shop/NestedNeither.hx",
            14,
            "WPX6131: `allowedBlocks` entry `Paragrah` is neither a block's attributes class nor a WordPress block. Fix: Write a "
            "block's attributes class, such as `Rack`, or a WordPress block, such as `Paragraph`.",
        ),
        "shop.NestedNotArray": (
            "shop/NestedNotArray.hx",
            15,
            "WPX6134: `allowedBlocks` is `CoreDefaults.ALL`, not an array literal. Fix: Write `allowedBlocks: [...]` with the "
            "blocks it names.",
        ),
        # A `static var` may change, so the block it holds is not known while compiling; `CoreDefaults.LIST`, a
        # `static final`, is read in shop.NestedSite.
        "shop.NestedCoreVariable": (
            "shop/NestedCoreVariable.hx",
            15,
            "WPX6131: `CoreDefaults.current` is a `CoreBlock` whose value is not known while compiling. Fix: Write the block's "
            "name itself, such as `Paragraph`, or a `static final` that holds one.",
        ),
        "shop.NestedAncestorPlain": (
            "shop/NestedAncestorPlain.hx",
            16,
            "WPX6137: `shop/bookmark` names `shop/note` in `ancestor`, but no edit view calls `InnerBlocksProps.edit` with the "
            "props of `shop/note`, so the editor never places `shop/bookmark` there. Fix: Spread "
            "`InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `Note`.",
        ),
        # A dynamic container is a container like any other: it must show the blocks that name it.
        "shop.NestedDynamicParent": (
            "shop/NestedDynamicParent.hx",
            17,
            "WPX6137: `shop/book` names `shop/crate` in `parent`, but no edit view calls `InnerBlocksProps.edit` with the props "
            "of `shop/crate`, so the editor never places `shop/book` there. Fix: Spread "
            "`InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `Crate`, and take them as "
            "a `BlockContent` in `CrateView.plain`.",
        ),
        "shop.NestedChildrenPlain": (
            "shop/editor/TemplateChildrenViews.hx",
            14,
            "WPX6137: The template of `shop/rack` gives `shop/note` blocks of its own, but no edit view calls "
            "`InnerBlocksProps.edit` with the props of `shop/note`. Fix: Spread `InnerBlocksProps.edit(props, "
            "BlockProps.edit({}))` on an element of the edit view of `Note`, or remove the inner entries.",
        ),
        # Two blocks may share an attributes class (one keeps its name with `name:`), but then the class tells
        # neither whose inner blocks a view shows nor which block a reference names.
        "shop.NestedShared": (
            "shop/editor/RackViews.hx",
            16,
            "WPX6141: `InnerBlocksProps.edit` takes the props of `shop.editor.Rack`, which is the attributes class of two blocks, "
            "`shop/rack` and `shop/other-rack`, so it does not tell whose inner blocks these are. Fix: Give each block its own "
            "attributes class.",
        ),
        "shop.NestedSharedReference": (
            "shop/NestedSharedReference.hx",
            29,
            "WPX6132: `parent` entry `Rack` names the class `shop.editor.Rack`, which is the attributes class of two blocks, "
            "`shop/rack` and `shop/other-rack`, so it names neither. Fix: Give each block its own attributes class.",
        ),
        # The earlier saved form's save view writes inner blocks; the current one does not, so the post loses them.
        "shop.NestedDeprecatedSave": (
            "shop/editor/RackViews.hx",
            16,
            "WPX6138: `shop/rack` shows inner blocks in its edit view, but no save view calls `InnerBlocksProps.save` with its "
            "props, so saving the post drops them. Fix: Spread `InnerBlocksProps.save(props, BlockProps.save({}))` on the "
            "element of its save view that holds them.",
        ),
        "shop.NestedOptionsNotObject": (
            "shop/editor/OptionsVariableViews.hx",
            14,
            "WPX6135: The options of `InnerBlocksProps.edit` are `options`, not an object literal. Fix: Write them in the call, "
            "as `{template: [...], templateLock: All, orientation: Horizontal}`.",
        ),
        "shop.NestedPropsType": (
            "shop/editor/PropsTypeViews.hx",
            13,
            "WPX6135: `InnerBlocksProps.edit` takes `EditProps<Attributes>` first, found `shop.editor.Rack`. Fix: Pass the "
            "`props` that the block's edit view receives.",
        ),
        "shop.NestedTemplateNotArray": (
            "shop/editor/TemplateVariableViews.hx",
            14,
            "WPX6136: `template` is `blocks`, not an array literal. Fix: Write the blocks in the call, as "
            "`[Template.block(Card)]`.",
        ),
        # Another plugin's block: by string, as `main` accepted it, the fix names ForeignBlock.named; that names only a
        # well-formed name outside `core/` and the plugin's namespace, in block metadata and nowhere else.
        "shop.NestedForeignString": (
            "shop/NestedForeignString.hx",
            14,
            'WPX6131: `allowedBlocks` entry `"woocommerce/product-image"` names a block by string. Fix: Write '
            '`ForeignBlock.named("woocommerce/product-image")` for another plugin\'s block, or a block\'s attributes class, '
            "such as `Rack`, or a WordPress block, such as `Paragraph`.",
        ),
        "shop.NestedForeignFormat": (
            "shop/NestedForeignFormat.hx",
            14,
            'WPX6142: `allowedBlocks` entry `ForeignBlock.named("WooCommerce/product-image")` does not hold a block name. '
            "Fix: Write the name as WordPress registers the block: `namespace/name`, each part lowercase letters, digits "
            "and hyphens that start with a letter.",
        ),
        # `$` in a pattern also matches before a final line break; the whole name must match.
        "shop.NestedForeignNewline": (
            "shop/NestedForeignNewline.hx",
            14,
            'WPX6142: `allowedBlocks` entry `ForeignBlock.named("woocommerce/product-image\\n")` does not hold a block '
            "name. Fix: Write the name as WordPress registers the block: `namespace/name`, each part lowercase letters, "
            "digits and hyphens that start with a letter.",
        ),
        "shop.NestedForeignCore": (
            "shop/NestedForeignCore.hx",
            14,
            'WPX6142: `allowedBlocks` entry `ForeignBlock.named("core/paragraph")` names WordPress\'s block `core/paragraph`. '
            "Fix: Write `Paragraph`, or `CoreBlock.Paragraph`.",
        ),
        "shop.NestedForeignOwn": (
            "shop/NestedForeignOwn.hx",
            18,
            'WPX6142: `parent` entry `ForeignBlock.named("shop/shelf")` names `shop/shelf`, a block of this plugin. Fix: '
            "Write its attributes class, `Shelf`.",
        ),
        "shop.NestedForeignTemplate": (
            "shop/editor/ForeignTemplateViews.hx",
            14,
            'WPX6142: The template block `ForeignBlock.named("woocommerce/product-image")` names another plugin\'s block, '
            "which WordPressHx does not place in a template. Fix: Name a block of this plugin by its attributes class, such "
            "as `Rack`, or a WordPress block, such as `Paragraph`.",
        ),
        # An import alias of ForeignBlock is ForeignBlock: the template refuses it as such.
        "shop.NestedForeignAlias": (
            "shop/editor/ForeignAliasViews.hx",
            15,
            'WPX6142: The template block `Foreign.named("woocommerce/product-image")` names another plugin\'s block, '
            "which WordPressHx does not place in a template. Fix: Name a block of this plugin by its attributes class, such "
            "as `Rack`, or a WordPress block, such as `Paragraph`.",
        ),
        "shop.NestedForeignOutside": (
            "shop/editor/ForeignOutsideViews.hx",
            12,
            "WPX6142: `ForeignBlock.named` is outside `parent`, `ancestor` and `allowedBlocks` of a block declaration, so it "
            'names no block. Fix: Move it into one of those lists, as in `allowedBlocks: [ForeignBlock.named("woocommerce/'
            'product-image")]`.',
        ),
        # Typed block supports: layout and spacing, against the pinned block.json schema and the layouts of Gutenberg.
        "shop.SupportsLayoutNoType": (
            "shop/SupportsLayoutNoType.hx",
            14,
            "WPX6029: `supports.layout` sets `justifyContent` but no `type`, so WordPress lays the blocks out in the flow "
            "layout, which does not read it. Fix: Write `type: Flex` or `type: Constrained`, the layouts that read "
            "`justifyContent`, or remove it.",
        ),
        "shop.SupportsLayoutProperty": (
            "shop/SupportsLayoutProperty.hx",
            14,
            "WPX6029: `supports.layout` sets `contentSize`, which the flex layout does not read. Fix: Write "
            "`type: Constrained`, the layout that reads `contentSize`, or remove it.",
        ),
        "shop.SupportsLayoutJustify": (
            "shop/SupportsLayoutJustify.hx",
            14,
            "WPX6029: `supports.layout` sets `justifyContent: SpaceBetween`, which the vertical flex layout does not offer. "
            "Fix: Write `Left`, `Center`, `Right` or `Stretch`.",
        ),
        "shop.SupportsLayoutConstrainedJustify": (
            "shop/SupportsLayoutConstrainedJustify.hx",
            14,
            "WPX6029: `supports.layout` sets `justifyContent: Stretch`, which the constrained layout does not offer. Fix: "
            "Write `Left`, `Center` or `Right`.",
        ),
        "shop.SupportsLayoutAlign": (
            "shop/SupportsLayoutAlign.hx",
            14,
            "WPX6029: `supports.layout` sets `verticalAlignment: SpaceBetween`, which the horizontal flex layout does not "
            "offer. Fix: Write `Top`, `Center`, `Bottom` or `Stretch`.",
        ),
        "shop.SupportsLayoutFlag": (
            "shop/SupportsLayoutFlag.hx",
            14,
            "WPX6029: `supports.layout` sets `allowWrap`, which only the flex layout reads, and the grid layout cannot "
            "switch to it without `allowSwitching: true`. Fix: Remove `allowWrap`, or write `type: Flex` or "
            "`allowSwitching: true`.",
        ),
        "shop.SupportsLayoutLength": (
            "shop/SupportsLayoutLength.hx",
            14,
            "WPX6029: `supports.layout` sets `minimumColumnWidth` to `\"12\"`, which is not a CSS length. Fix: Write a "
            "number with a unit, such as `\"12rem\"`, or a custom property, such as `\"var(--wp--style--global--content-size)\"`.",
        ),
        "shop.SupportsLayoutType": (
            "shop/SupportsLayoutType.hx",
            14,
            "WPX6029: `supports.layout` sets `type` to `Column`, which is not a `LayoutType`. Fix: Write `Flex`, `Grid` "
            "or `Constrained`, or leave `type` out for the flow layout.",
        ),
        "shop.SupportsLayoutEmpty": (
            "shop/SupportsLayoutEmpty.hx",
            14,
            "WPX6029: `supports.layout` is `{}`, which says no more than `true`. Fix: Write `layout: true`, or give the "
            "layout a `type`.",
        ),
        # block.json's shape copied into Haxe, and a support that the compile does not type yet.
        "shop.SupportsLayoutDefault": (
            "shop/SupportsLayoutDefault.hx",
            14,
            "WPX6029: `supports.layout` has no `default`: write the default layout's `type` and properties in `layout` "
            "itself. Fix: Move them up, as in `layout: {type: Flex, flexWrap: NoWrap}`.",
        ),
        "shop.SupportsShadow": (
            "shop/SupportsShadow.hx",
            14,
            "WPX6029: `supports.shadow` is not typed yet. Fix: Remove `shadow`.",
        ),
        "shop.SupportsSpacingMixed": (
            "shop/SupportsSpacingMixed.hx",
            14,
            "WPX6029: `supports.spacing.padding` mixes sides and axes, which the block.json schema does not allow. Fix: "
            "Write sides (`Top`, `Right`, `Bottom`, `Left`) or axes (`Vertical`, `Horizontal`), not both.",
        ),
        "shop.SupportsSpacingEmpty": (
            "shop/SupportsSpacingEmpty.hx",
            14,
            "WPX6029: `supports.spacing.margin` is empty, so an author may set no side. Fix: Name the sides, write "
            "`true` for all of them, or remove `margin`.",
        ),
        "shop.SupportsSpacingEmptyObject": (
            "shop/SupportsSpacingEmptyObject.hx",
            14,
            "WPX6029: `supports.spacing` is `{}`, which turns on nothing. Fix: Name `padding`, `margin` or `blockGap`, or "
            "remove `spacing`.",
        ),
        "shop.SupportsSpacingUnknown": (
            "shop/SupportsSpacingUnknown.hx",
            14,
            "WPX6029: `supports.spacing` has no `background`. Fix: Write `margin`, `padding` or `blockGap`.",
        ),
        "shop.SupportsLayoutTwice": (
            "shop/SupportsLayoutTwice.hx",
            14,
            "WPX6029: `supports.layout` sets `flexWrap` twice. Fix: Remove one of them.",
        ),
        "shop.SupportsLayoutColumns": (
            "shop/SupportsLayoutColumns.hx",
            14,
            "WPX6029: `supports.layout` sets `columnCount` to `0`, which is not a whole number of columns. Fix: Write a "
            "whole number from 1, such as `3`.",
        ),
        "shop.SupportsSpacingTwice": (
            "shop/SupportsSpacingTwice.hx",
            14,
            "WPX6029: `supports.spacing.padding` names `Top` twice. Fix: Remove one of them.",
        ),
        "shop.SupportsLayoutInheriting": (
            "shop/SupportsLayoutInheriting.hx",
            14,
            "WPX6029: `supports.layout` sets `allowJustification`, which only the flex and constrained layouts read, and "
            "the flow layout reaches none of them: `allowInheriting: false` hides its content width toggle, and "
            "`allowSwitching` is not true. Fix: Remove `allowJustification`, or remove `allowInheriting: false`.",
        ),
        "shop.SupportsLayoutOwnClass": (
            "shop/editor/TrayOwnClassViews.hx",
            19,
            "WPX6146: `shop/tray` declares `supports.layout`, but its save view gives the element that holds the inner "
            "blocks the class `tray`, which the block's own class `wp-block-shop-tray` contains, so WordPress gives the "
            "layout classes to the block's own element. Fix: Give the element a class that `wp-block-shop-tray` does not "
            "contain, as in `{className: \"tray__items\"}`.",
        ),
        "shop.SupportsLayoutUnreadClass": (
            "shop/editor/TrayUnreadViews.hx",
            21,
            "WPX6146: `shop/tray` declares `supports.layout`, but the compiler cannot read the class of the element that "
            "its save view writes the inner blocks in, and WordPress finds that element by its class. Fix: Write the props "
            "in the call: `InnerBlocksProps.save(props, BlockProps.save({}))` for the block's own element, or "
            "`{className: \"tray__items\"}` for an element inside it.",
        ),
        # The layout's checks after typing: it needs inner blocks, a static block, and an element that WordPress can find.
        "shop.SupportsLayoutNoInner": (
            "shop/SupportsLayoutNoInner.hx",
            14,
            "WPX6144: `shop/bookmark` declares `supports.layout`, which lays out the blocks that a block holds, but no "
            "edit view calls `InnerBlocksProps.edit` with its props, so it holds none. Fix: Spread "
            "`InnerBlocksProps.edit(props, BlockProps.edit({}))` on the element of its edit view that holds the blocks, or "
            "remove `layout`.",
        ),
        "shop.SupportsLayoutDynamic": (
            "shop/SupportsLayoutDynamic.hx",
            15,
            "WPX6145: `shop/crate` declares `supports.layout`, but it is a dynamic block, and WordPress puts its layout "
            "classes on the first element that its render function writes, which WordPressHx does not check yet. Fix: "
            "Declare it with `Blocks.staticBlock`, or remove `layout`.",
        ),
        "shop.SupportsLayoutNoClass": (
            "shop/editor/TrayBareViews.hx",
            19,
            "WPX6146: `shop/tray` declares `supports.layout`, but its save view writes the inner blocks in an element "
            "without a class, and WordPress finds the element that gets the layout classes by its class. Fix: Give the "
            "element a class, as in `InnerBlocksProps.save(props, {className: \"tray__items\"})`.",
        ),
        # Block styles (block.json's styles): a name that becomes the is-style-<name> class, a label, one default.
        # The rules on names follow how the pinned Gutenberg and WordPress 7.0 read is-style- classes (BlockStyles.hx).
        "shop.StylesName": (
            "shop/StylesName.hx",
            14,
            "WPX6035: `styles` names a style `Framed box`, which is not a plain class name: WordPress adds "
            "`is-style-<name>` to the block's class and to CSS selectors as it is. Fix: Write ASCII letters, digits, `-` "
            "and `_` only, as in `framed-box`.",
        ),
        "shop.StylesTrailingDash": (
            "shop/StylesTrailingDash.hx",
            14,
            "WPX6035: `styles` names a style `framed-`, which ends with `-`: WordPress reads `is-style-framed-` as the "
            "style `framed`, so a theme's styles for it in theme.json (`styles.blocks.<block>.variations.<name>`) would not "
            "apply. Fix: Remove the last `-`, as in `framed`.",
        ),
        "shop.StylesNumbered": (
            "shop/StylesNumbered.hx",
            14,
            "WPX6035: `styles` names a style `framed--2`, which has `--` before a digit: WordPress writes its own "
            "theme.json classes in that form and would mistake this one for one of them, so a theme's styles for it in "
            "theme.json (`styles.blocks.<block>.variations.<name>`) would not apply. Fix: Write one `-`, as in `framed-2`.",
        ),
        "shop.StylesDefaultPrefix": (
            "shop/StylesDefaultPrefix.hx",
            14,
            "WPX6035: `styles` names a style `default-dark`: WordPress reads a class that starts with `is-style-default` "
            "as no style, so a theme's styles for it in theme.json (`styles.blocks.<block>.variations.<name>`) would not "
            "apply. Fix: Start the name with another word, as in `dark`.",
        ),
        "shop.StylesDefaultName": (
            "shop/StylesDefaultName.hx",
            14,
            "WPX6035: `styles` names a style `default` that is not the default style: the editor and WordPress take "
            "`is-style-default` for no style. Fix: Write `isDefault: true` on it, or name it another word.",
        ),
        "shop.StylesTwice": (
            "shop/StylesTwice.hx",
            16,
            "WPX6035: `styles` names the style `framed` twice. Fix: Remove one of them, or rename one.",
        ),
        "shop.StylesTwoDefaults": (
            "shop/StylesTwoDefaults.hx",
            16,
            "WPX6035: `styles` makes both `plain` and `boxed` the default style, but a block has only one. Fix: Keep "
            "`isDefault: true` on one of them.",
        ),
        "shop.StylesKey": (
            "shop/StylesKey.hx",
            15,
            "WPX6035: A block style has no `inlineStyle`: block.json's styles take only `name`, `label` and `isDefault`. "
            "Fix: Remove `inlineStyle`, and put the style's CSS in the block's `style` stylesheet under "
            "`.wp-block-shop-rack.is-style-framed`.",
        ),
        "shop.StylesTypo": (
            "shop/StylesTypo.hx",
            14,
            "WPX6035: A block style has no `lable`: block.json's styles take only `name`, `label` and `isDefault`. Fix: "
            "Remove `lable`, or rename it to `name`, `label` or `isDefault`.",
        ),
        "shop.StylesKeyTwice": (
            "shop/StylesKeyTwice.hx",
            14,
            "WPX6035: A block style sets `name` twice. Fix: Remove one of them.",
        ),
        "shop.StylesNoLabel": (
            "shop/StylesNoLabel.hx",
            14,
            "WPX6035: A block style needs a `name` and a `label`. Fix: Write `{name: \"framed\", label: \"Framed\"}`.",
        ),
        "shop.StylesNameValue": (
            "shop/StylesNameValue.hx",
            14,
            "WPX6035: A block style's `name` is `\"fra\" + \"med\"`, not a non-empty string literal. Fix: Write it in the "
            "declaration, as in `name: \"framed\"`.",
        ),
        "shop.StylesLabelValue": (
            "shop/StylesLabelValue.hx",
            14,
            "WPX6035: A block style's `label` is `tr(\"Framed\")`, not a non-empty string literal. Fix: Write the text "
            "in double quotes, as in `label: \"Framed\"`. WordPress translates block.json labels itself, so `tr` is not "
            "needed.",
        ),
        "shop.StylesInterpolated": (
            "shop/StylesInterpolated.hx",
            14,
            "WPX6035: A block style's `label` is `'$label'`, a single-quoted string with `$`, which Haxe reads as "
            "interpolation. Fix: Write it in double quotes.",
        ),
        "shop.StylesBlankLabel": (
            "shop/StylesBlankLabel.hx",
            14,
            "WPX6035: A block style's `label` is `\" \"`: the Styles panel shows it, so it needs a word and no control "
            "character. Fix: Write the label, as in `label: \"Framed\"`.",
        ),
        "shop.StylesLabelControl": (
            "shop/StylesLabelControl.hx",
            14,
            "WPX6035: A block style's `label` is `\"Framed\\n\"`: the Styles panel shows it, so it needs a word and no "
            "control character. Fix: Write the label, as in `label: \"Framed\"`.",
        ),
        "shop.StylesDefaultValue": (
            "shop/StylesDefaultValue.hx",
            14,
            "WPX6035: A block style's `isDefault` is `1`, not `true` or `false`. Fix: Write `isDefault: true`, or leave "
            "it out.",
        ),
        "shop.StylesNotArray": (
            "shop/StylesNotArray.hx",
            14,
            "WPX6035: `styles` is `\"assets/rack.css\"`, not an array literal. Fix: Write `styles: [{name: \"plain\", "
            "label: \"Plain\", isDefault: true}, ...]`. For the block's stylesheet, write `style: \"assets/rack.css\"`.",
        ),
        "shop.StylesNotObject": (
            "shop/StylesNotObject.hx",
            14,
            "WPX6035: A block style is `\"framed\"`, not an object literal. Fix: Write `{name: \"framed\", label: "
            "\"Framed\"}`.",
        ),
        "shop.StylesEmpty": (
            "shop/StylesEmpty.hx",
            14,
            "WPX6035: `styles` is empty, so the block has no style to choose. Fix: Name the styles, or remove `styles`.",
        ),
        "shop.StylesNoClassName": (
            "shop/StylesNoClassName.hx",
            15,
            "WPX6035: `styles` needs the block's `className` attribute, which `supports: {customClassName: false}` "
            "removes, so a chosen style is not saved. Fix: Remove `customClassName: false`, or remove `styles`.",
        ),
        # Block variations (block.json's variations): typed attributes, inner blocks as a Template, scope and isActive.
        "shop.VariationsUnknownAttribute": (
            "shop/VariationsUnknownAttribute.hx",
            27,
            "WPX6036: A block variation's `attributes` set `tones`, which is not an attribute of `shop/deck`. Fix: Name "
            "`columns`, `framed` or `tone`.",
        ),
        "shop.VariationsAttributeType": (
            "shop/VariationsAttributeType.hx",
            27,
            "WPX6036: A block variation sets `columns` to `\"two\"`, a `String`, but `columns` of `shop/deck` is an `Int`. "
            "Fix: Write an `Int`.",
        ),
        "shop.VariationsEnumValue": (
            "shop/VariationsEnumValue.hx",
            18,
            "WPX6036: A block variation sets `accent` to `\"alert\"`, but `accent` of `shop/gauge` is a "
            "`shop.editor.GaugeAccent`. Fix: Write one of its constructors, `Plain` or `Alert`.",
        ),
        "shop.VariationsNull": (
            "shop/VariationsNull.hx",
            27,
            "WPX6036: A block variation sets `tone` to `null`, which the editor reads back as the attribute's default after "
            "a reload. Fix: Leave `tone` out, and the block starts with its default.",
        ),
        "shop.VariationsSupportAttribute": (
            "shop/VariationsSupportAttribute.hx",
            27,
            "WPX6036: A block variation's `attributes` set `className`, an attribute that WordPress adds to a block for a "
            "support or to every block: WordPressHx does not type those in a variation yet. Fix: Remove `className`.",
        ),
        "shop.VariationsAttributeValue": (
            "shop/VariationsAttributeValue.hx",
            27,
            "WPX6036: A block variation sets `tone` to `\"no\" + \"te\"`, which is not a literal: `block.json` holds the "
            "value as written. Fix: Write a literal or an inline constant.",
        ),
        "shop.VariationsAttributesNotObject": (
            "shop/VariationsAttributesNotObject.hx",
            27,
            "WPX6036: A block variation's `attributes` are `[\"tone\"]`, not an object literal. Fix: Write them in the "
            "declaration, as in `attributes: {columns: 1}`.",
        ),
        "shop.VariationsAttributeTwice": (
            "shop/VariationsAttributeTwice.hx",
            27,
            "WPX6036: A block variation's `attributes` set `tone` twice. Fix: Remove one of them.",
        ),
        "shop.VariationsScopeNotArray": (
            "shop/VariationsScopeNotArray.hx",
            27,
            "WPX6036: A variation's `scope` is `Inserter`, not an array literal. Fix: Write `scope: [Inserter]`.",
        ),
        "shop.VariationsTwice": (
            "shop/VariationsTwice.hx",
            25,
            "WPX6036: `variations` names the variation `notes` twice. Fix: Remove one of them, or rename one.",
        ),
        "shop.VariationsTwoDefaults": (
            "shop/VariationsTwoDefaults.hx",
            25,
            "WPX6036: `variations` makes both `notes` and `quiet` defaults without `isActive`, and both have the `Block` "
            "scope (a variation without `scope` has `Inserter` and `Block`): when no variation matches, the editor shows "
            "the first as active, and a variation picker takes the last. Fix: Write `scope: [Inserter]` on both, or keep "
            "`isDefault: true` on one, or give one an `isActive`.",
        ),
        "shop.VariationsActiveUnknown": (
            "shop/VariationsActiveUnknown.hx",
            28,
            "WPX6036: `isActive` names `tones`, which is not an attribute of `shop/deck`. Fix: Name `columns`, `framed` "
            "or `tone`.",
        ),
        "shop.VariationsActiveUnset": (
            "shop/VariationsActiveUnset.hx",
            28,
            "WPX6036: `isActive` names `columns`, which the variation's `attributes` do not set, so the editor never "
            "shows `notes` as active. Fix: Set `columns` in `attributes`, or remove it from `isActive`.",
        ),
        "shop.VariationsActiveNotArray": (
            "shop/VariationsActiveNotArray.hx",
            28,
            "WPX6036: `isActive` is `\"tone\"`, not an array of attribute names. Fix: Write `isActive: [\"tone\"]`.",
        ),
        "shop.VariationsActiveTwice": (
            "shop/VariationsActiveTwice.hx",
            28,
            "WPX6036: `isActive` names `tone` twice. Fix: Remove one of them.",
        ),
        "shop.VariationsActiveSame": (
            "shop/VariationsActiveSame.hx",
            34,
            "WPX6036: The variations `notes` and `loud` both set `tone` to `\"note\"`, the attribute of their `isActive`, so "
            "the block toolbar never shows `loud` as active: it shows the first that matches. Fix: Set another `tone` in "
            "`loud`, or add another attribute that `loud` sets to its `isActive`, such as `columns`.",
        ),
        "shop.VariationsActiveName": (
            "shop/VariationsActiveName.hx",
            28,
            "WPX6036: `isActive` is `[tone]`, not an array of attribute names. Fix: Write `isActive: [\"tone\"]`.",
        ),
        "shop.VariationsActiveArray": (
            "shop/VariationsActiveArray.hx",
            20,
            "WPX6036: `isActive` names `marks`, an array, which the editor matches only while it is the same object, so "
            "after a reload `marked` no longer shows as active. Fix: Remove `marks` from `isActive`, and name one that "
            "`marked` sets, such as `accent`.",
        ),
        "shop.VariationsActiveLocal": (
            "shop/VariationsActiveLocal.hx",
            20,
            "WPX6036: `isActive` names `open`, whose role is `Local`: WordPress does not save it, so after a reload "
            "`opened` no longer shows as active. Fix: Remove `open` from `isActive`, and name one that `opened` sets, such "
            "as `accent`.",
        ),
        "shop.VariationsActiveEmpty": (
            "shop/VariationsActiveEmpty.hx",
            28,
            "WPX6036: `isActive` is empty, so the editor never shows `notes` as active. Fix: Name the attributes that "
            "tell it, as in `isActive: [\"tone\"]`, or remove `isActive`.",
        ),
        "shop.VariationsTemplateAllowed": (
            "shop/VariationsTemplateAllowed.hx",
            27,
            "WPX6139: WordPressHx requires every block of a template to be one that the editor lets an author insert there: "
            "the variation `quoted` of `shop/deck` puts `core/quote` in `shop/deck`, whose `allowedBlocks` leaves it out. "
            "Fix: Add `Quote` to `allowedBlocks` of `Deck`, or remove it from the variation's `innerBlocks`.",
        ),
        "shop.VariationsTemplateAttribute": (
            "shop/VariationsTemplateAttribute.hx",
            27,
            "WPX6036: `Template.block`'s `attributes` set `txt`, which is not an attribute of `shop/note`. Fix: Name `text`.",
        ),
        "shop.VariationsTemplateAttributeTwice": (
            "shop/VariationsTemplateAttributeTwice.hx",
            27,
            "WPX6036: `Template.block` sets `text` twice. Fix: Remove one of them.",
        ),
        "shop.VariationsTemplateAttributeType": (
            "shop/VariationsTemplateAttributeType.hx",
            27,
            "WPX6036: `Template.block` sets `text` to `5`, an `Int`, but `text` of `shop/note` is a `String`. Fix: Write a "
            "`String`.",
        ),
        "shop.VariationsTransformInner": (
            "shop/VariationsTransformInner.hx",
            27,
            "WPX6036: The variation `quiet` gives inner blocks, but its `scope` is `[Transform]`: the switcher sets only "
            "attributes, so nothing creates the blocks. Fix: Write `scope: [Inserter, Transform]`, or remove `innerBlocks`.",
        ),
        "shop.VariationsLockedTemplate": (
            "shop/VariationsLockedTemplate.hx",
            32,
            "WPX6036: The variation `headed` starts `Deck` with `Heading`, `Paragraph`, but `LockedDeckViews.edit` locks its "
            "template to `Paragraph` with `templateLock: All`, so the editor makes the blocks follow the template. Fix: Write "
            "`innerBlocks: [Template.block(Paragraph)]`, or remove `innerBlocks`.",
        ),
        "shop.VariationsLockedEmpty": (
            "shop/VariationsLockedEmpty.hx",
            18,
            "WPX6036: The variation `grouped` starts `Deck` with `Group` holding `Paragraph`, but `EmptyGroupDeckViews.edit` "
            "locks its template to `Group` holding nothing with `templateLock: All`, so the editor makes the blocks follow "
            "the template. Fix: Write `innerBlocks: [Template.block(Group, {}, [])]`, or remove `innerBlocks`.",
        ),
        "shop.VariationsLockedNested": (
            "shop/VariationsLockedNested.hx",
            26,
            "WPX6036: The variation `binned` starts `Bin` with `Heading`, but `BinViews.edit` locks its template to "
            "`Paragraph` with `templateLock: ContentOnly`, so the editor makes the blocks follow the template. Fix: Give "
            "`Bin` the blocks `[Template.block(Paragraph)]` in `innerBlocks`, or remove the blocks inside it.",
        ),
        "shop.VariationsBlockScope": (
            "shop/VariationsBlockScope.hx",
            27,
            "WPX6036: A variation's `scope` is `[Block]`, the variation picker of a block's placeholder, which a WordPressHx "
            "block does not show, so the editor offers `picked` nowhere. Fix: Write `scope: [Inserter]` or `scope: "
            "[Transform]`, or add one of them to `[Block]`.",
        ),
        "shop.VariationsBlockInner": (
            "shop/VariationsBlockInner.hx",
            27,
            "WPX6036: The variation `picked` gives inner blocks, but its `scope` is `[Block, Transform]`: the switcher sets "
            "only attributes, and a WordPressHx block shows no variation picker, so nothing creates the blocks. Fix: Write "
            "`scope: [Inserter, Block, Transform]`, or remove `innerBlocks`.",
        ),
        "shop.VariationsTemplateEntry": (
            "shop/VariationsTemplateEntry.hx",
            27,
            "WPX6136: The template entry `[\"shop/note\"]` is not a `Template.block` call. Fix: Write each entry as "
            "`Template.block(Card, {title: \"First\"})`.",
        ),
        "shop.VariationsNoInnerBlocks": (
            "shop/VariationsNoInnerBlocks.hx",
            20,
            "WPX6137: The variation `pair` of `shop/note` gives it inner blocks, but no edit view calls "
            "`InnerBlocksProps.edit` with the props of `shop/note`, so it holds none. Fix: Spread "
            "`InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `Note`, or remove `innerBlocks`.",
        ),
        "shop.VariationsScope": (
            "shop/VariationsScope.hx",
            27,
            "WPX6036: A variation's `scope` names `Sidebar`, which is not a `VariationScope`. Fix: Write `Inserter`, "
            "`Block` or `Transform`.",
        ),
        "shop.VariationsScopeEmpty": (
            "shop/VariationsScopeEmpty.hx",
            27,
            "WPX6036: A variation's `scope` is empty, so the editor offers `notes` nowhere. Fix: Name where, as in "
            "`scope: [Inserter]`, or remove `scope`.",
        ),
        "shop.VariationsScopeTwice": (
            "shop/VariationsScopeTwice.hx",
            27,
            "WPX6036: A variation's `scope` names `Inserter` twice. Fix: Remove one of them.",
        ),
        "shop.VariationsKey": (
            "shop/VariationsKey.hx",
            27,
            "WPX6036: A block variation's `keywords` is not typed yet. Fix: Remove `keywords`.",
        ),
        "shop.VariationsTypo": (
            "shop/VariationsTypo.hx",
            26,
            "WPX6036: A block variation has no `titel`: WordPressHx takes `name`, `title`, `description`, `icon`, "
            "`attributes`, `innerBlocks`, `scope`, `isActive` and `isDefault`. Fix: Remove `titel`, or rename it to one of them.",
        ),
        "shop.VariationsKeyTwice": (
            "shop/VariationsKeyTwice.hx",
            27,
            "WPX6036: A block variation sets `title` twice. Fix: Remove one of them.",
        ),
        "shop.VariationsNoTitle": (
            "shop/VariationsNoTitle.hx",
            24,
            "WPX6036: A block variation needs a `name` and a `title`. Fix: Write `{name: \"wide\", title: \"Wide\"}`.",
        ),
        "shop.VariationsInterpolated": (
            "shop/VariationsInterpolated.hx",
            26,
            "WPX6036: A block variation's `title` is `'Deck $tone'`, a single-quoted string with `$`, which Haxe reads as "
            "interpolation. Fix: Write it in double quotes.",
        ),
        "shop.VariationsTitleControl": (
            "shop/VariationsTitleControl.hx",
            26,
            "WPX6036: A block variation's `title` is `\"Note\\tdeck\"`: the inserter shows it, so it needs a word and no "
            "control character. Fix: Write the title, as in `title: \"Wide\"`.",
        ),
        "shop.VariationsTitleTr": (
            "shop/VariationsTitleTr.hx",
            26,
            "WPX6036: A block variation's `title` is `tr(\"Note deck\")`, not a non-empty string literal. Fix: Write the "
            "title in double quotes, as in `title: \"Note deck\"`. WordPress translates block.json titles itself, so `tr` "
            "is not needed.",
        ),
        "shop.VariationsTitle": (
            "shop/VariationsTitle.hx",
            26,
            "WPX6036: A block variation's `title` is `\" \"`: the inserter shows it, so it needs a word and no control "
            "character. Fix: Write the title, as in `title: \"Wide\"`.",
        ),
        "shop.VariationsName": (
            "shop/VariationsName.hx",
            25,
            "WPX6036: A block variation's `name` is `Deck`, not a non-empty string literal. Fix: Write it in the "
            "declaration, as in `name: \"wide\"`.",
        ),
        "shop.VariationsIcon": (
            "shop/VariationsIcon.hx",
            27,
            "WPX6036: A block variation's `icon` is `\"Index Card\"`, not a Dashicon name. Fix: Write the name in "
            "lowercase with `-`, as in `icon: \"index-card\"`.",
        ),
        "shop.VariationsDefaultValue": (
            "shop/VariationsDefaultValue.hx",
            27,
            "WPX6036: A block variation's `isDefault` is `\"yes\"`, not `true` or `false`. Fix: Write `isDefault: "
            "true`, or leave it out.",
        ),
        "shop.VariationsEmpty": (
            "shop/VariationsEmpty.hx",
            23,
            "WPX6036: `variations` is empty. Fix: Declare the variations, or remove `variations`.",
        ),
        "shop.VariationsNotArray": (
            "shop/VariationsNotArray.hx",
            23,
            "WPX6036: `variations` is `\"variations.php\"`, not an array literal: WordPressHx writes the variations "
            "into `block.json` and does not take a PHP file of them. Fix: Write `variations: [{name: \"wide\", title: "
            "\"Wide\"}, ...]`.",
        ),
        "shop.VariationsNotObject": (
            "shop/VariationsNotObject.hx",
            23,
            "WPX6036: A block variation is `\"notes\"`, not an object literal. Fix: Write `{name: \"wide\", title: "
            "\"Wide\"}`.",
        ),
        # Block transforms (registerBlockType's transforms): typed block references and functions, and transforms that the
        # editor would never use or that would lose inner blocks.
        "shop.TransformsUndeclared": (
            "shop/TransformsUndeclared.hx",
            27,
            "WPX6037: A `from` transform's `block` `Deck` is the class `shop.editor.Deck`, which no block of "
            "`WordPress.plugin` has as its attributes class. Fix: Add `Blocks.staticBlock(Deck, ...)` to `blocks`, or name "
            "the attributes class of another block, such as `Tag`.",
        ),
        "shop.TransformsWrongType": (
            "shop/TransformsWrongType.hx",
            27,
            "WPX6037: A `from` transform's `transform` is `TagTransforms.same`, a `(tag : shop.editor.Tag) -> "
            "shop.editor.Tag`, but it must map `Tag` to `TagList`, or `Array<Tag>` to `TagList` to merge several selected "
            "blocks. Fix: Give it the type `(tag:Tag) -> TagList`.",
        ),
        "shop.TransformsSelf": (
            "shop/TransformsSelf.hx",
            26,
            "WPX6037: `TagList`'s `from` transform names `TagList` itself, but a transform turns a block into another one."
            " Fix: Name another block, such as `Tag`, or remove the transform.",
        ),
        "shop.TransformsCore": (
            "shop/TransformsCore.hx",
            26,
            "WPX6037: A `from` transform's `block` `Paragraph` names WordPress's block `core/paragraph`, whose attributes "
            "WordPressHx does not type yet (wordpresshx-sdk-065.6), so it cannot type the transform's function. Fix: Name a"
            " block of this plugin by its attributes class, such as `Tag`.",
        ),
        "shop.TransformsForeign": (
            "shop/TransformsForeign.hx",
            26,
            "WPX6037: A `from` transform's `block` `ForeignBlock.named(\"acme/badge\")` names another plugin's block, whose "
            "attributes WordPressHx does not know, so it cannot type the transform's function. Fix: Name a block of this "
            "plugin by its attributes class, such as `Tag`.",
        ),
        "shop.TransformsRichText": (
            "shop/TransformsRichText.hx",
            27,
            "WPX6037: `Caption`'s `to` transform into `Tag` cannot take the rich-text attribute `text`: the editor holds "
            "rich text as a `RichTextData` value, not the `String` that `Caption` declares, so the transform's function "
            "would read another type. Fix: Remove the transform; WordPressHx does not convert rich text in a transform yet "
            "(wordpresshx-sdk-065.20).",
        ),
        "shop.TransformsInnerLost": (
            "shop/TransformsInnerLost.hx",
            33,
            "WPX6037: `Deck`'s `to` transform into `Tag` would lose its inner blocks, as the edit view of `Tag` shows none."
            " Fix: Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `Tag`, or "
            "remove the transform.",
        ),
        "shop.TransformsNeverUsed": (
            "shop/TransformsNeverUsed.hx",
            33,
            "WPX6037: The editor never uses `TagTransforms.listOf` in `TagList`'s `from`: for one `Tag` it takes "
            "`TagTransforms.listOf` in `Tag`'s `to`, because a source's `to` comes before a target's `from`. Fix: Remove "
            "one of the two.",
        ),
        "shop.TransformsShadowed": (
            "shop/TransformsShadowed.hx",
            29,
            "WPX6037: The editor never uses `TagTransforms.listOf` in `TagList`'s `from`: for one `Tag` it takes "
            "`TagTransforms.merge`, which comes first and also takes one block, and for several it needs a function of "
            "`Array<Tag>`. Fix: Move `{block: Tag, transform: TagTransforms.listOf}` before `TagTransforms.merge`, or "
            "remove it.",
        ),
        "shop.TransformsNotObject": (
            "shop/TransformsNotObject.hx",
            23,
            "WPX6037: `transforms` is `\"transforms.js\"`, not an object literal. Fix: Write `transforms: {from: [{block: "
            "Tag, transform: TagListTransforms.fromTag}]}`.",
        ),
        "shop.TransformsEmpty": (
            "shop/TransformsEmpty.hx",
            23,
            "WPX6037: `transforms` is empty. Fix: Write `from` or `to` transforms, as in `transforms: {from: [{block: Tag, "
            "transform: TagListTransforms.fromTag}]}`, or remove `transforms`.",
        ),
        "shop.TransformsKey": (
            "shop/TransformsKey.hx",
            24,
            "WPX6037: `transforms` has no `into`: WordPressHx takes `from` and `to`. Fix: Remove `into`, or rename it to "
            "one of them.",
        ),
        "shop.TransformsFromNotArray": (
            "shop/TransformsFromNotArray.hx",
            24,
            "WPX6037: `transforms.from` is `TagTransforms.merge`, not an array literal. Fix: Write `from: [{block: Tag, "
            "transform: TagListTransforms.fromTag}]`.",
        ),
        "shop.TransformsFromEmpty": (
            "shop/TransformsFromEmpty.hx",
            24,
            "WPX6037: `transforms.from` is empty. Fix: Write its transforms, or remove `from`.",
        ),
        "shop.TransformsType": (
            "shop/TransformsType.hx",
            26,
            "WPX6037: A transform's `type` is not written: WordPressHx takes `block` transforms, from one block of the "
            "plugin to another, and writes `type: \"block\"` itself; `raw`, `shortcode`, `prefix`, `enter` and `files` "
            "transforms are not typed yet. Fix: Remove `type`.",
        ),
        "shop.TransformsMultiKey": (
            "shop/TransformsMultiKey.hx",
            28,
            "WPX6037: A transform's `isMultiBlock` is not written: WordPressHx reads it from the function, and one that "
            "takes an array, such as `Array<Tag>`, merges several selected blocks. Fix: Remove `isMultiBlock`.",
        ),
        "shop.TransformsNoFunction": (
            "shop/TransformsNoFunction.hx",
            25,
            "WPX6037: A transform needs a `block` and a `transform`. Fix: Write `{block: Tag, transform: "
            "TagListTransforms.fromTag}`.",
        ),
        "shop.TransformsBlocks": (
            "shop/TransformsBlocks.hx",
            26,
            "WPX6037: A transform names one block, in `block`: its function takes that block's attributes. Fix: Write "
            "`block: Tag`, and a transform for each block.",
        ),
        "shop.TransformsDynamic": (
            "shop/TransformsDynamic.hx",
            26,
            "WPX6037: `Banner`'s `to` transform into `Tag` is not typed yet, as `Banner` is a dynamic block. Fix: Declare "
            "it on `Tag` as `from: [{block: Banner, transform: ...}]`.",
        ),
        "shop.TransformsLockedTarget": (
            "shop/TransformsLockedTarget.hx",
            35,
            "WPX6037: `Tray`'s `to` transform into `Deck` would make its inner blocks follow the locked template of `Deck`:"
            " the edit view `LockedDeckViews.edit` locks it with `templateLock: All`, so the editor drops or replaces the "
            "blocks that differ. Fix: Remove the lock from `LockedDeckViews.edit`, or remove the transform.",
        ),
        "shop.TransformsHiddenTarget": (
            "shop/TransformsHiddenTarget.hx",
            19,
            "WPX6037: `Tag`'s `to` transform into `TagList` is never offered: `supports: {inserter: false}` keeps "
            "`TagList` out of the inserter, so the toolbar's switcher never lists it. Fix: Remove `inserter: false` from "
            "the supports of `TagList`, or remove the transform.",
        ),
        "shop.TransformsNullResult": (
            "shop/TransformsNullResult.hx",
            27,
            "WPX6037: A `from` transform's `transform` is `TagTransforms.maybeList`, which returns "
            "`Null<shop.editor.TagList>`, but WordPress makes the block from the result, so it must be a `TagList`. Fix: "
            "Return a `TagList`, not `Null<TagList>`.",
        ),
        "shop.TransformsInnerLostFrom": (
            "shop/TransformsInnerLostFrom.hx",
            21,
            "WPX6037: `Tag`'s `from` transform from `Deck` would lose the inner blocks of `Deck`, as the edit view of `Tag` "
            "shows none. Fix: Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of "
            "`Tag`, or remove the transform.",
        ),
        "shop.TransformsNeverUsedMulti": (
            "shop/TransformsNeverUsedMulti.hx",
            29,
            "WPX6037: The editor never uses `TagTransforms.mergeReversed` in `TagList`'s `from`: for one `Tag` and for "
            "several it takes `TagTransforms.merge`, which comes first. Fix: Remove one of the two.",
        ),
        "shop.TransformsNeverUsedTwice": (
            "shop/TransformsNeverUsedTwice.hx",
            29,
            "WPX6037: The editor never uses `TagTransforms.doubled` in `TagList`'s `from`: for one `Tag` it takes "
            "`TagTransforms.listOf`, which comes first, and for several it needs a function of `Array<Tag>`. Fix: Remove "
            "one of the two.",
        ),
        "shop.TransformsNeverUsedSplit": (
            "shop/TransformsNeverUsedSplit.hx",
            33,
            "WPX6037: The editor never uses `TagTransforms.mergeReversed` in `TagList`'s `from`: for one `Tag` it takes "
            "`TagTransforms.listOf`, and for several `TagTransforms.merge`, which come first. Fix: Remove it, or "
            "`TagTransforms.merge`.",
        ),
        "shop.TransformsWrongArgument": (
            "shop/TransformsWrongArgument.hx",
            27,
            "WPX6037: A `from` transform's `transform` is `TagTransforms.listOfDeck`, a `(deck : shop.editor.Deck) -> "
            "shop.editor.TagList`, but it must map `Tag` to `TagList`, or `Array<Tag>` to `TagList` to merge several "
            "selected blocks. Fix: Give it the type `(tag:Tag) -> TagList`.",
        ),
        "shop.TransformsArity": (
            "shop/TransformsArity.hx",
            27,
            "WPX6037: A `from` transform's `transform` is `TagTransforms.pair`, a `(first : shop.editor.Tag, second : "
            "shop.editor.Tag) -> shop.editor.TagList`, but it must map `Tag` to `TagList`, or `Array<Tag>` to `TagList` to "
            "merge several selected blocks. Fix: Give it the type `(tag:Tag) -> TagList`.",
        ),
        "shop.NestedTemplateEntry": (
            "shop/editor/TemplateEntryViews.hx",
            13,
            'WPX6136: The template entry `["core/paragraph"]` is not a `Template.block` call. Fix: Write each entry as '
            '`Template.block(Card, {title: "First"})`.',
        ),
    }
)

# The registerBlockType calls of an entry point's editor script, hand-written from its declaration: a block's transforms go
# in the settings. WordPress's `blocks` names the other block either way, the source of a `from` transform and the target
# of a `to` transform (switchToBlockType in @wordpress/blocks 15.13.0), so a `from` transform is blockTransform(the other,
# this block, its function) and a `to` transform blockTransform(the other, the other, its function); multiBlockTransform
# for a function of an array. A block without transforms keeps the registration it had before transforms existed.
COMPILING_REGISTRATIONS: dict[str, list[str]] = {
    "shop.TransformsSite": [
        'registerBlockType("shop/tag", {"edit": TagViews.edit, "save": TagViews.save, "deprecated": [], "transforms": '
        '{"from": [StaticBlockRuntime.blockTransform("shop/banner", "shop/tag", TagTransforms.tagOfBanner)], "to": '
        '[StaticBlockRuntime.blockTransform("shop/tag-list", "shop/tag-list", TagTransforms.listOf), '
        'StaticBlockRuntime.blockTransform("shop/banner", "shop/banner", TagTransforms.bannerOf)]}});',
        'registerBlockType("shop/tag-list", {"edit": TagListViews.edit, "save": TagListViews.save, "deprecated": [], '
        '"transforms": {"from": [StaticBlockRuntime.multiBlockTransform("shop/tag", "shop/tag-list", TagTransforms.merge)], '
        '"to": [StaticBlockRuntime.blockTransform("shop/tag", "shop/tag", TagTransforms.first)]}});',
        'registerBlockType("shop/deck", {"edit": DeckViews.edit, "save": DeckViews.save, "deprecated": [], "transforms": '
        '{"from": [], "to": [StaticBlockRuntime.blockTransform("shop/tray", "shop/tray", TagTransforms.trayOf)]}});',
        'registerBlockType("shop/tray", {"edit": TrayViews.edit, "save": TrayViews.save, "deprecated": []});',
        # A dynamic block declares no transforms; the tag's transforms name it.
        'registerBlockType("shop/banner", {"edit": BannerEditor.edit, "save": DynamicBlockRuntime.save});',
    ],
}


def check_registrations(entry_point: str, output: Path) -> None:
    """The registerBlockType calls of the entry point's editor script against COMPILING_REGISTRATIONS."""
    expected = COMPILING_REGISTRATIONS.get(entry_point)
    if expected is None:
        return
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    found = [line.strip() for line in entry.splitlines() if line.strip().startswith("registerBlockType(")]
    if found != expected:
        raise SystemExit(f"{entry_point}: the editor script registers\n" + "\n".join(found) + "\nexpected\n" + "\n".join(expected))


# Negative fixtures that use cast or untyped, written by this script into a scratch source root at run time: the
# repository's weak-type guard refuses both words in every tracked Haxe file. (entry point: (line, message, source))
GENERATED_NEGATIVES: dict[str, tuple[int, str, str]] = {
    # The attributes class of a static block, read only here: its closed set has the rules of one in post meta, also as
    # the items of an array.
    "shop.StaticSetSpace": (
        16,
        "WPHX7067: The value of `shop.Aisle.Back` starts or ends with a space, which a form or an import that trims text removes. "
        'Fix: Write the value of `shop.Aisle.Back` as `"back"`.',
        """package shop;

import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** A block with a list of constants. **/
@:structInit final class StaticSetSpace {
\tpublic final aisles:Array<Aisle> = [];
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [Blocks.staticBlock(StaticSetSpace, {title: "Aisles", category: Widgets, edit: GaugeViews.edit, save: GaugeViews.save})]
\t});
}

enum abstract Aisle(String) {
\tfinal Front = "front";
\tfinal Back = "back ";
}
""",
    ),
    # An attribute of a static block cannot hold a number of an enum abstract, nor a word that is none of its constants.
    "shop.StaticSetInt": (
        8,
        'WPX6015: block attribute aisle has type `shop.IntAisle`, which a block cannot store. Fix: Declare `enum abstract IntAisle(String) '
        '{final Front = "front"; final Back = "back";}`.',
        """package shop;

import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** A block with an enum abstract over Int. **/
@:structInit final class StaticSetInt {
\tpublic final aisle = IntAisle.Front;
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [Blocks.staticBlock(StaticSetInt, {title: "Aisle", category: Widgets, edit: GaugeViews.edit, save: GaugeViews.save})]
\t});
}

enum abstract IntAisle(Int) {
\tfinal Front = 1;
\tfinal Back = 2;
}
""",
    ),
    "shop.StaticSetCast": (
        8,
        "WPX6019: the initializer of block attribute aisle must be one of its constants, `Front` or `Back`",
        """package shop;

import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** A block whose default is no constant. **/
@:structInit final class StaticSetCast {
\tpublic final aisle:CastAisle = cast "gone";
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [Blocks.staticBlock(StaticSetCast, {title: "Aisle", category: Widgets, edit: GaugeViews.edit, save: GaugeViews.save})]
\t});
}

enum abstract CastAisle(String) {
\tfinal Front = "front";
\tfinal Back = "back";
}
""",
    ),
    # A type conversion inside an array would let a string into the gauge's Array<Int> marks.
    "shop.VariationsConversion": (
        18,
        'WPX6036: A block variation sets `marks` to `[1, cast "x"]`, where `cast "x"` skips the type check, so '
        "`block.json` could hold a value that is not an `Array<Int>`. Fix: Write an `Array<Int>` literal.",
        """package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** A variation's array value with a type conversion. **/
final class VariationsConversion {
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [
\t\t\tBlocks.staticBlock(Gauge, {
\t\t\t\ttitle: "Gauge",
\t\t\t\tcategory: Widgets,
\t\t\t\tvariations: [
\t\t\t\t\t{
\t\t\t\t\t\tname: "marked",
\t\t\t\t\t\ttitle: "Marked gauge",
\t\t\t\t\t\tattributes: {marks: [1, cast "x"]}
\t\t\t\t\t}
\t\t\t\t],
\t\t\t\tedit: GaugeViews.edit,
\t\t\t\tsave: GaugeViews.save
\t\t\t})
\t\t]
\t});
}
""",
    ),
    # A value checked against a weak type is no GaugeAccent constructor, though the enum attribute's type check passes.
    "shop.VariationsWeakEnum": (
        18,
        'WPX6036: A block variation sets `accent` to `("x" : Dynamic)`, which comes out as `"x"` in `block.json`, not a '
        "`shop.editor.GaugeAccent`: something in it skipped the type check. Fix: Write one of its constructors, `Plain` "
        "or `Alert`.",
        """package shop;

import shop.editor.Gauge;
import shop.editor.GaugeViews;
import wordpresshx.WordPress;

/** An enum attribute's value checked against a weak type. **/
final class VariationsWeakEnum {
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [
\t\t\tBlocks.staticBlock(Gauge, {
\t\t\t\ttitle: "Gauge",
\t\t\t\tcategory: Widgets,
\t\t\t\tvariations: [
\t\t\t\t\t{
\t\t\t\t\t\tname: "alert",
\t\t\t\t\t\ttitle: "Alert gauge",
\t\t\t\t\t\tattributes: {accent: ("x" : Dynamic)}
\t\t\t\t\t}
\t\t\t\t],
\t\t\t\tedit: GaugeViews.edit,
\t\t\t\tsave: GaugeViews.save
\t\t\t})
\t\t]
\t});
}
""",
    ),
    # An inline constant made with cast types as a String, and its value is the number 5.
    "shop.VariationsInlineConversion": (
        19,
        "WPX6036: A block variation sets `tone` to `BAD`, which comes out as `5` in `block.json`, not a `String`: "
        "something in it skipped the type check. Fix: Write a `String` literal.",
        """package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import wordpresshx.WordPress;

/** A variation that sets an attribute to an inline constant made with cast. **/
final class VariationsInlineConversion {
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [
\t\t\tBlocks.staticBlock(Deck, {
\t\t\t\ttitle: "Deck",
\t\t\t\tcategory: Design,
\t\t\t\tvariations: [
\t\t\t\t\t{
\t\t\t\t\t\tname: "notes",
\t\t\t\t\t\ttitle: "Note deck",
\t\t\t\t\t\tattributes: {
\t\t\t\t\t\t\ttone: BAD
\t\t\t\t\t\t}
\t\t\t\t\t}
\t\t\t\t],
\t\t\t\tedit: DeckViews.edit,
\t\t\t\tsave: DeckViews.save
\t\t\t})
\t\t]
\t});

\tstatic inline final BAD:String = cast 5;
}
""",
    ),
    # untyped in the attributes of a variation's inner block would let a number into the note's String text.
    "shop.VariationsUnchecked": (
        27,
        "WPX6036: `Template.block` sets `text` to `untyped 5`, where `untyped 5` skips the type check, so `block.json` "
        "could hold a value that is not a `String`. Fix: Write a `String` literal.",
        """package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** An inner block of a variation whose attribute is untyped. **/
final class VariationsUnchecked {
\tpublic static final definition = WordPress.plugin({
\t\tblocks: [
\t\t\tBlocks.staticBlock(Note, {
\t\t\t\ttitle: "Note",
\t\t\t\tcategory: Text,
\t\t\t\tedit: NoteViews.edit,
\t\t\t\tsave: NoteViews.save
\t\t\t}),
\t\t\tBlocks.staticBlock(Deck, {
\t\t\t\ttitle: "Deck",
\t\t\t\tcategory: Design,
\t\t\t\tallowedBlocks: [Note, Paragraph, CoreBlock.Heading],
\t\t\t\tvariations: [
\t\t\t\t\t{
\t\t\t\t\t\tname: "notes",
\t\t\t\t\t\ttitle: "Note deck",
\t\t\t\t\t\tinnerBlocks: [Template.block(Note, {text: untyped 5})]
\t\t\t\t\t}
\t\t\t\t],
\t\t\t\tedit: DeckViews.edit,
\t\t\t\tsave: DeckViews.save
\t\t\t})
\t\t]
\t});
}
""",
    ),
}

STATIC_PREVIEW_ERROR = (
    "WPX6147: The edit view of the static block `shop/deck` uses `ServerPreview.of`, but the WordPress preview endpoint "
    "only renders dynamic blocks. Fix: Show the block's attributes in the edit view or register a dynamic block "
    "with a render function."
)


# A provider must supply a saved value of the right type. Gauge.open is local and Note.text comes from HTML.
_key_fix = 'Fix: Give each provided field its own namespaced key, such as `@:key("acme/tone")`.'
for _case, _parent, _field, _error in (
    ("NoKey", "Gauge", "public final offset = 0;", "Context field `Values.offset` has no `@:key` for `providesContext`"),
    ("BadKey", "Gauge", '@:key("offset") public final offset = 0;', "Context field `Values.offset` has the invalid key `offset`"),
    ("SameKey", "Gauge", '@:key("shop/n") public final offset = 0; @:key("shop/n") public final other = 0;',
     "Context field `Values.other` repeats the key `shop/n`"),
    ("CoreKey", "Gauge", '@:key("shop/id") public final postId = 0;', None),
    ("Missing", "Gauge", '@:key("shop/n") public final other = 0;', ("other", "Int")),
    ("WrongType", "Gauge", '@:key("shop/n") public final offset = false;', ("offset", "Bool")),
    ("Local", "Gauge", '@:key("shop/open") public final open = false;', ("open", "Bool")),
    ("FromMarkup", "Note", '@:key("shop/text") public final text = "";', ("text", "String")),
):
    if _error is None:
        _message = ("WPHX7415: Context field `Values.postId` already names a WordPress context value. "
                    "Fix: Remove `@:key` to read the WordPress value or rename the field to read a different value.")
    elif isinstance(_error, tuple):
        _name, _type = _error
        _message = (f"WPHX7416: Context field `Values.{_name}` has no matching stored attribute in `{_parent}`. "
                    f"Fix: Provide `{_name}` from a saved `{_type}` attribute of the same name.")
    else:
        _message = f"WPHX7414: {_error}. {_key_fix}"
    GENERATED_NEGATIVES[f"shop.Context{_case}"] = (
        6,
        _message,
        f"""package shop;
import wordpresshx.WordPress;
import shop.editor.{_parent};
import shop.editor.{_parent}Views;
@:structInit private final class Values {{
    {_field}
}}
final class Context{_case} {{
    public static final definition = WordPress.plugin({{
        blocks: [Blocks.staticBlock({_parent}, {{title: "Parent", category: Widgets, providesContext: Values,
            edit: {_parent}Views.edit, save: {_parent}Views.save}})]
    }});
}}
""",
    )


# Only the exact declared context can follow EditProps. The normal builder must still check the props.
_edit_context_error = (
    "WPHX7417: The edit view of `shop/banner` must take its context `Values` as a required second parameter when it reads context. "
    "Fix: Take `context:Values` after the edit props or remove the second parameter."
)
_context_edit_views = {}
for _name, _props, _context, _message in (
    ("Undeclared", "Banner", "context:Banner",
     "WPX6112: edit must be a one-argument function, found (props : wordpress.hx.gutenberg.block.EditProps<shop.Banner>, "
     "context : shop.Banner) -> wordpress.hx.gutenberg.browser.BrowserNode."),
    ("Wrong", "Banner", "context:Banner", _edit_context_error),
    ("Optional", "Banner", "?context:Values", _edit_context_error),
    ("Nullable", "Banner", "context:Null<Values>", _edit_context_error),
    ("Props", "Note", "context:Values", "WPX6112: edit must accept wordpress.hx.gutenberg.block.EditProps<shop.Banner.Banner>."),
    ("Constructor", "Banner", "context:Values", "WPHX7418: Context class `Values` has a custom constructor. "
     "Fix: Remove the constructor of `Values` so that the editor uses the declared fields directly."),
):
    _case = f"EditContext{_name}"
    _declared = "" if _name == "Undeclared" else "context: Values, "
    _constructor = "public function new() {}" if _name == "Constructor" else ""
    GENERATED_NEGATIVES[f"shop.{_case}"] = (
        5 if _constructor else 11,
        _message,
        f"""package shop;
import shop.editor.{_case}Views;
import shop.markup.BannerView;
import wordpresshx.WordPress;
@:structInit final class Values {{
    public final postId = 0;
    {_constructor}
}}
final class {_case} {{
    public static final definition = WordPress.plugin({{
        blocks: [Blocks.dynamicBlock(Banner, {{title: "Banner", category: Widgets, {_declared}edit: {_case}Views.edit, render: BannerView.render}})]
    }});
}}
""",
    )
    _context_edit_views[f"shop.{_case}"] = f"""package shop.editor;
import shop.Banner;
import shop.{_case}.Values;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
final class {_case}Views {{
    public static function edit(props:EditProps<{_props}>, {_context}):BrowserNode {{
        return <p>Banner</p>;
    }}
}}
"""


# Each case supplies shop.editor.<name>Views for a static deck beside the note (view_entry_point).
# (entry point: (line in the views, message, source of the views))
GENERATED_VIEW_NEGATIVES: dict[str, tuple[int, str, str]] = {
    # The first selection must not hide a subsequent preview reached through the same local alias.
    "shop.StaticPreview": (
        26,
        STATIC_PREVIEW_ERROR,
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.ServerPreview;
import wordpress.hx.gutenberg.browser.BrowserNode;

final class StaticPreviewViews {
\tstatic final views = {group: {label: label, preview: preview}};

\tstatic function group() {
\t\treturn views.group;
\t}

\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\tfinal editors = group();
\t\treturn <div {...BlockProps.edit({})}>{editors.label(props)}{editors.preview(props)}</div>;
\t}

\tstatic function label(props:EditProps<Deck>):BrowserNode {
\t\treturn <span>{props.attributes.tone}</span>;
\t}

\tstatic function preview(props:EditProps<Deck>):BrowserNode {
\t\treturn ServerPreview.of(props);
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.save({})}>{props.attributes.tone}</div>;
\t}
}
""",
    ),
    # A field initialized with a call runs even if the view selects a different field.
    "shop.EagerPreview": (
        12,
        STATIC_PREVIEW_ERROR,
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.ServerPreview;
import wordpress.hx.gutenberg.browser.BrowserNode;

final class EagerPreviewViews {
\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.edit({})}>
\t\t\t{({tone: props.attributes.tone, preview: ServerPreview.of(props)}).tone}
\t\t</div>;
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.save({})}>{props.attributes.tone}</div>;
\t}
}
""",
    ),
    # A type conversion types as any type, so without the check the deck would store the number 5 as its String tone.
    "shop.EditConversion": (
        14,
        "WPX6103: `EditAttributes.set` sets `tone` of `shop.editor.Deck` to `cast 5`, where `cast 5` skips the type "
        "check, so the block could store a value that is not a `String`. Fix: Write a `String` value.",
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** A button that gives the deck's String tone a number through a type conversion. */
final class EditConversionViews {
\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.edit({className: "deck"})}>
\t\t\t<Button onClick={_ -> EditAttributes.set(props, {tone: cast 5})}>Louder</Button>
\t\t</div>;
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.save({className: "deck"})} />;
\t}
}
""",
    ),
    # An untyped block types as any type too; here in the selector form.
    "shop.EditUnchecked": (
        14,
        "WPX6103: `EditAttributes.set` sets `tone` of `shop.editor.Deck` to `untyped 5`, where `untyped 5` skips the "
        "type check, so the block could store a value that is not a `String`. Fix: Write a `String` value.",
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** A button that gives the deck's String tone a number through an untyped block. */
final class EditUncheckedViews {
\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.edit({className: "deck"})}>
\t\t\t<Button onClick={_ -> EditAttributes.set(props, attributes -> attributes.tone, untyped 5)}>Louder</Button>
\t\t</div>;
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.save({className: "deck"})} />;
\t}
}
""",
    ),
    # Inside the value: the conditional takes the type of its other branch, Int, so the deck would store "two" as its
    # Int columns. The error is at the conversion, not at the start of the value.
    "shop.EditNestedConversion": (
        17,
        "WPX6103: `EditAttributes.set` sets `columns` of `shop.editor.Deck` to `props.attributes.framed ? 2 : cast "
        '"two"`, where `cast "two"` skips the type check, so the block could store a value that is not an `Int`. Fix: '
        "Write an `Int` value.",
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

/** A button that gives the deck's Int columns a string through a type conversion in one branch. */
final class EditNestedConversionViews {
\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.edit({className: "deck"})}>
\t\t\t<Button onClick={_ -> EditAttributes.set(props, {
\t\t\t\tcolumns: props.attributes.framed
\t\t\t\t\t? 2
\t\t\t\t\t: cast "two"
\t\t\t})}>Wider</Button>
\t\t</div>;
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...BlockProps.save({className: "deck"})} />;
\t}
}
""",
    ),
    # A template's attributes are checked as EditAttributes.set checks them: without the check a new note would start
    # with the number 5 as its String text.
    "shop.TemplateConversion": (
        14,
        "WPX6103: `Template.block` sets `text` of `shop.editor.Note` to `cast 5`, where `cast 5` skips the type check, "
        "so the block could store a value that is not a `String`. Fix: Write a `String` value.",
        """package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A template that gives a note's String text a number through a type conversion. */
final class TemplateConversionViews {
\tpublic static function edit(props:EditProps<Deck>):BrowserNode {
\t\treturn <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "deck"}), {
\t\t\ttemplate: [Template.block(Note, {text: cast 5})]
\t\t})} />;
\t}

\tpublic static function save(props:SaveProps<Deck>):BrowserNode {
\t\treturn <div {...InnerBlocksProps.save(props, BlockProps.save({className: "deck"}))} />;
\t}
}
""",
    ),
}


def view_entry_point(entry_point: str) -> str:
    """The entry point of a GENERATED_VIEW_NEGATIVES case: the note, and the deck with the case's views."""
    name = entry_point.removeprefix("shop.")
    return f"""package shop;

import shop.editor.Deck;
import shop.editor.{name}Views;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** The note, and the deck with the views of this case. **/
final class {name} {{
\tpublic static final definition = WordPress.plugin({{
\t\tblocks: [
\t\t\tBlocks.staticBlock(Note, {{
\t\t\t\ttitle: "Note",
\t\t\t\tcategory: Text,
\t\t\t\tedit: NoteViews.edit,
\t\t\t\tsave: NoteViews.save
\t\t\t}}),
\t\t\tBlocks.staticBlock(Deck, {{
\t\t\t\ttitle: "Deck",
\t\t\t\tcategory: Design,
\t\t\t\tedit: {name}Views.edit,
\t\t\t\tsave: {name}Views.save
\t\t\t}})
\t\t]
\t}});
}}
"""


def generated_entry(api: Path, entry_point: str) -> Path:
    """The module of a generated entry point."""
    return generated_root(api) / (entry_point.replace(".", "/") + ".hx")


def generated_views(api: Path, entry_point: str) -> Path:
    """The views module of a GENERATED_VIEW_NEGATIVES case."""
    return generated_root(api) / "shop/editor" / (entry_point.removeprefix("shop.") + "Views.hx")


def generated_root(api: Path) -> Path:
    """The scratch source root of GENERATED_NEGATIVES and GENERATED_VIEW_NEGATIVES, beside the compile's copy of the project API."""
    return api.parent / "generated-negatives"


def write_generated(api: Path) -> None:
    sources: dict[Path, str] = {}
    for entry_point, (_, _, source) in GENERATED_NEGATIVES.items():
        sources[generated_entry(api, entry_point)] = source
    for entry_point, views in _context_edit_views.items():
        sources[generated_views(api, entry_point)] = views
    for entry_point, (_, _, views) in GENERATED_VIEW_NEGATIVES.items():
        sources[generated_entry(api, entry_point)] = view_entry_point(entry_point)
        sources[generated_views(api, entry_point)] = views
    for path, source in sources.items():
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(source, encoding="utf-8")


# Entry points that must compile, with the block.json relations, supports and styles they write: a deprecation that reuses the current save
# view, which still saves the current form, and an edit view that passes empty options; and a shelf whose empty
# allowedBlocks stays empty in block.json and admits the books of its template, whose parent names it.
COMPILING_CASES: dict[str, dict[str, dict[str, object]]] = {
    "shop.NestedReusedSave": {},
    "shop.NestedEmptyAllowed": {"book": {"parent": ["shop/shelf"]}, "shelf": {"allowedBlocks": []}},
    # A dynamic crate that shows inner blocks and whose render function takes them: a book's parent, a bookmark's
    # ancestor, and given a book in a rack's template; the banner's render function takes no BlockContent, and its edit
    # view shows no inner blocks.
    "shop.NestedDynamicContent": {"book": {"parent": ["shop/crate"]}, "bookmark": {"ancestor": ["shop/crate"]}},
    # Block styles as block.json writes them (schemas/json/block.json: name, label, isDefault), in the order written and
    # with isDefault only on the default style, for a static rack and a dynamic banner with single-quoted strings.
    "shop.StylesSite": {
        "rack": {"styles": [{"name": "plain", "label": "Plain", "isDefault": True}, {"name": "framed_box-2", "label": "Framed box"}]},
        "banner": {"styles": [{"name": "wide", "label": "Wide"}, {"name": "default", "label": "Default", "isDefault": True}]},
    },
    # Block variations as block.json writes them (schemas/json/block.json): attributes as JSON values of the blocks'
    # attribute types (an enum as its @:wpValue string), inner blocks as [name], [name, attributes] or [name, attributes,
    # inner blocks], scope as strings; for static blocks and a dynamic banner.
    "shop.VariationsSite": {
        "deck": {
            "allowedBlocks": ["shop/note", "core/paragraph", "core/heading"],
            "variations": [
                {
                    "name": "notes",
                    "title": "Note deck",
                    "description": "A deck of two notes.",
                    "icon": "index-card",
                    "attributes": {"tone": "note", "columns": 2, "framed": True},
                    "innerBlocks": [["shop/note", {"text": "First"}], ["shop/note"]],
                    "isActive": ["tone"],
                    "isDefault": True,
                },
                {"name": "quiet", "title": "Quiet deck", "attributes": {"tone": "quiet"}, "scope": ["transform"], "isActive": ["tone"]},
                {
                    "name": "headed",
                    "title": "Headed deck",
                    "attributes": {"tone": "headed", "columns": 1},
                    "innerBlocks": [["core/heading"], ["core/paragraph", {}, []]],
                    "scope": ["inserter", "block"],
                    "isActive": ["tone", "columns"],
                },
            ],
        },
        "gauge": {
            "variations": [
                {
                    "name": "alert",
                    "title": "Alert gauge",
                    "attributes": {"accent": "alert", "ratio": -0.25, "offset": -3, "marks": [1, -2, 3], "accents": ["alert", "plain"]},
                    "isActive": ["accent"],
                    "isDefault": True,
                },
                {
                    "name": "tilted",
                    "title": "Tilted alert gauge",
                    "attributes": {"accent": "alert", "ratio": 1.5, "marks": []},
                    "scope": ["inserter"],
                    "isActive": ["accent", "ratio"],
                    "isDefault": True,
                },
            ]
        },
        "banner": {"variations": [{"name": "sale", "title": "Sale banner", "attributes": {"headline": "Half price"}, "scope": ["inserter"]}]},
    },
    # Attribute values that EditAttributes.set and a view template take: literals, a typed local, a local function's
    # parameter that the call types, a function's result, a nested record's field, a conditional, arithmetic, a type
    # check and arrays. None of them holds a conversion or an untyped block (GENERATED_VIEW_NEGATIVES).
    "shop.EditValuesSite": {},
    # Block transforms live in the editor script's registerBlockType settings, not in block.json (the pinned block.json
    # schema has no transforms): each block.json of the site holds none of these keys.
    "shop.TransformsSite": {"tag": {}, "tag-list": {}, "deck": {}, "tray": {}, "banner": {}},
    # Transforms from and to a block with enum attributes: verify-static-block-runtime.mjs runs such transforms.
    "shop.TransformsEnum": {},
    # A deck and a tray that lock the same template: the tray's template keeps the deck's blocks, so the transform compiles.
    "shop.TransformsLockedSame": {"deck": {}, "tray": {}},
    # Typed supports as block.json writes them, hand-written from the pinned schema (schemas/json/block.json): the layout's
    # type and its properties under "default", its allow settings beside it, and spacing sides or axes as arrays.
    "shop.SupportsSite": {
        # A flow layout's content width toggle turns it into the constrained layout, so a constrained setting is valid.
        "shelf": {
            "supports": {
                "layout": {"allowCustomContentAndWideSize": False},
                "spacing": {"padding": ["top", "bottom"], "margin": ["vertical"], "blockGap": True},
            }
        },
        "rack": {
            "supports": {
                "layout": {
                    "default": {
                        "type": "flex",
                        "orientation": "vertical",
                        "flexWrap": "nowrap",
                        "justifyContent": "stretch",
                        "verticalAlignment": "space-between",
                    },
                    "allowOrientation": False,
                },
                "spacing": {"padding": True, "margin": ["top", "right", "bottom", "left"]},
            }
        },
        "book": {
            "supports": {
                "layout": {
                    "default": {
                        "type": "constrained",
                        "contentSize": "min(640px, 90vw)",
                        "wideSize": "var(--wp--style--global--wide-size)",
                        "justifyContent": "left",
                    },
                    "allowSwitching": True,
                    "allowWrap": False,
                }
            }
        },
        "tray": {
            "supports": {
                "layout": {"default": {"type": "grid", "minimumColumnWidth": "12rem", "columnCount": 3}, "allowSizingOnChildren": True}
            }
        },
        "bookmark": {"supports": {"spacing": {"padding": ["vertical", "horizontal"]}}},
    },
}

# What wphx build tells the block script's compile from the plugin plan: the dynamic blocks whose render function takes
# no BlockContent, each with that function (PluginEditorBuild.renderWithoutContent).
RENDER_WITHOUT_CONTENT = {
    "shop.NestedDynamic": "shop/crate:shop.markup.CrateView.plain,shop/banner:shop.markup.BannerView.render",
    "shop.NestedDynamicParent": "shop/crate:shop.markup.CrateView.plain",
    "shop.NestedDynamicContent": "shop/banner:shop.markup.BannerView.render",
}


def case_defines(entry_point: str) -> list[str]:
    value = RENDER_WITHOUT_CONTENT.get(entry_point)
    project = PROJECT_IDS.get(entry_point)
    return ([] if value is None else ["-D", f"wordpress_hx_render_without_block_content={value}"]) + (
        [] if project is None else ["-D", f"wordpress-hx-project-id={project}"]
    )


# Entry points compiled as another project than `shop`; a later -D replaces the earlier value.
PROJECT_IDS = {"shop.PanelSite": "2fa-shop"}

EXTENSIONS_CASES = {
    "shop.SiteSidebarViewType",
    "shop.SiteSidebarMarkup",
    "shop.SiteSidebarOutside",
    "shop.SiteOnLoadArgument",
    "shop.SiteOnLoadPrivate",
    "shop.SiteStoreType",
    "shop.ControlsTypeSite",
    "shop.ControlsSetSite",
    "shop.ControlsShapeSite",
    "shop.ControlsUnadmittedSite",
}


def lix_haxe() -> str:
    """The Haxe shim next to `lix`, which resolves packages/gutenberg's scoped libraries."""
    lix = subprocess.run(["bash", "-c", "command -v lix"], text=True, capture_output=True, check=True).stdout.strip()
    shim = Path(lix).parent / "haxe"
    if not shim.exists():
        raise SystemExit("the editor entry test needs the Lix Haxe shim next to lix")
    return str(shim)


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def catalogs() -> str:
    """Every wp70-release browser HXX catalog of the SDK, in name order, as wphx selects them."""
    names = sorted(path.name for path in (GUTENBERG / "src/wordpress/hx/gutenberg/profile").glob("wp70-release.*.browser-hxx.json"))
    return ",".join(name.removeprefix("wp70-release.").removesuffix(".browser-hxx.json") for name in names)


def arguments(entry_point: str, api: Path, output: Path, extensions: bool) -> list[str]:
    """PluginEditorBuild.compile's arguments for one of the fixture's scripts, with this compile's private output directory."""
    part = (
        ["-D", "wordpress-hx-editor-extensions", "-D", f"wordpress-hx-editor-plan={output / 'editor-plan.txt'}"]
        if extensions
        else [
            "-D",
            "wordpress_hx_block_editor_script=editor/editor.js",
            "-D",
            f"wordpress_hx_static_block_plan={output / 'static-block-plan.json'}",
            "-D",
            f"wordpress_hx_static_block_output={output / 'metadata'}",
        ]
    )
    return [
        "profiles/hxx-common.hxml",
        "-D",
        f"wordpress_hx_browser_hxx_catalog={catalogs()}",
        "-cp",
        str(api),
        "-cp",
        str(SOURCE),
        # Only a run that writes GENERATED_NEGATIVES has their root; other scripts that compile the fixture, such as
        # test-display-requests.py, do not.
        *(["-cp", str(generated_root(api))] if generated_root(api).is_dir() else []),
        "-main",
        "wordpresshx.EditorEntry",
        "-D",
        "wordpress-hx-editor",
        "-D",
        "wordpress-hx-project-id=shop",
        "-D",
        f"wordpress-hx-entry-point={entry_point}",
        "-D",
        f"wordpress-hx-source-roots={SOURCE}",
        "-D",
        f"wordpress-hx-project-root={SOURCE.parent}",
        "--macro",
        "wordpresshx.WordPress.stubPackage('shop.markup')",
        "--macro",
        "wordpresshx.WordPress.retypeProjectSources()",
        "--macro",
        "wordpresshx.WordPress.requireNullSafety()",
        "--macro",
        "wordpresshx._internal.TypeScriptFiles.check()",
        *part,
        "-js",
        str(output / ("tsx/extensions.tsx" if extensions else "tsx/editor.tsx")),
    ]


def compile_entry(
    haxe: str, port: int, entry_point: str, api: Path, output: Path, extensions: bool = False
) -> subprocess.CompletedProcess[str]:
    (output / "tsx").mkdir(parents=True)
    (output / "metadata").mkdir()
    return subprocess.run(
        [haxe, "--connect", str(port), *arguments(entry_point, api, output, extensions), *case_defines(entry_point)],
        cwd=GUTENBERG,
        text=True,
        capture_output=True,
        check=False,
    )


def check_positive(haxe: str, port: int, api: Path, scratch: Path) -> dict[str, object]:
    output = scratch / "positive"
    result = compile_entry(haxe, port, "shop.Site", api, output)
    if result.returncode != 0:
        raise SystemExit(f"the fixture's editor compile failed:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    registrations = re.findall(r'registerBlockType\("([a-z0-9/-]+)"', main)
    if registrations != ["shop/banner", "shop/note"]:
        raise SystemExit(f"the editor script registers {registrations}, expected shop/banner then shop/note:\n{main}")
    # Hand-written from Site.hx: the block script registers only the blocks, in declaration order.
    statements = [line.strip() for line in main.splitlines()[1:] if line.strip() not in ("", "}")]
    # A dynamic block saves InnerBlocks.Content, as core/post-template does: its inner blocks, and nothing when it has
    # none, so that a block without inner blocks stays a self-closing comment.
    expected_statements = [
        'registerBlockType("shop/banner", {"edit": BannerEditor.edit, "save": DynamicBlockRuntime.save});',
        'registerBlockType("shop/note", {"edit": BannerEditor.editNote, "save": NoteViews.save, "deprecated": []});',
    ]
    if statements != expected_statements:
        raise SystemExit(f"the block script's main differs:\n" + "\n".join(statements))
    runtime = (output / "tsx/wordpress/hx/gutenberg/block/_internal/DynamicBlockRuntime.tsx").read_text(encoding="utf-8")
    imports = [line for line in runtime.splitlines() if line.startswith("import ")]
    for wanted in ('import {jsx} from "react/jsx-runtime"', 'import {InnerBlocks} from "@wordpress/block-editor"'):
        if wanted not in imports:
            raise SystemExit(f"DynamicBlockRuntime lacks the import {wanted}:\n{runtime}")
    if method_body(runtime, "save") != ["return jsx(InnerBlocks.Content, {});"]:
        raise SystemExit("DynamicBlockRuntime.save differs:\n" + "\n".join(method_body(runtime, "save")))
    if (output / "editor-plan.txt").exists():
        raise SystemExit("the block script's compile wrote an editor plan")
    emitted = sorted(path.relative_to(output / "tsx").as_posix() for path in (output / "tsx").rglob("*.tsx"))
    for absent in ("shop/Site.tsx", "shop/server/Orders.tsx", "shop/markup/BannerView.tsx", "wordpresshx/WordPress.tsx"):
        if absent in emitted:
            raise SystemExit(f"the editor compile emitted {absent}: {emitted}")
    for absent in ("shop/editor/Counter.tsx", "shop/editor/Panel.tsx"):
        if absent in emitted:
            raise SystemExit(f"the block script's compile emitted the editor entry module {absent}: {emitted}")
    for present in ("shop/editor/BannerEditor.tsx", "shop/editor/NoteViews.tsx", "wordpress/hx/gutenberg/block/ServerPreview.tsx"):
        if present not in emitted:
            raise SystemExit(f"the editor compile did not emit {present}: {emitted}")
    for directory in ("banner", "note"):
        metadata = json.loads((output / "metadata/blocks" / directory / "block.json").read_text(encoding="utf-8"))
        if metadata["name"] != f"shop/{directory}" or metadata["editorScript"] != "file:../../editor/editor.js":
            raise SystemExit(f"block.json of shop/{directory} is not the expected one: {metadata}")
    plan = json.loads((output / "static-block-plan.json").read_text(encoding="utf-8"))
    kinds = [(block["name"], block["kind"], block["attributesClass"]) for block in plan["blocks"]]
    if kinds != [("shop/banner", "dynamic", "shop.Banner"), ("shop/note", "static", "shop.editor.Note")]:
        raise SystemExit(f"the editor compile's block plan differs: {kinds}")
    return {
        "registrations": registrations,
        "emittedModules": len(emitted),
        "extensions": check_extensions(haxe, port, api, scratch),
        "metaPanels": check_meta_panel(haxe, port, api, scratch),
    }


def method_body(module: str, method: str) -> list[str]:
    """The statements of one static method of an emitted TSX module, without indentation."""
    start = module.index(f"\tstatic {method}(")
    body = module[module.index("{\n", start) + 2 : module.index("\n\t}\n", start)]
    return [line.strip() for line in body.splitlines()]


def check_nested(haxe: str, port: int, api: Path, scratch: Path) -> dict[str, object]:
    """shop.NestedSite: block.json relations, and the views' useInnerBlocksProps calls, against hand-written expectations."""
    output = scratch / "nested"
    result = compile_entry(haxe, port, "shop.NestedSite", api, output)
    if result.returncode != 0:
        raise SystemExit(f"the nested fixture's editor compile failed:\n{result.stderr}")
    tsx = output / "tsx"
    entry = (tsx / "wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    statements = [line.strip() for line in main.splitlines()[1:] if line.strip() not in ("", "}")]
    expected_statements = [
        f'registerBlockType("shop/{name}", {{"edit": {views}.edit, "save": {views}.save, "deprecated": []}});'
        for name, views in (("book", "BookViews"), ("bookmark", "BookmarkViews"), ("shelf", "ShelfViews"), ("rack", "RackViews"))
    ]
    if statements != expected_statements:
        raise SystemExit("the nested block script's main differs:\n" + "\n".join(statements))
    # block.json's relations: the attributes classes as block names, the declared shelf before its declaration,
    # WordPress's blocks by their core names, and other plugins' blocks as written, in the order written.
    expected_relations = {
        "book": {"parent": ["shop/shelf", "shop/legacy-shelf"]},
        "bookmark": {"ancestor": ["shop/shelf", "woocommerce/product-collection"]},
        "shelf": {"allowedBlocks": ["shop/book"]},
        "rack": {"allowedBlocks": ["core/paragraph", "core/heading", "core/image", "core/list", "woocommerce/product-image"]},
    }
    for directory, relations in expected_relations.items():
        metadata = json.loads((output / "metadata/blocks" / directory / "block.json").read_text(encoding="utf-8"))
        found = {key: metadata[key] for key in ("parent", "ancestor", "allowedBlocks") if key in metadata}
        if found != relations:
            raise SystemExit(f"block.json of shop/{directory} has the relations {found}, expected {relations}")
    # The views call WordPress's hook with the props they spread, and the options as WordPress reads them: each
    # template entry is [name, attributes], with its inner blocks third only when it gives some (an empty list
    # would remove a block's own blocks where WordPress applies the template again), Insert is "insert" and
    # Unlocked is false. The names `tmp`
    # and `thisN` are Genes's locals, which hold the useBlockProps result and each entry in order.
    shelf = (tsx / "shop/editor/ShelfViews.tsx").read_text(encoding="utf-8")
    if not shelf.startswith('import {useBlockProps, useInnerBlocksProps} from "@wordpress/block-editor"\n'):
        raise SystemExit(f"ShelfViews does not import useInnerBlocksProps from @wordpress/block-editor:\n{shelf}")
    expected_bodies = {
        ("ShelfViews", "edit"): [
            'const tmp: BlockElementProps = useBlockProps({"className": "shelf"});',
            'const this1: unknown[] = ["shop/book", {"title": "First"}];',
            'const this2: unknown[] = ["shop/bookmark", {"page": 12}];',
            'const this3: unknown[] = ["core/paragraph", {}];',
            'const this4: unknown[] = ["shop/book", {"title": "Second", "pages": 250}, [this2, this3]];',
            'return <ul {...useInnerBlocksProps(tmp, {"template": [this1, this4], "templateLock": "insert", "orientation": "horizontal"})} />;',
        ],
        ("ShelfViews", "save"): ['return <ul {...useInnerBlocksProps.save(useBlockProps.save({"className": "shelf"}))} />;'],
        ("BookParts", "body"): ['return <div {...useInnerBlocksProps({"className": "book__body"}, {"templateLock": "contentOnly"})} />;'],
        ("BookViews", "save"): [
            'return <li {...useBlockProps.save({"className": "book"})}><h3>{props.attributes.title}</h3>'
            '<div {...useInnerBlocksProps.save({"className": "book__body"})} /></li>;'
        ],
        ("RackViews", "edit"): [
            'const tmp: BlockElementProps = useBlockProps({"className": "rack"});',
            'const this1: unknown[] = ["core/heading", {}];',
            'const this2: unknown[] = ["core/paragraph", {}];',
            'return <div {...useInnerBlocksProps(tmp, {"template": [this1, this2], "templateLock": false})} />;',
        ],
    }
    for (module, method), expected in expected_bodies.items():
        body = method_body((tsx / f"shop/editor/{module}.tsx").read_text(encoding="utf-8"), method)
        if body != expected:
            raise SystemExit(f"{module}.{method} differs:\n" + "\n".join(body))
    return {"blocks": len(expected_relations), "views": len(expected_bodies)}


def check_extensions(haxe: str, port: int, api: Path, scratch: Path) -> int:
    """The editor extensions script's compile of the same Site.hx runs only the editor entries."""
    output = scratch / "positive-extensions"
    result = compile_entry(haxe, port, "shop.Site", api, output, extensions=True)
    if result.returncode != 0:
        raise SystemExit(f"the fixture's editor extensions compile failed:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    # Hand-written from Site.hx: the editor entries in declaration order. The sidebar is named after the
    # slug and its view's class, and its title is translated with the slug as the text domain.
    statements = [line.strip() for line in main.splitlines()[1:] if line.strip() not in ("", "}")]
    expected_statements = [
        "register(Counter.store);",
        "Counter.watch();",
        'EditorSidebar.register(PluginName.parse("shop-panel"), __("Shop panel", "shop"), '
        # `Post` is core's post type; `Product` is the plugin's, named from the slug and the class, and
        # `Coupon` the plugin's with the name that its `PostTypes.of` sets.
        '[PostTypeName.parse("post"), PostTypeName.parse("shop_product"), PostTypeName.parse("shop_coupon_code")], Panel.render);',
    ]
    if statements != expected_statements:
        raise SystemExit(f"the editor extensions script's main differs:\n" + "\n".join(statements))
    editor_plan = (output / "editor-plan.txt").read_text(encoding="utf-8")
    if editor_plan != "store shop.editor.Counter.store\nonLoad shop.editor.Counter.watch\nsidebar shop-panel\n":
        raise SystemExit(f"the editor extensions compile's editor plan differs: {editor_plan!r}")
    emitted = sorted(path.relative_to(output / "tsx").as_posix() for path in (output / "tsx").rglob("*.tsx"))
    # Neither the block views nor the block builder reach the extensions script.
    for absent in ("shop/editor/BannerEditor.tsx", "shop/editor/NoteViews.tsx", "shop/Site.tsx"):
        if absent in emitted:
            raise SystemExit(f"the editor extensions compile emitted {absent}: {emitted}")
    if (output / "static-block-plan.json").exists():
        raise SystemExit("the editor extensions compile wrote a block plan")
    return len(expected_statements)


def check_meta_panel(haxe: str, port: int, api: Path, scratch: Path) -> int:
    """The editor extensions compile of shop.PanelSite registers its meta panel, as written by hand below."""
    output = scratch / "meta-panel"
    result = compile_entry(haxe, port, "shop.PanelSite", api, output, extensions=True)
    if result.returncode != 0:
        raise SystemExit(f"the meta panel's editor extensions compile failed:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    # The editor plugin name of the panel: the slug `2fa-shop` gives no valid one, so the `my-` rule of a sidebar's
    # suggested name applies, then the class and `-meta`. The post type is the one that `name` sets, and the title is
    # taken from the explicit singular label and translated with the slug as the text domain.
    registration = 'PostMetaPanel.register(PluginName.parse("my-2fa-shop-ticket-meta"), PostTypeName.parse("fa_ticket"), __("Support ticket", "2fa-shop")'
    if registration not in main:
        raise SystemExit(f"the meta panel's registration differs:\n{main}")
    # The panel reads the plugin's own key of the editor settings, and each meta value by its key, also `new`.
    for text in ("wphx_2fa_shop_post_meta", '"fa_due"', '"new"', '"fa_count"'):
        if text not in main:
            raise SystemExit(f"the meta panel's registration does not name {text}:\n{main}")
    editor_plan = (output / "editor-plan.txt").read_text(encoding="utf-8")
    if editor_plan != "metaPanel fa_ticket\n":
        raise SystemExit(f"the meta panel's editor plan differs: {editor_plan!r}")
    # A panel without `controls` keeps its one call, with no field of another kind.
    if "registerWithControls" in main or "PostMetaControl" in main:
        raise SystemExit(f"the meta panel without controls registers controls:\n{main}")
    return 1 + check_meta_panel_controls(haxe, port, api, scratch)


def check_meta_panel_controls(haxe: str, port: int, api: Path, scratch: Path) -> int:
    """The editor extensions compile of shop.ControlsSite registers its panel with the controls written by hand below."""
    output = scratch / "meta-panel-controls"
    result = compile_entry(haxe, port, "shop.ControlsSite", api, output, extensions=True)
    if result.returncode != 0:
        raise SystemExit(f"the meta panel with controls failed to compile:\n{result.stderr}")
    entry = (output / "tsx/wordpresshx/EditorEntry.tsx").read_text(encoding="utf-8")
    main = entry[entry.index("static main(): void {") : entry.index("static get __name__()")]
    # With only controls supplied, the label belongs to shop.Errand, declared as Chore.
    # One field per field of `Errand`: the place and the minutes with the author's components, the urgent flag with
    # the panel's own toggle (no entry in `controls`), the size, a closed set, with the panel's own list of the constants
    # in the type's order, labelled with their names in words or their `@:label`, and `archived` hidden, still read so that a save leaves out a
    # stored value that the REST API reads as null. Each constructor call has the meta record as its TypeScript type
    # argument, `<{...}>`. The hidden field's label shows nowhere, so it is not translated; Haxe computes that entry
    # before the call, so only the others are checked in the call's order.
    record = r"<\{[^<>]*\}>"
    expected = [
        r'PostMetaPanel\.registerWithControls\(PluginName\.parse\("shop-errand-meta"\), PostTypeName\.parse\("shop_errand"\), '
        r'__\("Local errand", "shop"\)',
        r"settings\.wphx_shop_post_meta",
        r"PostMetaControl\.OwnText" + record + r'\("_shop_place", __\("Place", "shop"\), ""',
        r"ErrandControls\.place\)",
        r"PostMetaControl\.OwnInt" + record + r'\("_shop_minutes", __\("Minutes", "shop"\), 0',
        r"ErrandControls\.minutes\)",
        r"PostMetaControl\.Generated" + record + r"\(PostMetaField\.BoolMeta" + record + r'\("_shop_urgent", __\("Urgent", "shop"\), false',
        r"PostMetaControl\.Generated" + record + r"\(PostMetaField\.ChoiceMeta" + record + r'\("_shop_size", __\("Size", "shop"\), "small", '
        r'\[\{"label": __\("Small bag", "shop"\), "value": "small"\}, \{"label": __\("By car", "shop"\), "value": "car"\}\]',
    ]
    call = main[main.index("PostMetaPanel.registerWithControls(") :]
    matches = [re.search(pattern, main if index == 0 else call) for index, pattern in enumerate(expected)]
    positions = [match.start() for match in matches[1:] if match is not None]
    if None in matches or positions != sorted(positions):
        missing = [pattern for pattern, match in zip(expected, matches) if match is None]
        raise SystemExit(f"the meta panel's controls differ (missing {missing}, or out of order):\n{main}")
    hidden = r"PostMetaControl\.Omitted" + record + r"\(PostMetaField\.BoolMeta" + record + r'\("_shop_archived", "Archived", false'
    if re.search(hidden, main) is None:
        raise SystemExit(f"the meta panel's hidden field differs:\n{main}")
    # No field has the panel's number field, whose help text is the only other translated text of a panel.
    if "Enter a whole number" in main:
        raise SystemExit(f"the meta panel with controls has the number field's help text:\n{main}")
    editor_plan = (output / "editor-plan.txt").read_text(encoding="utf-8")
    if editor_plan != "metaPanel shop_errand\n":
        raise SystemExit(f"the controlled meta panel's editor plan differs: {editor_plan!r}")
    return 1


def check_negative(haxe: str, port: int, api: Path, scratch: Path, entry_point: str) -> None:
    if entry_point in GENERATED_NEGATIVES:
        line, message, _ = GENERATED_NEGATIVES[entry_point]
        source = generated_entry(api, entry_point)
    elif entry_point in GENERATED_VIEW_NEGATIVES:
        line, message, _ = GENERATED_VIEW_NEGATIVES[entry_point]
        source = generated_views(api, entry_point)
    else:
        path, line, message = NEGATIVE_CASES[entry_point]
        source = SOURCE / path
    # Editor entries are typed by the editor extensions script's compile.
    extensions = entry_point in EXTENSIONS_CASES
    result = compile_entry(haxe, port, entry_point, api, scratch / entry_point, extensions)
    lines = [line for line in result.stderr.splitlines() if " : Warning : " not in line]
    errors = [match for match in map(ERROR.match, lines) if match is not None]
    if result.returncode == 0 or not errors:
        raise SystemExit(f"{entry_point}: a positioned error was expected:\n{result.stderr}")
    first = errors[0]
    if (first["path"], int(first["line"]), first["message"]) != (str(source), line, message):
        raise SystemExit(f"{entry_point}: unexpected error:\n  actual:   {first.group(0)}\n  expected: {source}:{line}: {message}")


# Compiles per compile server. One server grew past a gigabyte and stalled for minutes after about 45 of these compiles on
# a loaded machine; each compile has its own output defines, so each is a new cache context (wordpresshx-2gc). Each batch
# gets its own server.
COMPILES_PER_SERVER = 15
# One server starts at a time: the next one looks for a free port only when this one has its own.
SERVER_START = threading.Lock()


@contextlib.contextmanager
def compile_server(haxe: str) -> Iterator[int]:
    """A Haxe compile server in packages/gutenberg, ready for --connect, and stopped afterwards."""
    server: subprocess.Popen[bytes] | None = None
    try:
        with SERVER_START:
            port = free_port()
            server = subprocess.Popen([haxe, "--wait", str(port)], cwd=GUTENBERG, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            for _ in range(100):
                if subprocess.run([haxe, "--connect", str(port), "-version"], cwd=GUTENBERG, capture_output=True).returncode == 0:
                    break
                time.sleep(0.1)
        yield port
    finally:
        if server is not None:
            server.terminate()
            server.wait(timeout=30)


def check_compiling(haxe: str, api: Path, scratch: Path) -> dict[str, object]:
    """The entry points that must compile, with what each compile writes."""
    with compile_server(haxe) as port:
        positive = check_positive(haxe, port, api, scratch)
        positive["nested"] = check_nested(haxe, port, api, scratch)
        for entry_point, expected_relations in COMPILING_CASES.items():
            result = compile_entry(haxe, port, entry_point, api, scratch / entry_point)
            if result.returncode != 0:
                raise SystemExit(f"{entry_point} must compile:\n{result.stderr}")
            for directory, relations in expected_relations.items():
                path = scratch / entry_point / "metadata/blocks" / directory / "block.json"
                metadata = json.loads(path.read_text(encoding="utf-8"))
                found = {
                    key: metadata[key]
                    for key in ("parent", "ancestor", "allowedBlocks", "supports", "styles", "variations", "transforms")
                    if key in metadata
                }
                if found != relations:
                    raise SystemExit(f"{entry_point}: block.json of shop/{directory} has {found}, expected {relations}")
            check_registrations(entry_point, scratch / entry_point)
    return positive


def check_negatives(haxe: str, api: Path, scratch: Path, entry_points: list[str]) -> dict[str, object]:
    """Entry points that must each fail with their one error."""
    with compile_server(haxe) as port:
        for entry_point in entry_points:
            check_negative(haxe, port, api, scratch, entry_point)
    return {}


def main() -> None:
    haxe = lix_haxe()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-editor-entry-") as raw:
        # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
        scratch = Path(raw).resolve()
        api = scratch / "api"
        # The project API and the editor entry, where wphx materializes them for the editor compile.
        subprocess.run(["cp", "-R", str(PACKAGE / "project-api"), str(api)], check=True)
        write_generated(api)
        started = time.monotonic()
        cases = [*NEGATIVE_CASES, *GENERATED_NEGATIVES, *GENERATED_VIEW_NEGATIVES]
        batches = [cases[first : first + COMPILES_PER_SERVER] for first in range(0, len(cases), COMPILES_PER_SERVER)]
        positive, *_ = run_checks(
            [lambda: check_compiling(haxe, api, scratch)]
            + [lambda batch=batch: check_negatives(haxe, api, scratch, batch) for batch in batches]
        )
        seconds = round(time.monotonic() - started, 1)
    print(
        json.dumps(
            {
                "check": "wordpresshx-editor-entry-v1",
                "positive": positive,
                "negativeCases": len(cases),
                "seconds": seconds,
                "outcome": "passed",
            },
            sort_keys=True,
        )
    )


if __name__ == "__main__":
    main()
    sys.exit(0)
