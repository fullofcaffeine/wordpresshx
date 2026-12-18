package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
#end

#if macro
/** A block that a WordPressHx plugin declares: its attributes class and its name. */
typedef DeclaredBlock = {
	final classPath:String;
	final simpleName:String;
	final name:String;
}

/** What a block reference names: a block name, and the attributes class when it is the plugin's own block. */
typedef ResolvedBlock = {
	final name:String;
	final classPath:Null<String>;
	final position:Position;
}
#end

/**
	The block references of block metadata (`parent`, `ancestor`,
	`allowedBlocks`) and of templates (`Template.block`): a block's attributes
	class, which names a block of the plugin, or a `CoreBlock` value, which
	names a block of WordPress. Each becomes the block name WordPress reads.

	A plugin's editor compile declares every block of `WordPress.plugin`
	(`declare`) before it types any block, so that a reference may name a
	block declared later in the list.
**/
class BlockReferences {
	/**
		Record the blocks of the plugin, as `[["pack.Class", "namespace/name"], ...]`,
		in declaration order. `WordPress.plugin` calls it in the editor compiles.
	**/
	public static macro function declare(entries:Expr):Expr {
		final blocks:Array<DeclaredBlock> = [];
		switch entries.expr {
			case EArrayDecl(values):
				for (value in values) {
					switch value.expr {
						case EArrayDecl([{expr: EConst(CString(classPath, _))}, {expr: EConst(CString(name, _))}]):
							blocks.push({classPath: classPath, simpleName: classPath.substr(classPath.lastIndexOf(".") + 1), name: name});
						case _:
							Context.error("WPX6131: BlockReferences.declare takes [\"pack.Class\", \"namespace/name\"] pairs.", value.pos);
					}
				}
			case _:
				Context.error("WPX6131: BlockReferences.declare takes an array literal.", entries.pos);
		}
		declared = blocks;
		return macro null;
	}

	#if macro
	/** The plugin's blocks; null in a compile without `WordPress.plugin`, or before it declares them. */
	static var declared:Null<Array<DeclaredBlock>> = null;

	static var coreBlocks:Null<Array<String>> = null;

	/**
		The block that `expression` names; `subject` says where it is written,
		such as "`parent` entry".

		A class names the block that `WordPress.plugin` declares with it. When
		`WordPress.plugin` has not declared its blocks yet, which happens only
		where an editor's request types a view before the entry point, the
		class is resolved later: with `pending`, the result has the class and
		an empty name, which `blockOfClass` turns into the block after typing;
		without it, such as for `block.json`, which needs the name now, that is
		an error outside a display request.
	**/
	public static function resolve(expression:Expr, subject:String, pending:Bool = false):ResolvedBlock {
		final written = ExprTools.toString(expression);
		final unwrapped = unwrap(expression);
		final example = "a block's attributes class, such as `" + exampleClass() + "`, or a WordPress block, such as `Paragraph`";
		switch unwrapped.expr {
			case EConst(CString(value, _)):
				final named = Lambda.find(declared ?? [], block -> block.name == value);
				return fail("WPX6131", subject
					+ " `"
					+ written
					+ "` names a block by string",
					"Write "
					+ (StringTools.startsWith(value, "core/") ? "WordPress's block as `"
						+ CoreBlockBuilder.valueName(value)
						+ "`" : named != null ? "its attributes class, `"
						+ named.simpleName
						+ "`" : example),
					expression.pos);
			case ECast(_, _) | ECheckType(_, _):
				return fail("WPX6131", subject + " `" + written + "` converts a value, which could name any block", "Write " + example, expression.pos);
			case _:
		}
		final core = coreName(unwrapped);
		if (core != null) {
			final bare = switch unwrapped.expr {
				case EConst(CIdent(name)): name;
				case _: null;
			};
			final blocks = declared ?? [];
			final plugin = bare == null ? null : Lambda.find(blocks, block -> block.simpleName == bare);
			if (plugin != null) {
				return fail("WPX6133",
					subject
					+ " `"
					+ bare
					+ "` names both WordPress's block `"
					+ core
					+ "` and this plugin's block `"
					+ plugin.name
					+ "`, whose class is `"
					+ plugin.classPath
					+ "`",
					"Write `CoreBlock."
					+ bare
					+ "` for WordPress's block, or `"
					+ plugin.classPath
					+ "` for the plugin's", expression.pos);
			}
			return {name: core, classPath: null, position: expression.pos};
		}
		final typed = try {
			Context.typeExpr(unwrapped);
		} catch (_:Error) {
			null;
		};
		final owner = switch typed == null ? null : typed.expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _: null;
		};
		if (owner == null) {
			return fail("WPX6131", subject
				+ " `"
				+ written
				+ "` is neither a block's attributes class nor a WordPress block", "Write "
				+ example,
				expression.pos);
		}
		final classPath = owner.pack.concat([owner.name]).join(".");
		if (declared == null && (pending || Context.defined("display"))) {
			return {name: "", classPath: classPath, position: expression.pos};
		}
		return {name: blockOfClass(classPath, subject + " `" + written + "`", expression.pos), classPath: classPath, position: expression.pos};
	}

	/**
		The name of the one block that `WordPress.plugin` declares with the
		attributes class `classPath`; `subject` names the reference in a report.
		A class that no block has, or that two blocks share, names no block.
	**/
	public static function blockOfClass(classPath:String, subject:String, position:Position):String {
		final blocks = declared;
		final simpleName = classPath.substr(classPath.lastIndexOf(".") + 1);
		if (blocks == null) {
			return fail("WPX6132", subject + " names the class `" + classPath + "`, but no `WordPress.plugin` declares blocks in this compile",
				"Name the block in a block of `WordPress.plugin`", position);
		}
		final matching = blocks.filter(block -> block.classPath == classPath);
		if (matching.length == 0) {
			return fail("WPX6132",
				subject
				+ " names the class `"
				+ classPath
				+ "`, which is not the attributes class of a block that `blocks` of `WordPress.plugin` declares",
				"Add `Blocks.staticBlock("
				+ simpleName
				+ ", ...)` to `blocks`, or name a block's attributes class, such as `"
				+ exampleClass()
				+ "`, or a WordPress block, such as `Paragraph`",
				position);
		}
		if (matching.length > 1) {
			return fail("WPX6132",
				subject
				+ " names the class `"
				+ classPath
				+ "`, which is the attributes class of two blocks, `"
				+ matching[0].name + "` and `" + matching[1].name + "`, so it names neither",
				"Give each block its own attributes class", position);
		}
		return matching[0].name;
	}

	/** Whether `WordPress.plugin` has declared its blocks in this compile. */
	public static function hasDeclaredBlocks():Bool {
		return declared != null;
	}

	/** The block that a plugin's attributes class names, or null when the plugin declares no block with it. */
	public static function nameOfClass(classPath:String):Null<String> {
		final block = Lambda.find(declared ?? [], block -> block.classPath == classPath);
		return block == null ? null : block.name;
	}

	/** The attributes class's simple name of a declared block, for a fix; a WordPress block's `CoreBlock` name. */
	public static function writtenName(name:String):String {
		if (StringTools.startsWith(name, "core/")) {
			return CoreBlockBuilder.valueName(name);
		}
		final block = Lambda.find(declared ?? [], block -> block.name == name);
		return block == null ? name : block.simpleName;
	}

	/**
		The block name of a `CoreBlock` value written as `Paragraph` or
		`CoreBlock.Paragraph`, or null. `CoreBlock.Paragraph` types without an
		import, as in `WordPress.plugin`, whose server compile never types
		block metadata and cannot import the Gutenberg types.
	**/
	static function coreName(expression:Expr):Null<String> {
		final candidate = switch expression.expr {
			case EField({expr: EConst(CIdent("CoreBlock"))}, field): macro @:pos(expression.pos) wordpress.hx.gutenberg.block.CoreBlock.$field;
			case EConst(CIdent(_)) | EField(_, _): expression;
			case _: return null;
		};
		final typed = try {
			Context.typeExpr(macro @:pos(expression.pos) ($candidate : wordpress.hx.gutenberg.block.CoreBlock));
		} catch (_:Error) {
			return null;
		};
		final value = constantString(typed);
		if (value == null) {
			// A `CoreBlock` that is not a constant, such as a variable: the block it holds is not known while compiling.
			return fail("WPX6131", "`" + ExprTools.toString(expression) + "` is a `CoreBlock` whose value is not known while compiling",
				"Write the block's name itself, such as `Paragraph`, or a `static final` that holds one", expression.pos);
		}
		// A constant can hold a string that a conversion made a `CoreBlock`; only the profile's own blocks are WordPress's.
		if (!coreBlockNames(expression.pos).contains(value)) {
			return fail("WPX6131", "`"
				+ ExprTools.toString(expression)
				+ "` holds `"
				+ value
				+ "`, which is not a block that WordPress registers",
				"Write one of `CoreBlock`'s values, such as `Paragraph`", expression.pos);
		}
		return value;
	}

	/** The selected profile's core block names, read once per compile. */
	static function coreBlockNames(position:Position):Array<String> {
		final cached = coreBlocks;
		if (cached != null) {
			return cached;
		}
		final loaded = BlockInputs.coreBlockNames(Context.definedValue("wordpress_hx_profile") ?? "", position);
		coreBlocks = loaded;
		return loaded;
	}

	/** The string of a constant: a literal, or a `final` static field whose initializer is one, also through casts. */
	static function constantString(expression:TypedExpr):Null<String> {
		return switch expression.expr {
			case TConst(TString(value)): value;
			case TParenthesis(inner) | TCast(inner, null) | TMeta(_, inner): constantString(inner);
			case TField(_, FStatic(_, field)) if (field.get().isFinal):
				final value = field.get().expr();
				value == null ? null : constantString(value);
			case _: null;
		};
	}

	static function unwrap(expression:Expr):Expr {
		return switch expression.expr {
			case EParenthesis(inner) | EMeta(_, inner): unwrap(inner);
			case _: expression;
		};
	}

	static function exampleClass():String {
		final blocks = declared ?? [];
		return blocks.length > 0 ? blocks[0].simpleName : "Card";
	}

	static function fail<T>(code:String, problem:String, fix:String, position:Position):T {
		Context.error(code + ": " + problem + ". Fix: " + fix + ".", position);
		throw "unreachable";
	}
	#end
}
