package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;

/** One `block` transform that a block declares in `transforms.from` or `transforms.to`. */
typedef BlockTransform = {
	/** `from`: the block `other` becomes the declaring block; `to`: the declaring block becomes `other`. */
	final direction:String;

	/** The other block's name and attributes class. */
	final other:String;

	final otherClass:String;

	/** The function from the source's attributes to the target's, as written. */
	final transform:Expr;

	/** Whether the function takes an array: the transform then merges several selected blocks (`isMultiBlock`). */
	final multi:Bool;

	final position:Position;
}

/** The transforms of one block, as the checks after typing read them. */
typedef DeclaredTransforms = {
	final name:String;
	final transforms:Array<BlockTransform>;
}

/**
	A static block's `transforms`: `{from: [...], to: [...]}`, each entry a
	`block` transform written as `{block: Card, transform: NoteTransforms.fromCard}`.
	`block` names another block of the plugin by its attributes class; the
	function maps one block's attributes class to the other's, or an array of
	them to merge several selected blocks into one (`isMultiBlock`). The
	editor script gets the transforms in `registerBlockType`'s settings, not
	in `block.json`, which has no `transforms`.

	The editor reads them as the pinned Gutenberg does (`@wordpress/blocks`
	15.13.0, `switchToBlockType` and `getPossibleBlockTransformations`):

	- the toolbar's "Transform to" lists the blocks that a selected block may
	  become: the targets of its `to` transforms, and the blocks whose `from`
	  transforms name it;
	- for one selected block, the first transform that fits is used, a `to`
	  transform of the source before a `from` transform of the target; for
	  several, the first that merges several (`isMultiBlock`), which also
	  takes one block;
	- the transform's function receives the attributes and the inner blocks
	  of the source, or of every selected block.
**/
class BlockTransforms {
	/** Keys of a WordPress transform that WordPressHx does not type yet, or writes itself. */
	static final UNTYPED_KEYS = ["isMatch", "priority", "__experimentalConvert"];

	/** The `transforms` of the block `name`, whose attributes class is `owner`. */
	public static function parse(written:Expr, owner:ClassType, name:String):Array<BlockTransform> {
		final expression = undisplayed(written);
		final other = exampleBlock(owner);
		final example = "transforms: {from: [{block: " + other + ", transform: " + owner.name + "Transforms.from" + other + "}]}";
		final fields = switch expression.expr {
			case EObjectDecl(fields): fields;
			// `{}` parses as an empty block.
			case EBlock([]): [];
			case _: fail("WPX6037", "`transforms` is `"
					+ ExprTools.toString(expression)
					+ "`, not an object literal. Fix: Write `"
					+ example
					+ "`.",
					expression.pos);
		};
		if (fields.length == 0) {
			fail("WPX6037", "`transforms` is empty. Fix: Write `from` or `to` transforms, as in `" + example + "`, or remove `transforms`.", expression.pos);
		}
		final transforms:Array<BlockTransform> = [];
		final seen:Array<String> = [];
		for (field in fields) {
			if (seen.contains(field.field)) {
				fail("WPX6037", "`transforms` sets `" + field.field + "` twice. Fix: Remove one of them.", field.expr.pos);
			}
			seen.push(field.field);
			switch field.field {
				case "from" | "to":
					final entries = switch undisplayed(field.expr).expr {
						case EArrayDecl(entries): entries;
						case _: fail("WPX6037",
								"`transforms."
								+ field.field
								+ "` is `"
								+ ExprTools.toString(field.expr)
								+ "`, not an array literal. Fix: Write `"
								+ field.field
								+ ": [{block: "
								+ other
								+ ", transform: "
								+ owner.name
								+ "Transforms."
								+ field.field
								+ other
								+ "}]`.",
								field.expr.pos);
					};
					if (entries.length == 0) {
						fail("WPX6037", "`transforms." + field.field + "` is empty. Fix: Write its transforms, or remove `" + field.field + "`.",
							field.expr.pos);
					}
					for (entry in entries) {
						transforms.push(transform(entry, field.field, owner, name));
					}
				case "ungroup":
					fail("WPX6037", "`transforms.ungroup` is not typed yet. Fix: Remove `ungroup`.", field.expr.pos);
				case key:
					fail("WPX6037",
						"`transforms` has no `"
						+ key
						+ "`: WordPressHx takes `from` and `to`. Fix: Remove `"
						+ key
						+ "`, or rename it to one of them.",
						field.expr.pos);
			}
		}
		return transforms;
	}

	/** One entry of `transforms.from` or `transforms.to`. */
	static function transform(written:Expr, direction:String, owner:ClassType, name:String):BlockTransform {
		final entry = undisplayed(written);
		final other = exampleBlock(owner);
		final example = "{block: " + other + ", transform: " + owner.name + "Transforms." + direction + other + "}";
		final fields = switch entry.expr {
			case EObjectDecl(fields): fields;
			case _: fail("WPX6037", "A transform is `" + ExprTools.toString(entry) + "`, not an object literal. Fix: Write `" + example + "`.", entry.pos);
		};
		var blockExpr:Null<Expr> = null;
		var transformExpr:Null<Expr> = null;
		final seen:Array<String> = [];
		for (field in fields) {
			if (seen.contains(field.field)) {
				fail("WPX6037", "A transform sets `" + field.field + "` twice. Fix: Remove one of them.", field.expr.pos);
			}
			seen.push(field.field);
			switch field.field {
				case "block":
					blockExpr = field.expr;
				case "transform":
					transformExpr = field.expr;
				case "type":
					fail("WPX6037",
						"A transform's `type` is not written: WordPressHx takes `block` transforms, from one block of the plugin to another, and writes `type: \"block\"` itself; `raw`, `shortcode`, `prefix`, `enter` and `files` transforms are not typed yet. Fix: Remove `type`.",
						field.expr.pos);
				case "blocks":
					fail("WPX6037",
						"A transform names one block, in `block`: its function takes that block's attributes. Fix: Write `block: " + other +
						"`, and a transform for each block.",
						field.expr.pos);
				case "isMultiBlock":
					fail("WPX6037",
						"A transform's `isMultiBlock` is not written: WordPressHx reads it from the function, and one that takes an array, such as `Array<" +
						other + ">`, merges several selected blocks. Fix: Remove `isMultiBlock`.",
						field.expr.pos);
				case key if (UNTYPED_KEYS.contains(key)):
					fail("WPX6037", "A transform's `" + key + "` is not typed yet. Fix: Remove `" + key + "`.", field.expr.pos);
				case key:
					fail("WPX6037",
						"A transform has no `"
						+ key
						+ "`: WordPressHx takes `block` and `transform`. Fix: Remove `"
						+ key
						+ "`, or rename it to one of them.",
						field.expr.pos);
			}
		}
		if (blockExpr == null || transformExpr == null) {
			return fail("WPX6037", "A transform needs a `block` and a `transform`. Fix: Write `" + example + "`.", entry.pos);
		}
		final subject = "A `" + direction + "` transform's `block`";
		final written = ExprTools.toString(blockExpr);
		if (BlockReferences.isForeign(blockExpr)) {
			fail("WPX6037",
				subject
				+ " `"
				+ written
				+
				"` names another plugin's block, whose attributes WordPressHx does not know, so it cannot type the transform's function. Fix: Name a block of this plugin by its attributes class, such as `"
				+ other
				+ "`.",
				blockExpr.pos);
		}
		// A class that no block has: named here with the plugin's own blocks, as a transform takes no WordPress block yet.
		final named = BlockReferences.namedClass(blockExpr);
		if (named != null && BlockReferences.hasDeclaredBlocks() && BlockReferences.nameOfClass(named) == null) {
			final others = BlockReferences.declaredClasses().filter(simpleName -> simpleName != owner.name && simpleName != written);
			fail("WPX6037",
				subject
				+ " `"
				+ written
				+ "` is the class `"
				+ named
				+ "`, which no block of `WordPress.plugin` has as its attributes class. Fix: Add `Blocks.staticBlock("
				+ named.substr(named.lastIndexOf(".") + 1)
				+ ", ...)` to `blocks`"
				+ (others.length == 0 ? "" : ", or name the attributes class of another block, such as `" + others[0] + "`")
				+ ".",
				blockExpr.pos);
		}
		final resolved = BlockReferences.resolve(blockExpr, subject);
		final classPath = resolved.classPath;
		if (classPath == null) {
			return fail("WPX6037",
				subject
				+ " `"
				+ written
				+ "` names WordPress's block `"
				+ resolved.name
				+
				"`, whose attributes WordPressHx does not type yet (wordpresshx-sdk-065.6), so it cannot type the transform's function. Fix: Name a block of this plugin by its attributes class, such as `"
				+ other
				+ "`.",
				blockExpr.pos);
		}
		final ownerPath = owner.pack.concat([owner.name]).join(".");
		if (classPath == ownerPath) {
			fail("WPX6037",
				subject
				+ " `"
				+ written
				+ "` names `"
				+ name
				+ "` itself, but a transform turns a block into another one. Fix: Name another block, or remove the transform.",
				blockExpr.pos);
		}
		final otherClass = switch Context.getType(classPath) {
			case TInst(reference, _): reference.get();
			case _: fail("WPX6037", subject + " `" + written + "` is not a class.", blockExpr.pos);
		};
		final source = direction == "from" ? otherClass : owner;
		final target = direction == "from" ? owner : otherClass;
		// The editor holds a rich-text attribute as a RichTextData value (getBlockAttributes in @wordpress/blocks 15.13.0),
		// which the attributes class types as a String: the function would read another type than its own.
		final sourcePath = source.pack.concat([source.name]).join(".");
		final richText = Lambda.find(BlockAttributeDeriver.derive(Context.parse(sourcePath, entry.pos)), attribute -> attribute.typeName == "rich-text");
		if (richText != null) {
			fail("WPX6037",
				"A `"
				+ direction
				+ "` transform turns `"
				+ (direction == "from" ? resolved.name : name)
				+ "`, whose attribute `"
				+ richText.name
				+ "` is rich text, into another block: the editor holds rich text as a `RichTextData` value, not the `String` that `"
				+ source.name
				+
				"` declares, so the transform's function would read another type. Fix: Remove the transform; WordPressHx does not give a transform rich text yet.",
				entry.pos);
		}
		// The editor holds an enum attribute as its @:wpValue string, and createBlock stores what the function returns as it
		// is: the function would read a string as an enum value, and write an enum value that the parser drops after a reload
		// (EditAttributes.set refuses an enum value for the same reason, WPX6106).
		for (side in [source, target]) {
			final path = side.pack.concat([side.name]).join(".");
			final enumAttribute = Lambda.find(BlockAttributeDeriver.derive(Context.parse(path, entry.pos)), attribute -> attribute.enumNames.keys().hasNext());
			if (enumAttribute != null) {
				fail("WPX6037",
					"A `"
					+ direction
					+ "` transform turns `"
					+ (direction == "from" ? resolved.name : name)
					+ "` into `"
					+ (direction == "from" ? name : resolved.name)
					+ "`, and `"
					+ side.name
					+ "`'s attribute `"
					+ enumAttribute.name
					+ "` is an enum: the editor holds it as its `@:wpValue` string, not as the `"
					+ TypeTools.toString(enumAttribute.fieldType)
					+ "` value that `"
					+ side.name
					+ "` declares, so the transform's function would "
					+ (side == source ? "read" : "write")
					+ " another type. Fix: Remove the transform; WordPressHx does not give a transform enum attributes yet.",
					entry.pos);
			}
		}
		final type = Context.follow(Context.typeof(transformExpr));
		// WordPress makes the block from what the function returns (createBlock), which must be attributes.
		switch type {
			case TFun([_], result) if (EditAttributesBuilder.isNullable(result)):
				fail("WPX6037",
					"A `"
					+ direction
					+ "` transform's `transform` is `"
					+ ExprTools.toString(transformExpr)
					+ "`, which returns `"
					+ TypeTools.toString(result)
					+ "`, but WordPress makes the block from the result, so it must be a `"
					+ target.name
					+ "`. Fix: Return a `"
					+ target.name
					+ "`, not `Null<"
					+ target.name
					+ ">`.",
					transformExpr.pos);
			case _:
		}
		final multi = switch type {
			case TFun([argument], result) if (isClass(result, target)):
				if (isClass(argument.t, source)) {
					false;
				} else if (isArrayOf(argument.t, source)) {
					true;
				} else {
					wrongFunction(transformExpr, type, direction, source, target);
				}
			case _: wrongFunction(transformExpr, type, direction, source, target);
		};
		return {
			direction: direction,
			other: resolved.name,
			otherClass: classPath,
			transform: transformExpr,
			multi: multi,
			position: entry.pos
		};
	}

	static function wrongFunction<T>(expression:Expr, type:Type, direction:String, source:ClassType, target:ClassType):T {
		final parameter = source.name.substr(0, 1).toLowerCase() + source.name.substr(1);
		return fail("WPX6037",
			"A `"
			+ direction
			+ "` transform's `transform` is `"
			+ ExprTools.toString(expression)
			+ "`, a `"
			+ TypeTools.toString(type)
			+ "`, but it must map `"
			+ source.name
			+ "` to `"
			+ target.name
			+ "`, or `Array<"
			+ source.name
			+ ">` to `"
			+ target.name
			+ "` to merge several selected blocks. Fix: Give it the type `("
			+ parameter
			+ ":"
			+ source.name
			+ ") -> "
			+ target.name
			+ "`.",
			expression.pos);
	}

	/**
		`expression` without the marker of an editor's completion request
		(`EDisplay`), which the compiler wraps around what the cursor is in.
	**/
	static function undisplayed(expression:Expr):Expr {
		return switch expression.expr {
			case EDisplay(inner, _): undisplayed(inner);
			case _: expression;
		};
	}

	/** A block of the plugin other than `owner` to name in a fix, by its attributes class. */
	static function exampleBlock(owner:ClassType):String {
		return BlockReferences.declaredClasses().filter(simpleName -> simpleName != owner.name)[0] ?? "Card";
	}

	static function isClass(type:Type, expected:ClassType):Bool {
		return switch Context.follow(type) {
			case TInst(reference, []): final actual = reference.get(); actual.module == expected.module && actual.name == expected.name;
			case _: false;
		};
	}

	static function isArrayOf(type:Type, expected:ClassType):Bool {
		return switch Context.follow(type) {
			case TInst(reference, [item]): final array = reference.get(); array.pack.length == 0 && array.name == "Array" && isClass(item, expected);
			case _: false;
		};
	}

	/**
		The `registerBlockType` entry of `transform`, which the block `name`
		declares. Its `blocks` names the other block either way: the source of
		a `from` transform, the target of a `to` transform (switchToBlockType
		matches a `to` transform by the target's name).
	**/
	public static function native(transform:BlockTransform, name:String):Expr {
		final named = transform.other;
		final target = transform.direction == "from" ? name : transform.other;
		final map = transform.transform;
		return transform.multi ? macro @:pos(transform.position) wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.multiBlockTransform($v{named},
			$v{target},
			$map) : macro @:pos(transform.position) wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.blockTransform($v{named}, $v{target}, $map);
	}

	/**
		Refuse a transform that the editor never uses. For the blocks `source`
		and `target`, the editor tries the `to` transforms of the source, then
		the `from` transforms of the target, in the order written, and takes
		the first that fits (switchToBlockType): for one selected block, the
		first of all; for several, the first that merges several.
	**/
	public static function checkUse(blocks:Array<DeclaredTransforms>):Void {
		final pairs:Array<{final source:String; final target:String;}> = [];
		for (block in blocks) {
			for (transform in block.transforms) {
				final source = transform.direction == "from" ? transform.other : block.name;
				final target = transform.direction == "from" ? block.name : transform.other;
				if (!Lambda.exists(pairs, pair -> pair.source == source && pair.target == target)) {
					pairs.push({source: source, target: target});
				}
			}
		}
		for (pair in pairs) {
			final candidates:Array<{final owner:String; final transform:BlockTransform;}> = [];
			for (direction in ["to", "from"]) {
				final owner = direction == "to" ? pair.source : pair.target;
				final other = direction == "to" ? pair.target : pair.source;
				final block = Lambda.find(blocks, block -> block.name == owner);
				if (block != null) {
					for (transform in block.transforms) {
						if (transform.direction == direction && transform.other == other) {
							candidates.push({owner: owner, transform: transform});
						}
					}
				}
			}
			final single = candidates[0];
			final several = Lambda.find(candidates, candidate -> candidate.transform.multi);
			for (candidate in candidates) {
				if (candidate == single || candidate == several) {
					continue;
				}
				final subject = described(candidate.owner, candidate.transform);
				fail("WPX6037",
					subject.substr(0, 1).toUpperCase()
					+ subject.substr(1)
					+ " is never used: the editor takes the first transform that fits, and for one selected block that is "
					+ described(single.owner, single.transform)
					+ (candidate.transform.multi ? ", and for several " + described(several.owner,
						several.transform) : ", while a transform of one block does not take several")
					+ ". Fix: Remove it, or the transform that the editor takes first.",
					candidate.transform.position);
			}
		}
	}

	/** "the `to` transform `TagTransforms.listOf` of `shop/tag` to `shop/tag-list`" */
	static function described(owner:String, transform:BlockTransform):String {
		return "the `" + transform.direction + "` transform `" + ExprTools.toString(transform.transform) + "` of `" + owner + "` " + transform.direction
			+ " `" + transform.other + "`";
	}
}
#end
