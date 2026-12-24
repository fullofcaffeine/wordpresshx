package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using Lambda;
using haxe.macro.TypeTools;
using haxe.macro.TypedExprTools;

/**
	Makes a value that can be null an error where the project's code joins it
	to a text: `"On " + value`, `value + "."`, `text += value`, `'On $value'`.

	Haxe's own null safety check refuses such a join only when both sides can
	be null, and otherwise the word `null` ends up in the text, for every
	visitor. A value that can be null is an error for that check when it is
	passed to an argument that cannot. So `check` gives Haxe a second version
	of each function that has such a join, in which every joined value is
	passed to `addToText(value:String)`:

	`"On " + value` in the project, `"On " + addToText(value)` in the copy.

	Haxe checks the copy with the original, and reports the value at its place
	in the project's file. The copies are in classes that nothing uses:
	`WordPress.requireNullSafety` makes them in the typing compile, which
	writes no PHP or JavaScript, and in the editor compiles, where Haxe's dead
	code elimination (`-dce full`) removes them after its null safety check
	and before Genes writes the scripts.

	**Why a copy.** This macro could look for the null itself, but Haxe does
	not tell a macro which values an `if (value == null) return` before the
	join left out. It would need its own version of that analysis, and each
	difference from Haxe's would refuse correct code, or accept a null, that
	the check beside it treats the other way. With the copy, Haxe decides, by
	the same rules as everywhere else.
**/
final class NullInText {
	/**
		Check the classes of `modules`, once Haxe has typed them and before
		its null safety check runs. A function with no value that Haxe could
		call nullable in a join is not copied: it cannot have the error.
	**/
	public static function check(modules:Map<String, Bool>):Void {
		var copies = 0;
		// The copies are not the project's code, so they have a place in this file: the checks that `WordPress` makes of the
		// project's classes, such as which may name a class of the markup package, have read the original.
		final here = (macro null).pos;
		// Haxe calls this once with every type, and again with the types that this and other macros add.
		Context.onAfterTyping(types -> {
			for (type in types) {
				switch type {
					case TClassDecl(_.get() => owner) if (modules.exists(sourceModule(owner))):
						final fields = copiedFields(owner);
						if (fields.length > 0) {
							Context.defineType({
								pack: ["wordpresshx", "_internal"],
								name: "NullInTextCopy" + copies++,
								pos: here,
								meta: ownerNullSafety(owner),
								kind: TDClass(),
								fields: fields
							});
						}
					case _:
				}
			}
		});
	}

	/** The module whose file has the code of `owner`; Haxe gives each use of a `@:generic` class a class in a module of its own. */
	static function sourceModule(owner:ClassType):String {
		return switch owner.kind {
			case KGenericInstance(_.get() => {module: module}, _): module;
			case _: owner.module;
		}
	}

	/** An abstract's functions are in a class that Haxe makes, without the metadata that the project wrote before the abstract. */
	static function ownerNullSafety(owner:ClassType):Metadata {
		return nullSafety(switch owner.kind {
			case KAbstractImpl(_.get() => {meta: meta}): meta;
			case _: owner.meta;
		});
	}

	/** A copy of each function, constructor, `__init__` and initial value of `owner` that joins a text and a value that may be null. */
	static function copiedFields(owner:ClassType):Array<Field> {
		final copied:Array<Field> = [];
		function add(body:Null<TypedExpr>, access:Array<Access>, meta:Metadata, position:Position):Void {
			try {
				if (body == null || !joinsNullable(body)) {
					return;
				}
				copied.push({
					name: "copy" + copied.length,
					pos: position,
					access: access,
					meta: meta,
					kind: FFun({args: [], expr: Context.storeTypedExpr(withArguments(body))})
				});
			} catch (failure:haxe.Exception) {
				// A text of several hundred parts is too deep for a macro. It compiled before this check, so it stays unchecked.
				if (failure.message != "Stack overflow") {
					throw failure;
				}
			}
		}
		for (field in owner.statics.get()) {
			add(field.expr(), [AStatic], nullSafety(field.meta), field.pos);
		}
		add(owner.init, [AStatic], [], owner.pos);
		// Not static: these use `this`, which Haxe refuses in a static function.
		final constructor = owner.constructor == null ? [] : [owner.constructor.get()];
		for (field in owner.fields.get().concat(constructor)) {
			add(field.expr(), [], nullSafety(field.meta), field.pos);
		}
		return copied;
	}

	/** Only `@:nullSafety`, so that `@:nullSafety(Off)` holds for the copy: other metadata, such as `@:build`, would act again. */
	static function nullSafety(meta:MetaAccess):Metadata {
		return meta.extract(":nullSafety");
	}

	static function joinsNullable(within:TypedExpr):Bool {
		var found = false;
		function look(expression:TypedExpr):Void {
			if (found) {
				return;
			}
			final joined = join(expression);
			found = joined != null && (mayBeNull(joined.left) || mayBeNull(joined.right));
			expression.iter(look);
		}
		look(within);
		return found;
	}

	/** `expression` with each joined value as the argument of `addToText`. */
	static function withArguments(expression:TypedExpr):TypedExpr {
		final joined = join(expression);
		if (joined == null) {
			return expression.map(withArguments);
		}
		function same(changed:TypedExprDef):TypedExpr {
			return {expr: changed, t: expression.t, pos: expression.pos};
		}
		return switch expression.expr {
			// Haxe refuses these itself, whatever was tested before; one error is enough. It looks at the two values with the
			// `Std.string` that it added, so it does not refuse a text and a date that can both be null.
			case TBinop(OpAdd, left, right) if (isNullable(left.t) && isNullable(right.t)):
				expression.map(withArguments);
			case TBinop(OpAssignOp(OpAdd), target, _):
				// `text += value` also reads `text`, but an argument cannot be assigned to: check it in a line of its own.
				final assignment = same(TBinop(OpAssignOp(OpAdd), withArguments(target), asArgument(joined.right)));
				mayBeNull(joined.left) ? same(TBlock([asArgument(joined.left), assignment])) : assignment;
			case _:
				same(TBinop(OpAdd, asArgument(joined.left), asArgument(joined.right)));
		}
	}

	static function asArgument(value:TypedExpr):TypedExpr {
		if (!mayBeNull(value)) {
			return withArguments(value);
		}
		final addToText = Context.typeExpr(macro @:pos(value.pos) wordpresshx._internal.NullInText.addToText);
		return {expr: TCall(addToText, [withArguments(value)]), t: Context.getType("String"), pos: value.pos};
	}

	/** The two values of a `+` or `+=` that makes a text, or null for another expression. */
	static function join(expression:TypedExpr):Null<{left:TypedExpr, right:TypedExpr}> {
		return switch expression.expr {
			case TBinop(OpAdd | OpAssignOp(OpAdd), left, right) if (isText(expression.t)): {
					left: written(left, expression.pos),
					right: written(right, expression.pos)
				};
			case _: null;
		}
	}

	/** Also an abstract over a text: a `+` of its own without a function body stays a `+` here. */
	static function isText(type:Type):Bool {
		return switch type.followWithAbstracts() {
			case TInst(_.get() => {pack: [], name: "String"}, _): true;
			case _: false;
		}
	}

	/**
		The value as the project wrote it. Haxe puts `Std.string` around a value
		that is no text, with the position of the value itself. A `Std.string` in
		the project's code is longer than its argument, and says that the word
		`null` is fine. In the code of an inline function or a macro, every part
		can have the position of the call, the join too: there the two look the
		same, and it counts as written.
	**/
	static function written(value:TypedExpr, join:Position):TypedExpr {
		return switch value.expr {
			case TCall({expr: TField(_, FStatic(_.get() => {pack: [], name: "Std"}, _.get() => {name: "string"}))}, [inner])
				if (samePlace(inner.pos, value.pos) && !samePlace(value.pos, join)): inner;
			case _: value;
		}
	}

	static function samePlace(left:Position, right:Position):Bool {
		final first = Context.getPosInfos(left);
		final second = Context.getPosInfos(right);
		return first.file == second.file && first.min == second.min && first.max == second.max;
	}

	/**
		Whether Haxe's check could find `value` nullable: by its type, or by a
		null in the last value of a branch. It only saves copies of functions
		that have nothing to check. Haxe decides about the rest, so an answer
		that is true too often does no harm.
	**/
	static function mayBeNull(value:TypedExpr):Bool {
		return isNullable(value.t) || switch value.expr {
			case TConst(TNull): true;
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, _): mayBeNull(inner);
			case TBinop(OpAssign, _, inner): mayBeNull(inner);
			case TBlock(lines): lines.length > 0 && mayBeNull(lines[lines.length - 1]);
			case TIf(_, yes, no): mayBeNull(yes) || (no != null && mayBeNull(no));
			case TSwitch(_, cases, otherwise): cases.exists(one -> mayBeNull(one.expr)) || (otherwise != null && mayBeNull(otherwise));
			case TTry(body, catches): mayBeNull(body) || catches.exists(one -> mayBeNull(one.expr));
			case _: false;
		}}

	static function isNullable(type:Type):Bool {
		return switch type {
			case TAbstract(_.get() => {pack: [], name: "Null"}, _): true;
			// As in Haxe's check, an abstract over a nullable type is nullable.
			case TAbstract(_.get() => over, given) if (!over.meta.has(":coreType")): isNullable(over.type.applyTypeParameters(over.params, given));
			case TType(_, _) | TLazy(_): isNullable(Context.follow(type, true));
			case TMono(_.get() => known): known != null && isNullable(known);
			case _: false;
		}
	}
}
#else

/** What the copies that the macro of this name makes call. No compiled code calls it. */
@:noCompletion
final class NullInText {
	public static function addToText(value:String):String {
		return value;
	}
}
#end
