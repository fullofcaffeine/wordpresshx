package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockDraft;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockReference;
import wordpress.hx.gutenberg.block._internal.BlockModel.TemplateEntry;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;

/**
	One `InnerBlocksProps.edit` or `InnerBlocksProps.save` call, by the
	attributes class of the props it takes, and the function that makes it,
	as `pack.Class.method`.
**/
private typedef InnerBlocksUse = {
	final attributesClass:String;
	final view:String;
	final position:Position;

	/** The class of the element that holds the inner blocks, by which WordPress finds it to give it a layout's classes. */
	final wrapper:WrapperClass;
}

/**
	The class of the element that a save view writes the inner blocks in, as
	the `InnerBlocksProps` call's props give it. WordPress gives a layout's
	classes to the first element of the block whose class attribute contains
	that of the last element with a class before the inner blocks
	(`wp_render_layout_support_flag`), and to the block's own element when
	there is none.
**/
private enum WrapperClass {
	/** The block's own element (`BlockProps`), which gets the classes whether or not it has a class. */
	OwnElement;

	/** An element inside the block with this class, written in the call. */
	Named(className:String);

	/** An element inside the block without a class: `{}`, or a `className` that is empty or null. */
	Unnamed;

	/** Props whose class the compiler cannot read: an expression other than `BlockProps` or an object literal. */
	Unread;
}

/**
	The template of one `InnerBlocksProps.edit` call, in the edit view `view`
	(as `CardViews.edit`), and its `templateLock` when it is `All` or
	`ContentOnly`, as written.
**/
private typedef ContainerTemplate = {
	final attributesClass:String;
	final entries:Array<TemplateEntry>;
	final locked:Null<String>;
	final view:String;
}

/** A block that the editor compile registers, as the checks after typing read it. */
typedef RegisteredBlock = {
	final name:String;
	final attributesClass:String;
	final isDynamic:Bool;
	final metadata:BlockDraft;

	/**
		The save views of its deprecations that are not its current save view,
		as `pack.Class.method`: they write the block's earlier forms, not the
		current one.
	**/
	final deprecatedSaves:Array<String>;

	/** The block's transforms, from other blocks and to them. */
	final transforms:Array<wordpress.hx.gutenberg.block._internal.BlockTransforms.BlockTransform>;
}

/** The container a template entry is placed in: a block of the plugin, or a WordPress block, whose rules are not known here. */
private typedef Container = {
	final name:String;
	final block:Null<RegisteredBlock>;
}

/**
	`InnerBlocksProps.edit`, `InnerBlocksProps.save` and their templates.
	Each call checks what it can see itself, emits WordPress's
	`useInnerBlocksProps` call, and records which block it serves; after
	typing, `check` compares the records with the blocks the compile
	registers: a block that holds others must show them in its edit view
	and save them, and a template may only hold blocks that the editor lets
	an author insert there.
**/
class InnerBlocksBuilder {
	static final OPTIONS = ["template", "templateLock", "orientation"];

	/*
		One compile's records. A compile server resets only statics that have
		an initializer, so each has one. HXX types a spread twice, so a call
		is recorded once by its position.
	 */
	static var edits:Array<InnerBlocksUse> = [];
	static var saves:Array<InnerBlocksUse> = [];
	static var templates:Array<ContainerTemplate> = [];
	static var recorded:Map<String, Bool> = [];
	static var pendingCheckInstalled = false;

	public static function edit(props:Expr, blockProps:Expr, options:Null<Expr>):Expr {
		final position = Context.currentPos();
		final owner = propsOwner(props, "EditProps", "InnerBlocksProps.edit", "edit");
		final attributesClass = classPath(owner);
		final fields:Array<ObjectField> = [];
		final entries:Array<TemplateEntry> = [];
		var hasTemplate = false;
		var locked:Null<String> = null;
		if (options != null && !isNullLiteral(options)) {
			final written = switch options.expr {
				case EObjectDecl(written): written;
				// `{}` parses as an empty block.
				case EBlock([]): [];
				case _: fail("WPX6135", "The options of `InnerBlocksProps.edit` are `" + ExprTools.toString(options) + "`, not an object literal",
						"Write them in the call, as `{template: [...], templateLock: All, orientation: Horizontal}`", options.pos);
			};
			final seen:Map<String, Bool> = [];
			for (field in written) {
				if (field.field == "allowedBlocks") {
					fail("WPX6135", "`InnerBlocksProps.edit` has no option `allowedBlocks`: the blocks that a block admits are part of its declaration",
						"Set `allowedBlocks` in the block's declaration in `WordPress.plugin`, which writes it to `block.json` for the inserter",
						field.expr.pos);
				}
				if (!OPTIONS.contains(field.field)) {
					fail("WPX6135", "`InnerBlocksProps.edit` has no option `" + field.field + "`", "Use `template`, `templateLock` or `orientation`",
						field.expr.pos);
				}
				if (seen.exists(field.field)) {
					fail("WPX6135", "`InnerBlocksProps.edit` sets `" + field.field + "` twice", "Remove one of them", field.expr.pos);
				}
				seen.set(field.field, true);
				final value = field.expr;
				switch field.field {
					case "template":
						hasTemplate = true;
						final natives:Array<Expr> = [];
						for (item in templateItems(value, "`template`")) {
							final built = templateEntry(item);
							natives.push(built.native);
							entries.push(built.entry);
						}
						fields.push({field: "template", expr: {expr: EArrayDecl(natives), pos: value.pos}});
					case "templateLock":
						// With these locks the editor makes the inner blocks follow the template, even when the block holds
						// some (useInnerBlockTemplateSync); a lock that is not written as a name is not known here.
						locked = switch value.expr {
							case EConst(CIdent(name)) | EField(_, name) if (name == "All" || name == "ContentOnly"): name;
							case _: null;
						};
						fields.push({field: "templateLock", expr: macro @:pos(value.pos) ($value : wordpress.hx.gutenberg.block.TemplateLock)});
					case _:
						fields.push({field: "orientation", expr: macro @:pos(value.pos) ($value : wordpress.hx.gutenberg.block.Orientation)});
				}
			}
		}
		final key = positionKey(position);
		if (!recorded.exists(key)) {
			recorded.set(key, true);
			edits.push({
				attributesClass: attributesClass,
				view: localView(),
				position: position,
				wrapper: wrapperClass(blockProps)
			});
			if (hasTemplate) {
				final view = localView().split(".");
				templates.push({
					attributesClass: attributesClass,
					entries: entries,
					locked: locked,
					view: view.slice(view.length - 2).join(".")
				});
			}
		}
		final object:Expr = {expr: EObjectDecl(fields), pos: options == null ? position : options.pos};
		return
			macro @:pos(position) wordpress.hx.gutenberg.block._internal.NativeUseInnerBlocksProps.edit(($blockProps : wordpress.hx.gutenberg.block.BlockElementProps),
				($object : wordpress.hx.gutenberg.block._internal.InnerBlocksOptions));
	}

	public static function save(props:Expr, blockProps:Expr):Expr {
		final position = Context.currentPos();
		final owner = propsOwner(props, "SaveProps", "InnerBlocksProps.save", "save");
		final key = positionKey(position);
		if (!recorded.exists(key)) {
			recorded.set(key, true);
			saves.push({
				attributesClass: classPath(owner),
				view: localView(),
				position: position,
				wrapper: wrapperClass(blockProps)
			});
		}
		return
			macro @:pos(position) wordpress.hx.gutenberg.block._internal.NativeUseInnerBlocksProps.save(($blockProps : wordpress.hx.gutenberg.block.BlockElementProps));
	}

	/** `Template.block` typed by itself: outside a template, where it describes no block. */
	public static function entryOutsideTemplate(position:Position):Expr {
		if (Context.defined("display")) {
			return macro @:pos(position) null;
		}
		return fail("WPX6136", "`Template.block` is outside the `template` of `InnerBlocksProps.edit`, so it places no block",
			"Move it into `InnerBlocksProps.edit(props, BlockProps.edit({}), {template: [...]})`", position);
	}

	/**
		After typing, in the compile that registers the blocks: every block
		that holds others shows them in its edit view and saves them (a
		dynamic block always saves them, and its render function must take
		them), and every template holds only blocks that the editor lets an
		author insert there. Nothing runs in a display request.
	**/
	public static function check(blocks:Array<RegisteredBlock>):Void {
		if (Context.defined("display")) {
			return;
		}
		final byClass = new Map<String, Array<RegisteredBlock>>();
		for (block in blocks) {
			final sharing = byClass.get(block.attributesClass) ?? [];
			sharing.push(block);
			byClass.set(block.attributesClass, sharing);
		}
		final byName = [for (block in blocks) block.name => block];
		final withoutContent = renderWithoutContent();
		final shown = new Map<String, InnerBlocksUse>();
		for (use in edits) {
			final block = soleBlock(byClass, use);
			final render = withoutContent.get(block.name);
			if (block.isDynamic && render != null) {
				fail("WPX6140",
					"`"
					+ block.name
					+ "` shows inner blocks in its edit view, but its render function `"
					+ render
					+ "` takes no `BlockContent`, so the page never shows them",
					"Take a `BlockContent` in `"
					+ functionName(render)
					+ "` after its attributes (and its context, when the block declares one), and print it; or remove `InnerBlocksProps.edit`",
					use.position);
			}
			if (!shown.exists(block.name)) {
				shown.set(block.name, use);
			}
		}
		for (block in blocks) {
			final use = shown.get(block.name);
			// Every dynamic block saves its inner blocks (DynamicBlockRuntime.save). A deprecation's save view writes an
			// earlier form of the block; only the others save the current one.
			final saved = block.isDynamic
				|| Lambda.exists(saves, save -> save.attributesClass == block.attributesClass
					&& !block.deprecatedSaves.contains(save.view));
			if (use != null && !saved) {
				fail("WPX6138",
					"`"
					+ block.name
					+ "` shows inner blocks in its edit view, but no save view calls `InnerBlocksProps.save` with its props, "
					+ "so saving the post drops them",
					"Spread `InnerBlocksProps.save(props, BlockProps.save({}))` on the element of its save view that holds them", use.position);
			}
		}
		for (block in blocks) {
			final layout = block.metadata.layoutSupport;
			if (layout == null) {
				continue;
			}
			if (block.isDynamic) {
				fail("WPX6145",
					"`"
					+ block.name
					+ "` declares `supports.layout`, but it is a dynamic block, and WordPress puts its layout classes on the first element "
					+ "that its render function writes, which WordPressHx does not check yet",
					"Declare it with `Blocks.staticBlock`, or remove `layout`", layout);
			}
			if (!shown.exists(block.name)) {
				fail("WPX6144",
					"`"
					+ block.name
					+ "` declares `supports.layout`, which lays out the blocks that a block holds, but no edit view calls "
					+ "`InnerBlocksProps.edit` with its props, so it holds none",
					"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on the element of its edit view that holds the blocks, or remove `layout`",
					layout);
			}
			// WordPress gives the layout's classes to the first element of the block whose class contains the class of the
			// last element with a class before the inner blocks (wp_render_layout_support_flag).
			final slug = block.name.substr(block.name.indexOf("/") + 1);
			final ownClass = "wp-block-" + StringTools.replace(block.name, "/", "-");
			final example = "Give the element a class, as in `InnerBlocksProps.save(props, {className: \"" + slug + "__items\"})`";
			for (save in saves) {
				if (save.attributesClass != block.attributesClass || block.deprecatedSaves.contains(save.view)) {
					continue;
				}
				switch save.wrapper {
					case OwnElement:
					case Unnamed:
						fail("WPX6146",
							"`"
							+ block.name
							+ "` declares `supports.layout`, but its save view writes the inner blocks in an element without a class, and "
							+ "WordPress finds the element that gets the layout classes by its class",
							example, save.position);
					case Unread:
						fail("WPX6146",
							"`"
							+ block.name
							+ "` declares `supports.layout`, but the compiler cannot read the class of the element that its save view "
							+ "writes the inner blocks in, and WordPress finds that element by its class",
							"Write the props in the call: `InnerBlocksProps.save(props, BlockProps.save({}))` for the block's own element, or `{className: \""
							+ slug
							+ "__items\"}` for an element inside it",
							save.position);
					case Named(className) if (ownClass.indexOf(className) >= 0):
						fail("WPX6146",
							"`"
							+ block.name
							+ "` declares `supports.layout`, but its save view gives the element that holds the inner blocks the class `"
							+ className
							+ "`, which the block's own class `"
							+ ownClass
							+ "` contains, so WordPress gives the layout classes to the block's own element",
							"Give the element a class that `"
							+ ownClass
							+ "` does not contain, as in `{className: \""
							+ slug
							+ "__items\"}`", save.position);
					case Named(_):
				}
			}
		}
		for (block in blocks) {
			final allowed = block.metadata.allowedBlocks;
			if (allowed != null && !shown.exists(block.name)) {
				fail("WPX6137",
					"`"
					+ block.name
					+ "` sets `allowedBlocks`, but no edit view calls `InnerBlocksProps.edit` with its props, so it holds no blocks",
					"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on the element of its edit view that holds the blocks"
					+ renderTakesContent(block),
					allowed.position);
			}
			for (relation in ["parent", "ancestor"]) {
				for (reference in (relation == "parent" ? block.metadata.parent : block.metadata.ancestor)) {
					final container = byName.get(reference.name);
					if (container == null || shown.exists(container.name)) {
						continue;
					}
					fail("WPX6137",
						"`"
						+ block.name
						+ "` names `"
						+ container.name
						+ "` in `"
						+ relation
						+ "`, but no edit view calls `InnerBlocksProps.edit` with the props of `"
						+ container.name
						+ "`, so the editor never places `"
						+ block.name
						+ "` there",
						"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `"
						+ simpleName(container.attributesClass)
						+ "`"
						+ renderTakesContent(container),
						reference.position);
				}
			}
		}
		for (template in templates) {
			final owner = (byClass.get(template.attributesClass) ?? [])[0];
			if (owner == null) {
				continue;
			}
			checkEntries("the template of `" + owner.name + "`", "the template", {name: owner.name, block: owner}, resolvedEntries(template.entries), byName,
				shown);
		}
		// A transform gives the target the source's inner blocks (createBlock in StaticBlockRuntime): a target that shows none
		// would hold them out of sight, and its save view would not write them; one whose edit view locks its template makes
		// them follow the template (useInnerBlockTemplateSync). The switcher lists only targets that the inserter may list
		// (getBlockTransformItems, canIncludeBlockTypeInInserter): `supports.inserter: false` keeps a target out of it.
		for (block in blocks) {
			for (transform in block.transforms) {
				final source = transform.direction == "from" ? transform.other : block.name;
				final target = transform.direction == "from" ? block.name : transform.other;
				final targetBlock = byName.get(target);
				if (targetBlock == null) {
					continue;
				}
				final targetClass = simpleName(targetBlock.attributesClass);
				final subject = BlockTransforms.subject(simpleName(block.attributesClass), transform.direction, simpleName(transform.otherClass));
				// The block that declares a `to` transform is its source, whose inner blocks are then "its inner blocks".
				final sourceBlocks = transform.direction == "to" ? "its inner blocks" : "the inner blocks of `" + simpleName(transform.otherClass) + "`";
				// Pasting a block into a container that does not admit it turns it into the container and inserts the
				// result's inner blocks (useClipboardHandler): a hidden target is used there only for the inner blocks that
				// the transform gives, which a source without inner blocks has none of.
				if (hiddenFromInserter(targetBlock) && !shown.exists(source)) {
					fail("WPX6037",
						subject
						+ " is never offered: `supports: {inserter: false}` keeps `"
						+ targetClass
						+ "` out of the inserter, so the toolbar's switcher never lists it",
						"Remove `inserter: false` from the supports of `"
						+ targetClass
						+ "`, or remove the transform", transform.position);
				}
				if (!shown.exists(source)) {
					continue;
				}
				if (!shown.exists(target)) {
					fail("WPX6037", subject
						+ " would lose "
						+ sourceBlocks
						+ ", as the edit view of `"
						+ targetClass
						+ "` shows none",
						"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `"
						+ targetClass
						+ "`, or remove the transform",
						transform.position);
				}
				final locked = Lambda.find(templates, view -> view.attributesClass == targetBlock.attributesClass && view.locked != null);
				// A source whose own edit view locks a template that fits the target's holds blocks that the target's template
				// keeps (synchronizeBlocksWithTemplate keeps a block whose name matches the entry at its place); blocks that
				// a merging transform puts together follow no one template.
				final sourceBlock = byName.get(source);
				final sourceLocked = sourceBlock == null ? null : Lambda.find(templates,
					view -> view.attributesClass == sourceBlock.attributesClass && view.locked != null);
				final fits = locked != null
					&& sourceLocked != null
					&& !transform.multi
					&& followsTemplate(resolvedEntries(sourceLocked.entries), resolvedEntries(locked.entries));
				if (locked != null && !fits) {
					fail("WPX6037",
						subject
						+ " would make "
						+ sourceBlocks
						+ " follow the locked template of `"
						+ targetClass
						+ "`: the edit view `"
						+ locked.view
						+ "` locks it with `templateLock: "
						+ locked.locked
						+ "`, so the editor drops or replaces the blocks that differ",
						"Remove the lock from `"
						+ locked.view
						+ "`, or remove the transform", transform.position);
				}
			}
		}
		for (block in blocks) {
			for (template in block.metadata.variationTemplates) {
				if (template.entries.length == 0) {
					continue;
				}
				final source = "the variation `" + template.variation + "` of `" + block.name + "`";
				if (!shown.exists(block.name)) {
					fail("WPX6137",
						"The variation `"
						+ template.variation
						+ "` of `"
						+ block.name
						+ "` gives it inner blocks, but no edit view calls `InnerBlocksProps.edit` with the props of `"
						+ block.name
						+ "`, so it holds none",
						"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `"
						+ simpleName(block.attributesClass)
						+ "`"
						+ renderTakesContent(block)
						+ ", or remove `innerBlocks`",
						template.position);
				}
				final entries = resolvedEntries(template.entries);
				checkEntries(source, "the variation's `innerBlocks`", {name: block.name, block: block}, entries, byName, shown);
				final replaced = lockedMismatch(block.name, block.attributesClass, entries, template.position);
				if (replaced != null) {
					final owner = BlockReferences.writtenName(replaced.block);
					fail("WPX6036",
						"The variation `"
						+ template.variation
						+ "` starts `"
						+ owner
						+ "` with "
						+ described(replaced.given)
						+ ", but `"
						+ replaced.view
						+ "` locks its template to "
						+ described(replaced.expected)
						+ " with `templateLock: "
						+ replaced.lock
						+ "`, so the editor makes the blocks follow the template",
						(replaced.block == block.name ? "Write `innerBlocks: " + templateCode(replaced.expected) + "`, or remove `innerBlocks`" : "Give `"
							+ owner
							+ "` the blocks `"
							+ templateCode(replaced.expected)
							+ "` in `innerBlocks`, or remove the blocks inside it"),
						replaced.position);
				}
			}
		}
	}

	/**
		The block whose props an `InnerBlocksProps.edit` call takes: the one
		block that the compile registers with that attributes class.
	**/
	static function soleBlock(byClass:Map<String, Array<RegisteredBlock>>, use:InnerBlocksUse):RegisteredBlock {
		final sharing = byClass.get(use.attributesClass) ?? [];
		if (sharing.length == 0) {
			fail("WPX6141",
				"`InnerBlocksProps.edit` takes the props of `"
				+ use.attributesClass
				+ "`, which is not the attributes class of a block of this plugin",
				"Add `Blocks.staticBlock("
				+ simpleName(use.attributesClass)
				+ ", ...)` to `blocks` of `WordPress.plugin`, or remove the call", use.position);
		}
		if (sharing.length > 1) {
			fail("WPX6141",
				"`InnerBlocksProps.edit` takes the props of `"
				+ use.attributesClass
				+ "`, which is the attributes class of two blocks, `"
				+ sharing[0].name + "` and `" + sharing[1].name + "`, so it does not tell whose inner blocks these are",
				"Give each block its own attributes class", use.position);
		}
		return sharing[0];
	}

	/**
		The entries with the names of the plugin blocks they name. An entry
		that named one before `WordPress.plugin` declared the blocks wrote an
		empty name into the template; that happens only where an editor's
		request types a view before the entry point (`-D wordpress-hx-ide`),
		whose compile writes nothing, and anywhere else it is refused, so that
		no such template ships.
	**/
	/**
		The first place among `entries`, which a variation gives the block
		`name` (of the attributes class `attributesClass`), or among the blocks
		they hold, where an edit view's template locked with `All` or
		`ContentOnly` would change the blocks given there: the editor makes
		them follow that template, even when the block holds some
		(useInnerBlockTemplateSync). Only entries that give inner blocks are
		looked into: a block without any gets the template's anyway.
	**/
	static function lockedMismatch(name:String, attributesClass:Null<String>, entries:Array<TemplateEntry>, position:Position):Null<{
		final block:String;
		final lock:String;
		final view:String;
		final given:Array<TemplateEntry>;
		final expected:Array<TemplateEntry>;
		final position:Position;
	}> {
		for (view in templates) {
			final lock = view.locked;
			if (attributesClass == null || view.attributesClass != attributesClass || lock == null) {
				continue;
			}
			final expected = resolvedEntries(view.entries);
			if (!followsTemplate(entries, expected)) {
				return {
					block: name,
					lock: lock,
					view: view.view,
					given: entries,
					expected: expected,
					position: position
				};
			}
		}
		for (entry in entries) {
			if (entry.children.length > 0) {
				final nested = lockedMismatch(entry.name, entry.classPath, entry.children, entry.position);
				if (nested != null) {
					return nested;
				}
			}
		}
		return null;
	}

	/** Whether `block` declares `supports: {inserter: false}`. */
	static function hiddenFromInserter(block:RegisteredBlock):Bool {
		return switch block.metadata.supports {
			case ObjectValue(fields): Lambda.exists(fields, field -> field.name == "inserter" && field.value.match(BoolValue(false)));
			case _: false;
		};
	}

	/** Template entries as a message names them: "`Heading`, `Paragraph`", and "`Group` holding `Paragraph`". */
	static function described(entries:Array<TemplateEntry>):String {
		return entries.length == 0 ? "nothing" : [
			for (entry in entries)
				"`"
				+ BlockReferences.writtenName(entry.name)
				+ "`"
				+ (entry.holds ? " holding " + described(entry.children) : "")].join(", ");
	}

	/** Template entries as an author writes them: `[Template.block(Paragraph), Template.block(Group, {}, [])]`. */
	static function templateCode(entries:Array<TemplateEntry>):String {
		return "[" + [
			for (entry in entries)
				"Template.block("
				+ BlockReferences.writtenName(entry.name)
				+ (entry.holds ? ", {}, " + templateCode(entry.children) : "")
				+ ")"].join(", ") + "]";
	}

	/**
		Whether blocks created from `entries` keep their place when the editor
		makes them follow `template` (synchronizeBlocksWithTemplate): the same
		block at each index, and inside each the blocks that the template's
		entry lists where it writes a list, an empty one included, which
		removes them.
	**/
	static function followsTemplate(entries:Array<TemplateEntry>, template:Array<TemplateEntry>):Bool {
		if (entries.length != template.length) {
			return false;
		}
		for (index in 0...template.length) {
			final wanted = template[index];
			final entry = entries[index];
			if (entry.name != wanted.name || (wanted.holds && !followsTemplate(entry.children, wanted.children))) {
				return false;
			}
		}
		return true;
	}

	static function resolvedEntries(entries:Array<TemplateEntry>):Array<TemplateEntry> {
		return [
			for (entry in entries) {
				final classPath = entry.classPath;
				var name = entry.name;
				if (classPath != null) {
					final declared = BlockReferences.blockOfClass(classPath, "The template block", entry.position);
					if (name == "" && !Context.defined("wordpress-hx-ide")) {
						// The editor compile declares the blocks before it types any view; only an IDE request types one first.
						fail("WPX6143",
							"WordPressHx internal error: the template block names the class `" + classPath +
							"` before `WordPress.plugin` declared the plugin's blocks",
							"Report it at https://github.com/fullofcaffeine/wordpresshx/issues", entry.position);
					}
					name = declared;
				}
				{
					name: name,
					classPath: classPath,
					position: entry.position,
					children: resolvedEntries(entry.children),
					holds: entry.holds
				};
			}
		];
	}

	/**
		WordPress lets an author insert a block where the container's
		`allowedBlocks` names it, or where the block's `parent` names the
		container, or, when neither list is set, anywhere
		(`canInsertBlockTypeUnmemoized` in the block editor's store); an empty
		`allowedBlocks` is set, and admits only by the block's `parent`. A
		template entry follows the same rule here; a WordPress block's own
		lists are not known, so only the plugin's lists count. `ancestor` is
		not checked: the blocks around the template's block are not known.
	**/
	static function checkEntries(source:String, remove:String, container:Container, entries:Array<TemplateEntry>, byName:Map<String, RegisteredBlock>,
			shown:Map<String, InnerBlocksUse>):Void {
		final rule = "WordPressHx requires every block of a template to be one that the editor lets an author insert there: " + source + " puts `";
		for (entry in entries) {
			final block = entry.classPath == null ? null : byName.get(entry.name);
			final allowedBlocks = container.block == null ? null : container.block.metadata.allowedBlocks;
			final allowed = allowedBlocks == null ? null : names(allowedBlocks.blocks);
			final parents = block == null || block.metadata.parent.length == 0 ? null : names(block.metadata.parent);
			final admitted = (allowed == null && parents == null)
				|| (allowed != null && allowed.contains(entry.name))
				|| (parents != null && parents.contains(container.name));
			if (!admitted) {
				final written = BlockReferences.writtenName(entry.name);
				if (allowed != null && allowed.length == 0 && block != null) {
					// An empty `allowedBlocks` admits only by the entry's `parent`.
					fail("WPX6139",
						rule
						+ entry.name
						+ "` in `"
						+ container.name
						+ "`, whose `allowedBlocks` is empty, so it admits only blocks whose `parent` names it",
						"Add `"
						+ BlockReferences.writtenName(container.name)
						+ "` to `parent` of `"
						+ written
						+ "`, or remove it from "
						+ remove,
						entry.position);
				}
				if (allowed != null) {
					fail("WPX6139", rule
						+ entry.name
						+ "` in `"
						+ container.name
						+ "`, whose `allowedBlocks` leaves it out",
						"Add `"
						+ written
						+ "` to `allowedBlocks` of `"
						+ BlockReferences.writtenName(container.name)
						+ "`, or remove it from "
						+ remove,
						entry.position);
				}
				fail("WPX6139", rule
					+ entry.name
					+ "` in `"
					+ container.name
					+ "`, and `parent` of `"
					+ entry.name
					+ "` does not name it",
					"Add `"
					+ BlockReferences.writtenName(container.name)
					+ "` to `parent` of `"
					+ written
					+ "`, or remove it from "
					+ remove, entry.position);
			}
			if (entry.children.length > 0) {
				if (block != null && !shown.exists(block.name)) {
					fail("WPX6137",
						source.substr(0, 1).toUpperCase()
						+ source.substr(1)
						+ " gives `"
						+ entry.name
						+ "` blocks of its own, but no edit view calls `InnerBlocksProps.edit` with the props of `"
						+ entry.name
						+ "`",
						"Spread `InnerBlocksProps.edit(props, BlockProps.edit({}))` on an element of the edit view of `"
						+ simpleName(block.attributesClass)
						+ "`"
						+ renderTakesContent(block)
						+ ", or remove the inner entries",
						entry.position);
				}
				checkEntries(source, remove, {name: entry.name, block: block}, entry.children, byName, shown);
			}
		}
	}

	/** The entries of a `template` or of an entry's inner blocks: an array literal written in the call. */
	static function templateItems(expression:Expr, subject:String):Array<Expr> {
		return switch unwrap(expression).expr {
			case EArrayDecl(values): values;
			case _: fail("WPX6136", subject + " is `" + ExprTools.toString(expression) + "`, not an array literal",
					"Write the blocks in the call, as `[Template.block(Card)]`", expression.pos);
		};
	}

	/**
		The inner blocks of a block variation (`innerBlocks`): `Template.block`
		entries, as a template takes them, written to `block.json` as
		WordPress's nested `[name, attributes, inner blocks]` arrays. An
		entry's attributes are values that `block.json` holds as written.
	**/
	public static function variationTemplate(expression:Expr):{final json:JsonValue; final entries:Array<TemplateEntry>;} {
		final items:Array<JsonValue> = [];
		final entries:Array<TemplateEntry> = [];
		for (item in templateItems(expression, "The `innerBlocks` of a variation")) {
			final built = templateEntry(item, true);
			items.push(built.json ?? ArrayValue([]));
			entries.push(built.entry);
		}
		return {json: ArrayValue(items), entries: entries};
	}

	/**
		`Template.block(reference, ?attributes, ?children)`, as written, and
		WordPress's template entry for it: an expression for a view, or, with
		`json`, its `block.json` form too.
	**/
	static function templateEntry(expression:Expr, json:Bool = false):{final native:Expr; final entry:TemplateEntry; final json:Null<JsonValue>;} {
		final arguments = switch unwrap(expression).expr {
			// Block metadata is written in the module of `WordPress.plugin`, which the server compile compiles too, without the
			// Gutenberg types: an import of `Template` there fails a wphx build with "Type not found". So `Template.block`
			// in block metadata is read by how it is written, as `Paragraph` and `CoreBlock.Heading` are there.
			case ECall({expr: EField(owner, "block")}, arguments) if (isTemplateClass(owner)
				|| (json && TEMPLATE_NAMES.contains(ExprTools.toString(owner)))):
				arguments;
			case _: fail("WPX6136", "The template entry `" + ExprTools.toString(expression) + "` is not a `Template.block` call",
					"Write each entry as `Template.block(Card, {title: \"First\"})`", expression.pos);
		};
		if (arguments.length == 0 || arguments.length > 3) {
			fail("WPX6136", "`Template.block` takes a block, its attributes and its inner blocks; this call has " + arguments.length + " arguments",
				"Write `Template.block(Card)`, `Template.block(Card, {title: \"First\"})` or `Template.block(Card, {}, [...])`", expression.pos);
		}
		final resolved = BlockReferences.resolve(arguments[0], "The template block", true);
		if (resolved.classPath != null && resolved.name == "") {
			requireDeclaredBlocks();
		}
		var attributes:Expr = macro @:pos(expression.pos) {};
		final attributesJson:Array<JsonField> = [];
		if (arguments.length > 1 && !isNullLiteral(arguments[1])) {
			final written = arguments[1];
			final values = switch written.expr {
				case EObjectDecl(values): values;
				// `{}` parses as an empty block.
				case EBlock([]): [];
				case _: fail("WPX6136", "The attributes of `Template.block` are `" + ExprTools.toString(written) + "`, not an object literal",
						"Write them in the call, as `{title: \"First\"}`", written.pos);
			};
			final classPath = resolved.classPath;
			if (classPath == null) {
				if (values.length > 0) {
					fail("WPX6136",
						"`Template.block` gives attributes to WordPress's block `"
						+ resolved.name
						+ "`, whose attributes WordPressHx does not type yet",
						"Remove the attributes, as in `Template.block("
						+ BlockReferences.writtenName(resolved.name)
						+ ")`", written.pos);
				}
			} else if (json) {
				final declared = BlockAttributeDeriver.derive(Context.parse(classPath, arguments[0].pos));
				for (value in values) {
					// `block.json` holds the attributes as a JSON object, which has each name once.
					if (Lambda.exists(attributesJson, done -> done.name == value.field)) {
						fail("WPX6036", "`Template.block` sets `" + value.field + "` twice", "Remove one of them", value.expr.pos);
					}
					attributesJson.push({name: value.field, value: BlockVariations.attributeValue(declared, resolved.name, value, "`Template.block`")});
				}
			} else {
				final owner = switch Context.getType(classPath) {
					case TInst(reference, _): reference.get();
					case _: fail("WPX6136", "`" + classPath + "` is not a class", "Name a block's attributes class", arguments[0].pos);
				};
				attributes = {
					expr: EObjectDecl([
						for (value in values)
							{
								field: value.field,
								expr: EditAttributesBuilder.checkValue(owner, EditAttributesBuilder.classField(owner, value.field, value.expr.pos),
									value.expr, "Template.block"),
								quotes: value.quotes
							}
					]),
					pos: written.pos
				};
			}
		}
		final name = resolved.name;
		final children:Array<TemplateEntry> = [];
		// In block.json an entry without attributes or inner blocks is [name]: WordPress decodes block.json into PHP arrays, which
		// give the editor an empty object as `[]`, and createBlock takes missing attributes as none.
		final entryJson:Array<JsonValue> = [StringValue(name)];
		final givesChildren = arguments.length > 2 && !isNullLiteral(arguments[2]);
		if (attributesJson.length > 0 || givesChildren) {
			entryJson.push(ObjectValue(attributesJson));
		}
		// Without inner blocks the entry is [name, attributes]: an empty list would remove the blocks that the block holds
		// wherever WordPress applies the template again (TemplateBlock).
		var native = macro @:pos(expression.pos) @:privateAccess wordpress.hx.gutenberg.block._internal.TemplateBlock.of($v{name}, $attributes);
		if (givesChildren) {
			final natives:Array<Expr> = [];
			final childrenJson:Array<JsonValue> = [];
			for (item in templateItems(arguments[2], "The inner blocks of `Template.block`")) {
				final built = templateEntry(item, json);
				natives.push(built.native);
				children.push(built.entry);
				if (built.json != null) {
					childrenJson.push(built.json);
				}
			}
			entryJson.push(ArrayValue(childrenJson));
			final childArray:Expr = {expr: EArrayDecl(natives), pos: arguments[2].pos};
			native = macro @:pos(expression.pos) @:privateAccess wordpress.hx.gutenberg.block._internal.TemplateBlock.holding($v{name}, $attributes,
				$childArray);
		}
		return {
			native: native,
			entry: {
				name: name,
				classPath: resolved.classPath,
				position: arguments[0].pos,
				children: children,
				holds: givesChildren
			},
			json: json ? ArrayValue(entryJson) : null
		};
	}

	/** How block metadata may write `wordpress.hx.gutenberg.block.Template`. */
	static final TEMPLATE_NAMES = ["Template", "wordpress.hx.gutenberg.block.Template"];

	static function isTemplateClass(owner:Expr):Bool {
		final typed = try {
			Context.typeExpr(owner);
		} catch (_:Error) {
			return false;
		};
		return switch typed.expr {
			case TTypeExpr(TClassDecl(reference)): final type = reference.get(); type.module == "wordpress.hx.gutenberg.block.Template" && type.name == "Template";
			case _: false;
		};
	}

	/** The attributes class of `EditProps<Attributes>` or `SaveProps<Attributes>`: one block's, not a type parameter's. */
	static function propsOwner(props:Expr, propsName:String, label:String, view:String):ClassType {
		final type = Context.follow(Context.typeof(props));
		final found = TypeTools.toString(type);
		final fix = "Pass the `props` that the block's " + view + " view receives";
		return switch type {
			case TInst(reference, [parameter]) if (reference.get().module == "wordpress.hx.gutenberg.block." + propsName):
				switch Context.follow(parameter) {
					case TInst(attributes, []) if (attributes.get().kind.match(KNormal)):
						attributes.get();
					case _:
						fail("WPX6135",
							"`"
							+ label
							+ "` takes the "
							+ view
							+ " props of one block, but this call has `"
							+ found
							+ "`, whose block the compiler cannot tell",
							fix, props.pos);
				}
			case _:
				fail("WPX6135", "`" + label + "` takes `" + propsName + "<Attributes>` first, found `" + found + "`", fix, props.pos);
		};
	}

	static function names(references:Array<BlockReference>):Array<String> {
		return [for (reference in references) reference.name];
	}

	static function classPath(owner:ClassType):String {
		return owner.pack.concat([owner.name]).join(".");
	}

	static function simpleName(classPath:String):String {
		return classPath.substr(classPath.lastIndexOf(".") + 1);
	}

	/**
		For a fix that makes a dynamic block show inner blocks: when its
		render function takes no `BlockContent`, it must take them too
		(`WPX6140`).
	**/
	static function renderTakesContent(block:RegisteredBlock):String {
		final render = block.isDynamic ? renderWithoutContent().get(block.name) : null;
		return render == null ? "" : ", and take them as a `BlockContent` in `" + functionName(render) + "`";
	}

	/** The class that the props of an `InnerBlocksProps` call give the element, as written in the call. */
	static function wrapperClass(blockProps:Expr):WrapperClass {
		return switch unwrap(blockProps).expr {
			case ECall({expr: EField(owner, "edit" | "save")}, _) if (isBlockProps(owner)):
				OwnElement;
			case EObjectDecl(fields):
				final className = Lambda.find(fields, field -> field.field == "className");
				className == null ? Unnamed : switch unwrap(className.expr).expr {
					// An interpolated string's class is known only when it runs.
					case EConst(CString(value, SingleQuotes)) if (value.indexOf("$") >= 0): Unread;
					case EConst(CString(value, _)): StringTools.trim(value).length == 0 ? Unnamed : Named(StringTools.trim(value));
					case EConst(CIdent("null")): Unnamed;
					case _: Unread;
				}
			// `{}` parses as an empty block.
			case EBlock([]): Unnamed;
			case _: Unread;
		};
	}

	static function isBlockProps(owner:Expr):Bool {
		final path = ExprTools.toString(owner);
		return path == "BlockProps" || path == "wordpress.hx.gutenberg.block.BlockProps";
	}

	/** `pack.Class.method` as `Class.method`. */
	static function functionName(path:String):String {
		final method = path.lastIndexOf(".");
		return simpleName(path.substr(0, method)) + path.substr(method);
	}

	/**
		The dynamic blocks whose render function takes no `BlockContent`, by
		name, with that function as `pack.Class.method`. The editor compile
		sees the markup package's functions without their types, so only the
		CLI's builds (`wphx build`, `wphx dev`) know them, from the plugin
		plan, and pass them as
		`-D wordpress_hx_render_without_block_content=name:function,...`.
		Without the define, as in an editor's request, none is known.
	**/
	static function renderWithoutContent():Map<String, String> {
		final value = Context.definedValue(RENDER_WITHOUT_CONTENT);
		final result = new Map<String, String>();
		if (value == null || value.length == 0) {
			return result;
		}
		for (entry in value.split(",")) {
			final separator = entry.indexOf(":");
			if (separator <= 0 || separator == entry.length - 1) {
				fail("WPX6143", "WordPressHx internal error: `-D " + RENDER_WITHOUT_CONTENT + "` holds `" + entry + "`, not `name:function`",
					"Report it at https://github.com/fullofcaffeine/wordpresshx/issues", Context.currentPos());
			}
			result.set(entry.substr(0, separator), entry.substr(separator + 1));
		}
		return result;
	}

	static inline final RENDER_WITHOUT_CONTENT = "wordpress_hx_render_without_block_content";

	static function isNullLiteral(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("null")): true;
			case _: false;
		};
	}

	static function unwrap(expression:Expr):Expr {
		return switch expression.expr {
			case EParenthesis(inner) | EMeta(_, inner): unwrap(inner);
			case _: expression;
		};
	}

	/**
		A template entry named a plugin block before `WordPress.plugin`
		declared the blocks. `check` resolves it in a compile that registers
		blocks; in any other compile, `WordPress.plugin` must have declared
		them by the end of typing, or the entry would ship without a name.
		An editor's request (`-D wordpress-hx-ide`) writes nothing.
	**/
	static function requireDeclaredBlocks():Void {
		if (pendingCheckInstalled || Context.defined("display")) {
			return;
		}
		pendingCheckInstalled = true;
		final position = Context.currentPos();
		Context.onAfterTyping(_ -> {
			if (!BlockReferences.hasDeclaredBlocks() && !Context.defined("wordpress-hx-ide")) {
				fail("WPX6132", "A template names a plugin block, but no `WordPress.plugin` declares blocks in this compile",
					"Name the block in a block of `WordPress.plugin`", position);
			}
		});
	}

	/** The function being typed, as `pack.Class.method`. */
	static function localView():String {
		final local = Context.getLocalClass();
		final owner = local == null ? "" : classPath(local.get());
		return owner + "." + (Context.getLocalMethod() ?? "");
	}

	static function positionKey(position:Position):String {
		final infos = Context.getPosInfos(position);
		return infos.file + ":" + infos.min + ":" + infos.max;
	}

	static function fail<T>(code:String, problem:String, fix:String, position:Position):T {
		Context.error(code + ": " + problem + ". Fix: " + fix + ".", position);
		throw "unreachable";
	}
}
#end
