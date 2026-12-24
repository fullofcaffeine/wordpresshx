package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;

using Lambda;
using haxe.macro.TypeTools;
using haxe.macro.TypedExprTools;

/**
	Lets Haxe's own null safety check decide about code that it does not see
	as the project wrote it. `check` gives Haxe a copy of each function with
	such code, in which the code has a form that the check follows:

	- A value that is joined to a text: `"On " + value`, `value + "."`,
	  `text += value`, `'On $value'`. Haxe refuses such a join only when both
	  sides can be null, and otherwise the word `null` ends up in the text, for
	  every visitor. In the copy the value is passed to
	  `addToText(value:String)`, which takes no null.
	- Code of a library that Haxe inlined into the function (`shown`). On
	  JavaScript that is `items.map(...)`, and with it `<for {item in items}>`,
	  and `value` and `set` of a React state. The check misses a null list
	  there, does not follow `state.value != null`, and refuses a null for a
	  state that takes one. The copy has the plain field or call, and Haxe
	  checks the copy instead of the original, which gets `@:nullSafety(Off)`.

	Haxe reports a value at its place in the project's file. The copies are in
	classes that nothing uses: `WordPress.requireNullSafety` makes them in the
	typing compile, which writes no PHP or JavaScript, and in the editor
	compiles, where Haxe's dead code elimination (`-dce full`) removes them
	after its null safety check and before Genes writes the scripts.

	**Why a copy.** This macro could look for the null itself, but Haxe does
	not tell a macro which values an `if (value == null) return` before the
	place left out. It would need its own version of that analysis, and each
	difference from Haxe's would refuse correct code, or accept a null, that
	the check beside it treats the other way. With the copy, Haxe decides, by
	the same rules as everywhere else.
**/
final class NullCopies {
	/**
		Check the classes of `modules`, once Haxe has typed them and before
		its null safety check runs. A function without such code is not copied.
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
								name: "NullCopiesCopy" + copies++,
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

	/** A copy of each function, constructor, `__init__` and initial value of `owner` that joins a text and a value that may be null, or has inlined code to show. */
	static function copiedFields(owner:ClassType):Array<Field> {
		final copied:Array<Field> = [];
		function add(body:Null<TypedExpr>, access:Array<Access>, meta:Metadata, position:Position, ?original:MetaAccess):Void {
			try {
				if (body == null) {
					return;
				}
				final plain = original == null ? null : shown(body);
				if (plain == null && !joinsNullable(body)) {
					return;
				}
				copied.push({
					name: "copy" + copied.length,
					pos: position,
					access: access,
					meta: meta,
					kind: FFun({args: [], expr: Context.storeTypedExpr(withArguments(plain ?? body))})
				});
				if (plain != null) {
					original.remove(":nullSafety");
					original.add(":nullSafety", [macro Off], position);
				}
			} catch (failure:haxe.Exception) {
				// A text of several hundred parts is too deep for a macro. It compiled before this check, so it stays unchecked.
				if (failure.message != "Stack overflow") {
					throw failure;
				}
			}
		}
		for (field in owner.statics.get()) {
			add(field.expr(), [AStatic], nullSafety(field.meta), field.pos, replaceable(field));
		}
		add(owner.init, [AStatic], [], owner.pos);
		// Not static: these use `this`, which Haxe refuses in a static function.
		for (field in owner.fields.get()) {
			add(field.expr(), [], nullSafety(field.meta), field.pos, replaceable(field));
		}
		if (owner.constructor != null) {
			final constructor = owner.constructor.get();
			add(constructor.expr(), [], nullSafety(constructor.meta), constructor.pos);
		}
		return copied;
	}

	/**
		The metadata of a method, which its copy can stand in for. Not that of
		a constructor or a variable: Haxe also checks that the one sets every
		field, and that the initial value of the other has the field's type.
	**/
	static function replaceable(field:ClassField):Null<MetaAccess> {
		return field.kind.match(FMethod(_)) ? field.meta : null;
	}

	/**
		`method` with the code that Haxe inlined from libraries as Haxe's check
		follows it, or null when it has none that matters for a null:

		- `items.map(f)` is a block that starts with `var _this = items`. The
		  check accepts a null field there, and then says nothing about
		  `_this.length`. Here the block starts with `items.length`, also for a
		  local, whose error Haxe gives twice and over the whole call.
		- `state.value` is `state.first` with type conversions around the field
		  and the local, and the check follows only a plain `state.first`.
		- `state.set(next)` is `state.second(next)`, whose argument is a value or
		  a function, `EitherType<Null<Int>, ...>`. The check does not see that
		  it takes null. When `next` is a call, it is a local of the library's
		  code first; it is reported at the call.
	**/
	static function shown(method:TypedExpr):Null<TypedExpr> {
		final file = Context.getPosInfos(method.pos).file;
		final written:Map<Int, Position> = [];
		var changed = false;
		function show(expression:TypedExpr):TypedExpr {
			function same(plain:TypedExprDef, ?type:Type):TypedExpr {
				return {expr: plain, t: type ?? expression.t, pos: expression.pos};
			}
			return switch expression.expr {
				case TCast(inner, null) if (isPath(inner) && keepsNulls(inner.t, expression.t)):
					changed = changed || isNullable(expression.t);
					show(inner);
				case TBlock(lines) if (startsWithNullReceiver(lines, expression.pos)):
					changed = true;
					same(TBlock([
						for (index => line in lines)
							switch line.expr {
								case TVar(receiver, value) if (index == 0 && value != null):
									same(TVar(receiver, lengthOf(show(value))));
								case _:
									show(line);
							}
					]));
				case TBlock(lines) if (nullableLocal(lines, expression.pos) != null):
					changed = true;
					final list = nullableLocal(lines, expression.pos);
					same(TBlock([lengthOf(list)].concat([for (line in lines) show(withoutReceiver(line, list.pos))])));
				case TVar(local, value) if (value != null && !isIn(file, expression.pos) && isIn(file, value.pos)):
					written[local.id] = value.pos;
					changed = changed || mayBeNull(value);
					{expr: expression.map(show).expr, t: expression.t, pos: value.pos};
				case TLocal(local) if (written.exists(local.id) && !isIn(file, expression.pos)):
					{expr: expression.expr, t: expression.t, pos: written[local.id]};
				case TCall(target, values):
					final called = show(target);
					final type = switch Context.follow(called.t) {
						case TFun(arguments, result) if (arguments.exists(argument -> takesNull(argument.t))):
							changed = true;
							TFun([
								for (argument in arguments)
									takesNull(argument.t) ? {name: argument.name, opt: argument.opt, t: nullOf(argument.t)} : argument
							], result);
						case _: called.t;
					};
					same(TCall({expr: called.expr, t: type, pos: called.pos}, values.map(show)));
				case _:
					expression.map(show);
			}
		}
		final plain = show(method);
		return changed ? plain : null;
	}

	/** Whether `block` is a method that Haxe inlined, on a value that may be null: its first line, at the same place, is `var _this = value`. */
	static function startsWithNullReceiver(lines:Array<TypedExpr>, block:Position):Bool {
		return lines.length > 0 && switch lines[0].expr {
			case TVar({name: "_this"}, value): value != null && samePlace(lines[0].pos, block) && mayBeNull(value);
			case _: false;
		}}

	/**
		The local that a method which Haxe inlined, or a loop, reads in
		`lines`, when it may be null. Haxe makes no `_this` for a local, and
		reports each `local.length` and `local[i]` of the library's code over
		the whole call.
	**/
	static function nullableLocal(lines:Array<TypedExpr>, block:Position):Null<TypedExpr> {
		if (lines.length == 0 || !lines[0].expr.match(TVar(_, _)) || !samePlace(lines[0].pos, block)) {
			return null;
		}
		var found:Null<TypedExpr> = null;
		function look(expression:TypedExpr):Void {
			switch expression.expr {
				case _ if (found != null):
				case TField(value = {expr: TLocal(local)}, _) | TArray(value = {expr: TLocal(local)}, _)
					if (isNullable(local.t) && samePlace(expression.pos, block) && !samePlace(value.pos, block)):
					found = value;
				case _:
					expression.iter(look);
			}
		}
		lines.iter(look);
		return found;
	}

	/** `line` with an empty list for the local written at `place`, which `lengthOf` checks once. */
	static function withoutReceiver(line:TypedExpr, place:Position):TypedExpr {
		return switch line.expr {
			case TLocal(_) if (samePlace(line.pos, place)): {expr: TArrayDecl([]), t: Context.follow(line.t), pos: line.pos};
			case _: line.map(inner -> withoutReceiver(inner, place));
		}
	}

	static function lengthOf(list:TypedExpr):TypedExpr {
		return {expr: TField(list, FDynamic("length")), t: Context.getType("Int"), pos: list.pos};
	}

	/** A local, `this`, or a field of one, whatever type conversions are around them. */
	static function isPath(value:TypedExpr):Bool {
		return switch value.expr {
			case TLocal(_) | TConst(TThis): true;
			case TField(inner, _) | TCast(inner, null): isPath(inner);
			case _: false;
		}
	}

	/**
		Whether a type conversion gives the same type, or the one below an
		abstract, so that leaving it out hides no null: not
		`Null<String>` as `String`, or `Array<Null<String>>` as `Array<String>`.
	**/
	static function keepsNulls(from:Type, to:Type):Bool {
		return isNullable(from) == isNullable(to) && (from.toString() == to.toString() || switch Context.follow(from) {
			case TAbstract(_.get() => over, given) if (!over.meta.has(":coreType")):
				over.type.applyTypeParameters(over.params, given).toString() == to.toString();
			case _: false;
		});
	}

	static function isIn(file:String, position:Position):Bool {
		return Context.getPosInfos(position).file == file;
	}

	/** An `EitherType` with a type that can be null, which Haxe's check does not count as one. */
	static function takesNull(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {pack: ["haxe", "extern"], name: "EitherType"}, sides): sides.exists(isNullable);
			case _: false;
		}
	}

	static function nullOf(type:Type):Type {
		return switch Context.getType("Null") {
			case TAbstract(reference, _): TAbstract(reference, [type]);
			case _: type;
		}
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
		final addToText = Context.typeExpr(macro @:pos(value.pos) wordpresshx._internal.NullCopies.addToText);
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
final class NullCopies {
	public static function addToText(value:String):String {
		return value;
	}
}
#end
