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
	names a block of WordPress; block metadata may also name another plugin's
	block with `ForeignBlock.named`. Each becomes the block name WordPress
	reads.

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

		`metadata` says that the reference is in a block's `parent`,
		`ancestor` or `allowedBlocks`; only there may `ForeignBlock.named` name
		another plugin's block. Elsewhere, as in a template, that is an error.
	**/
	public static function resolve(expression:Expr, subject:String, pending:Bool = false, metadata:Bool = false):ResolvedBlock {
		final written = ExprTools.toString(expression);
		final unwrapped = unwrap(expression);
		final example = "a block's attributes class, such as `" + exampleClass() + "`, or a WordPress block, such as `Paragraph`";
		switch unwrapped.expr {
			case EConst(CString(value, _)):
				final named = Lambda.find(declared ?? [], block -> block.name == value);
				final another = metadata && BlockInputs.isBlockName(value) && !StringTools.startsWith(value, "core/");
				return fail("WPX6131", subject
					+ " `"
					+ written
					+ "` names a block by string",
					"Write "
					+ (StringTools.startsWith(value, "core/") ? "WordPress's block as `"
						+ CoreBlockBuilder.valueName(value)
						+ "`" : named != null ? "its attributes class, `"
						+ named.simpleName
						+ "`" : another ? "`ForeignBlock.named(\""
						+ value
						+ "\")` for another plugin's block, or "
						+ example : example),
					expression.pos);
			// Either form converts a value: the compiler cannot tell which block it holds.
			case ECast(_, _) | ECheckType(_, _):
				return fail("WPX6131", subject
					+ " `"
					+ written
					+ "` converts a value, so the compiler cannot check which block it names", "Write "
					+ example,
					expression.pos);
			case _ if (isForeign(unwrapped)):
				if (!metadata) {
					return fail("WPX6142", subject
						+ " `"
						+ written
						+ "` names another plugin's block, which WordPressHx does not place in a template",
						"Name a block of this plugin by its attributes class, such as `"
						+ exampleClass()
						+ "`, or a WordPress block, such as `Paragraph`",
						expression.pos);
				}
				return foreign(unwrapped, subject);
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

	/**
		`ForeignBlock.named` typed outside block metadata, where it names no
		block. The metadata of a block reads it without typing it.
	**/
	public static function foreignOutsideDeclaration(position:Position):Expr {
		if (Context.defined("display")) {
			return macro @:pos(position) null;
		}
		return fail("WPX6142", "`ForeignBlock.named` is outside `parent`, `ancestor` and `allowedBlocks` of a block declaration, so it names no block",
			"Move it into one of those lists, as in `allowedBlocks: [ForeignBlock.named(\"woocommerce/product-image\")]`", position);
	}

	/** Whether `WordPress.plugin` has declared its blocks in this compile. */
	public static function hasDeclaredBlocks():Bool {
		return declared != null;
	}

	/**
		The path of the class that `expression` names, when it names neither a
		WordPress block nor another plugin's block, so that it may be the
		attributes class of a block of the plugin; null otherwise.
	**/
	public static function namedClass(expression:Expr):Null<String> {
		final unwrapped = unwrap(expression);
		if (isForeign(unwrapped) || coreName(unwrapped) != null) {
			return null;
		}
		final typed = try {
			Context.typeExpr(unwrapped);
		} catch (_:Error) {
			null;
		};
		return switch typed == null ? null : typed.expr {
			case TTypeExpr(TClassDecl(reference)):
				final owner = reference.get();
				owner.pack.concat([owner.name]).join(".");
			case _: null;
		};
	}

	/** The attributes classes of the plugin's blocks, by their simple names, in declaration order. */
	public static function declaredClasses():Array<String> {
		return [for (block in declared ?? []) block.simpleName];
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

	/**
		`ForeignBlock.named("namespace/name")` in block metadata: a literal in
		WordPress's block name form that is neither WordPress's own (`core/`)
		nor a block that this plugin declares. Another name in a namespace of
		the plugin's blocks is valid: one vendor's plugins often share one.
	**/
	static function foreign(expression:Expr, subject:String):ResolvedBlock {
		final written = ExprTools.toString(expression);
		final value = switch expression.expr {
			case ECall(_, [{expr: EConst(CString(value, _))}]): value;
			case _: fail("WPX6142", subject + " `" + written + "` does not give the block's name as one string literal",
					"Write the name in the call, as `ForeignBlock.named(\"woocommerce/product-image\")`", expression.pos);
		};
		if (!BlockInputs.isBlockName(value)) {
			// `written` shows the name as a literal, with any line break escaped.
			return fail("WPX6142", subject + " `" + written + "` does not hold a block name",
				"Write the name as WordPress registers the block: `namespace/name`, each part lowercase letters, digits and hyphens that start with a letter",
				expression.pos);
		}
		if (StringTools.startsWith(value, "core/")) {
			final valueName = CoreBlockBuilder.valueName(value);
			return fail("WPX6142", subject + " `" + written + "` names WordPress's block `" + value + "`",
				coreBlockNames(expression.pos).contains(value) ? "Write `"
					+ valueName
					+ "`, or `CoreBlock."
					+ valueName
					+ "`" : "Write one of `CoreBlock`'s values, such as `Paragraph`; WordPress 7.0 registers no `" + value + "`",
				expression.pos);
		}
		final own = Lambda.find(declared ?? [], block -> block.name == value);
		if (own != null) {
			return fail("WPX6142", subject
				+ " `"
				+ written
				+ "` names `"
				+ value
				+ "`, a block of this plugin",
				"Write its attributes class, `"
				+ own.simpleName
				+ "`", expression.pos);
		}
		return {name: value, classPath: null, position: expression.pos};
	}

	/**
		Whether `expression` is a `ForeignBlock.named(...)` call. The owner is
		typed where it can be, so an import alias counts and another class of
		that name does not; where it cannot, as in `WordPress.plugin`, which
		writes `ForeignBlock` without an import, the written name decides.
	**/
	public static function isForeign(expression:Expr):Bool {
		final owner = switch unwrap(expression).expr {
			case ECall({expr: EField(owner, "named")}, _): owner;
			case _: return false;
		};
		final typed = try {
			Context.typeExpr(owner);
		} catch (_:Error) {
			null;
		};
		return switch typed == null ? null : typed.expr {
			case TTypeExpr(TClassDecl(reference)): pathOf(reference.get()) == FOREIGN_BLOCK;
			case null: final path = ExprTools.toString(owner); path == "ForeignBlock" || path == FOREIGN_BLOCK;
			case _: false;
		};
	}

	static final FOREIGN_BLOCK = "wordpress.hx.gutenberg.block.ForeignBlock";

	static function pathOf(type:ClassType):String {
		return type.pack.concat([type.name]).join(".");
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
