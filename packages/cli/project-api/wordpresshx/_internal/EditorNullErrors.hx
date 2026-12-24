package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import sys.io.File;

using Lambda;
using haxe.macro.ExprTools;
using haxe.macro.TypedExprTools;

/** An error of Haxe's null safety check, as Haxe gives it to a macro. */
private typedef NullError = {
	final msg:String;
	final pos:Position;
}

/** The place of an expression that Haxe typed, in characters from the start of the file, and whether it is `null`. */
private typedef Typed = {
	final min:Int;
	final max:Int;
	final isNull:Bool;
}

/**
	Shows the errors of Haxe's null safety check in the author's editor.

	Haxe 4.3.7 runs that check for an editor's diagnostics request too, but it
	adds the errors to the list of a compile, which that answer does not hold,
	so the editor showed none. `Context.reportError` adds an error to the
	answer. Haxe gives the errors to a macro in place of its own list, so none
	is shown twice.

	A compile stops at an error in the code before it checks for nulls. A
	diagnostics request goes on, and leaves the statement with the error out,
	such as the `return` in `if (title == null) { retrun; }`. The check then
	finds a null in correct code after it. So a function with such an error
	shows no null until the error is gone.

	Haxe 4.3.6 and later have the function that gives a macro these errors. Without it, each diagnostics
	request would end with `Not_found`, and nothing here could catch that.
**/
final class EditorNullErrors {
	/** Show the null errors of the classes of `modules` in the answer to a diagnostics request. */
	@:access(haxe.macro.Context.load)
	public static function show(modules:Map<String, Bool>):Void {
		final owners:Array<ClassType> = [];
		Context.onAfterTyping(types -> {
			for (type in types) {
				switch type {
					case TClassDecl(_.get() => owner) if (modules.exists(owner.module)):
						owners.push(owner);
					case _:
				}
			}
		});
		// Haxe's macro API has this function without a method in `Context`. Its result has no type, so it gets the one that
		// Haxe 4.3.7 gives it here: "on_null_safety_report" in src/macro/macroApi.ml.
		final onNullSafetyReport:(report:(errors:Array<NullError>) -> Void) -> Void = Context.load("on_null_safety_report", 1);
		onNullSafetyReport(errors -> {
			// Haxe gives the last error first.
			errors.reverse();
			final shown:Map<String, Bool> = [];
			final broken:Map<String, Bool> = [];
			for (error in errors) {
				final fix = NullFix.of(StringTools.replace(error.msg, "Null safety: ", ""));
				// Haxe finds two errors in a loop over a list that can be null, at one place and with one fix. The first says it.
				final key = Std.string(Context.getPosInfos(error.pos)) + fix;
				if (!shown.exists(key) && !isInBrokenCode(error.pos, owners, broken)) {
					shown[key] = true;
					Context.reportError(error.msg + " Fix: " + fix, error.pos);
				}
			}
		});
	}

	/**
		Whether Haxe left out or replaced a part of the function or the initial value around `position`. `known` keeps the
		answer for each field, because a function can have many errors.
	**/
	static function isInBrokenCode(position:Position, owners:Array<ClassType>, known:Map<String, Bool>):Bool {
		function isKnownBroken(field:ClassField):Bool {
			final key = Std.string(Context.getPosInfos(field.pos)) + field.name;
			final before = known[key];
			if (before != null) {
				return before;
			}
			final broken = isBroken(field);
			known[key] = broken;
			return broken;
		}
		for (owner in owners) {
			// Haxe makes the constructor of a `@:structInit` class, at the place of the class.
			final constructor = owner.constructor == null
				|| contains(owner.constructor.get().pos, owner.pos) ? [] : [owner.constructor.get()];
			for (field in owner.statics.get().concat(owner.fields.get()).concat(constructor)) {
				if (contains(field.pos, position)) {
					// The constructor can be what gives a variable its value.
					return isKnownBroken(field) || field.kind.match(FVar(_, _)) && constructor.exists(isKnownBroken);
				}
			}
		}
		return false;
	}

	/**
		Whether Haxe left out or replaced a part of the source of `field`,
		because of an error there. After an error, Haxe goes on

		- without the statement;
		- with a null in place of the value of a `return` or `throw`, of a `new`, or of a macro's call;
		- with a name or a field that it does not know.

		The source also does not parse when the editor sent code that is not saved
		yet, whose places are others: then the function shows no null either.
	**/
	static function isBroken(field:ClassField):Bool {
		final body = switch field.expr() {
			case null: return false;
			case {expr: TFunction(typed)}: typed.expr;
			case value: value;
		}
		final file = Context.getPosInfos(body.pos).file;
		final typed:Array<Typed> = [];
		var broken = false;
		function read(expression:TypedExpr):Void {
			final place = Context.getPosInfos(expression.pos);
			if (place.file == file) {
				typed.push({min: place.min, max: place.max, isNull: expression.expr.match(TConst(TNull))});
			}
			switch expression.expr {
				case TIdent(name) if (name != "`trace"):
					broken = true;
				case TField(of, FDynamic(_)) if (!Context.follow(of.t).match(TDynamic(_))):
					broken = true;
				case TReturn({expr: TConst(TNull), pos: at}) | TThrow({expr: TConst(TNull), pos: at}) if (contains(at, expression.pos)):
					broken = true;
				case _:
			}
			expression.iter(read);
		}
		read(body);
		typed.sort((left, right) -> left.min - right.min);
		function within(written:Expr):Array<Typed> {
			final place = Context.getPosInfos(written.pos);
			// The first part that starts in `written`; a long function has too many parts to read them all for each statement.
			var first = 0;
			var end = typed.length;
			while (first < end) {
				final middle = (first + end) >> 1;
				if (typed[middle].min < place.min) {
					first = middle + 1;
				} else {
					end = middle;
				}
			}
			final parts:Array<Typed> = [];
			while (first < typed.length && typed[first].min <= place.max) {
				if (typed[first].max <= place.max) {
					parts.push(typed[first]);
				}
				first++;
			}
			return parts;
		}
		function compare(written:Expr):Void {
			switch written.expr {
				case EBlock(statements):
					broken = broken || statements.exists(statement -> within(statement).length == 0);
				case ENew(_, _):
					// Haxe can give the null the place of the code around it, so nothing at all is in the `new`.
					broken = broken || within(written).foreach(part -> part.isNull);
				case ECall(_, _) | EMeta({name: ":markup"}, _):
					final parts = within(written);
					broken = broken || parts.length > 0 && parts.foreach(part -> part.isNull);
				case _:
			}
			written.iter(compare);
		}
		try {
			compare(source(body.pos));
		} catch (_:haxe.Exception) {
			return true;
		}
		return broken;
	}

	/** The code at `position` as written, with the places that Haxe gives the typed code. */
	static function source(position:Position):Expr {
		final place = Context.getPosInfos(position);
		// Haxe counts characters, not bytes, as a macro's `String` does: `é` and an emoji are one each.
		return Context.parseInlineString(File.getContent(place.file).substr(place.min, place.max - place.min), position);
	}

	static function contains(outer:Position, inner:Position):Bool {
		final around = Context.getPosInfos(outer);
		final place = Context.getPosInfos(inner);
		return around.file == place.file && around.min <= place.min && place.max <= around.max;
	}
}
#end
