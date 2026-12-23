package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Type;
import reflaxe.php.compiler.PhpHaxeTypes.PhpHaxeType;
import reflaxe.php.compiler.PhpRuntimeLibrary.PhpLibraryFunction;
import reflaxe.php.ir.PhpExpr;

/** A call of a function of Haxe's standard library. For a method, `subject` is the text or list it is called on. **/
private typedef StandardCall = {
	/** Such as `String.substr` or `StringTools.trim`. **/
	final name:String;

	final subject:Null<TypedExpr>;
	final arguments:Array<TypedExpr>;
}
#end

/**
	Lowers calls of Haxe's standard library: the functions of `String`,
	`StringTools`, `Array`, `Std` and `Math` that ordinary code uses.

	Each becomes the PHP function with the same meaning, where there is one.
	Where PHP differs for some values, such as an index before the start of a
	text, the plain function is used only when those values cannot occur, and
	otherwise a function of the runtime (PhpRuntimeLibrary.libraryRuntime),
	which holds only the ones the program calls. A form with no sound PHP is an error
	that says what to write.

	Haxe counts text in Unicode characters, as PHP's `mb_` functions do.

	Haxe evaluates the text or list first and then the arguments in order. A
	PHP function that takes them in another order is used only when at most
	one of them runs code of the program (see `requireOneRunsCode`).

	PhpTypedAstLowerer asks here first for each call that gives a value, by
	the type of the value; null means that the call is not one of these.
**/
@:access(reflaxe.php.compiler.PhpTypedAstLowerer)
class PhpStandardLibrary {
	#if macro
	/** What compiles, for the error about anything else. **/
	static final COMPILED:Map<String, String> = [
		"String" => "length, toUpperCase, toLowerCase, charAt, indexOf, substr, substring and split",
		"StringTools" => "contains, startsWith, endsWith, trim, ltrim, rtrim, replace and lpad",
		"Array" => "length, push, copy, join, contains, indexOf, concat, slice, map, filter, reverse and sort",
		"Std" => "string of an Int, int of a division or of Math.max and Math.min, and parseInt with ??",
		"Math" => "floor, ceil and round of a division, and max and min inside Std.int"
	];

	static inline final UTF8 = "UTF-8";

	final lowerer:PhpTypedAstLowerer;

	public function new(lowerer:PhpTypedAstLowerer) {
		this.lowerer = lowerer;
	}

	public function text(call:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(call);
		if (standard == null) {
			return null;
		}
		return switch [standard.name, standard.subject, standard.arguments] {
			// The simple case mapping changes one letter to one letter, as Haxe does; PHP's usual one makes SS of ß.
			case ["String.toUpperCase", subject, []]:
				PhpFunctionCall("\\mb_convert_case", [string(subject), PhpConst("MB_CASE_UPPER_SIMPLE"), PhpString(UTF8)]);
			case ["String.toLowerCase", subject, []]:
				PhpFunctionCall("\\mb_convert_case", [string(subject), PhpConst("MB_CASE_LOWER_SIMPLE"), PhpString(UTF8)]);
			case ["String.charAt", subject, [index]]:
				// PHP counts a negative position from the end, and Haxe has no character there.
				isFromZero(index) ? part([string(subject), int(index), PhpInt(1)]) : runtime(CharAt, [string(subject), int(index)], call);
			case ["String.substr", subject, [position]]: part([string(subject), int(position)]);
			case ["String.substr", subject, [position, length]]: isNull(length) ? part([string(subject), int(position)]) : part([string(subject), int(position), int(length)]);
			case ["String.substring", subject, [start]]: tail(call, subject, start);
			case ["String.substring", subject, [start, end]]: isNull(end) ? tail(call, subject, start) : between(call, subject, start, end);
			case ["StringTools.trim", _, [value]]: trimmed("\\trim", value);
			case ["StringTools.ltrim", _, [value]]: trimmed("\\ltrim", value);
			case ["StringTools.rtrim", _, [value]]: trimmed("\\rtrim", value);
			case ["StringTools.replace", _, [value, from, to]]:
				requireOneRunsCode([value, from, to]);
				// Haxe takes a text without characters for a place between each two characters.
				isTextInCode(from) ? PhpFunctionCall("\\str_replace",
					[string(from), string(to), string(value)]) : PhpFunctionCall("\\implode", [string(to), runtime(Split, [string(value), string(from)], call)]);
			case ["StringTools.lpad", _, [value, padding, length]]: // PHP counts bytes and cuts a longer padding, which is the same for digits and one ASCII character.
				isNumberText(value)
				&& isAsciiCharacter(padding) ? PhpFunctionCall("\\str_pad",
					[string(value), int(length), string(padding), PhpConst("STR_PAD_LEFT")]) : runtime(Lpad, [string(value), string(padding), int(length)], call);
			case _: null;
		}
	}

	public function number(call:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(call);
		if (standard == null) {
			return null;
		}
		return switch [standard.name, standard.subject, standard.arguments] {
			case ["String.indexOf", subject, [part]]: runtime(IndexOf, [string(subject), string(part)], call);
			case ["Array.indexOf", subject, [value]]:
				requireOneRunsCode([subject, value]);
				runtime(ListIndexOf, [list(subject), element(subject, value)], call);
			case ["String.indexOf", _, _]:
				refuse(fromStart("text.substr(3).indexOf(\"-\")"), call);
			case ["Array.indexOf", _, _]:
				refuse(fromStart("names.slice(3).indexOf(name)"), call);
			case ["Std.parseInt", _, _]:
				refuse("reflaxe.php needs an Int here, and Std.parseInt gives null for a text without a number; say what counts then, such as Std.parseInt(text) ?? 0",
					call);
			case ["Std.int", _, [value]]: larger(value);
			case ["Math.floor", _, [value]]: rounded("\\floor", value, false, call);
			case ["Math.ceil", _, [value]]: rounded("\\ceil", value, false, call);
			// Haxe rounds a half up, also a negative one. PHP's round() rounds it away from zero.
			case ["Math.round", _, [value]]: rounded("\\floor", value, true, call);
			case _: null;
		}
	}

	public function bool(call:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(call);
		if (standard == null) {
			return null;
		}
		return switch [standard.name, standard.subject, standard.arguments] {
			case ["Array.contains", subject, [value]]: inList(subject, value);
			case ["StringTools.startsWith", _, [value, start]]:
				if (!requireRepeatable(start, "startsWith")) {
					return PhpBool(false);
				}
				PhpTypedAstLowerer.equality("===", PhpFunctionCall("\\strncmp", [string(value), string(start), bytes(start)]), PhpInt(0));
			case ["StringTools.endsWith", _, [value, end]]:
				if (!requireRepeatable(end, "endsWith")) {
					return PhpBool(false);
				}
				final same = PhpTypedAstLowerer.equality("===", PhpFunctionCall("\\substr", [string(value), fromEnd(end)]), string(end));
				isTextInCode(end) ? same : emptyOr(end, value, same);
			case _: null;
		}
	}

	/**
		`text.indexOf(part) != -1` and the like, which only ask whether
		something is there. StringTools.contains is written so, too: Haxe
		inlines it. Null for any other comparison.
	**/
	public function isThere(comparison:TypedExpr):Null<PhpExpr> {
		final asked = switch (comparison.expr) {
			case TBinop(operation, found, limit): switch [operation, PhpTypedAstLowerer.constantIntValue(limit)] {
					case [OpNotEq | OpGt, -1] | [OpGte, 0]: {found: found, there: true};
					case [OpEq | OpLte, -1] | [OpLt, 0]: {found: found, there: false};
					case _: null;
				}
			case _: null;
		}
		final standard = asked == null ? null : standardCall(asked.found);
		if (asked == null || standard == null) {
			return null;
		}
		final there = switch [standard.name, standard.subject, standard.arguments] {
			case ["Array.indexOf", subject, [value]]: return asked.there ? inList(subject, value) : PhpNot(inList(subject, value));
			case ["String.indexOf", subject, [part]] if (isTextInCode(part) || (isRepeatable(part) && !lowerer.runsProgramCode(subject))):
				final found = PhpFunctionCall("\\strpos", [string(subject), string(part)]);
				final compared = PhpTypedAstLowerer.equality(asked.there ? "!==" : "===", PhpBool(false), found);
				if (isTextInCode(part)) {
					return compared;
				}
				// PHP 7.4 refuses to look for a text without characters, which every text contains.
				final isEmpty = PhpTypedAstLowerer.equality(asked.there ? "===" : "!==", string(part), PhpString(""));
				PhpParenthesized(PhpBinop(asked.there ? "||" : "&&", isEmpty, compared));
			case _: null;
		}
		return there;
	}

	/** A list that a call makes. Each of them is a new one (see PhpListSharing.makesList). **/
	public function madeList(call:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(call);
		if (standard == null) {
			return null;
		}
		return switch [standard.name, standard.subject, standard.arguments] {
			case ["String.split", subject, [separator]] if (isTextInCode(separator)):
				PhpFunctionCall("\\explode", [string(separator), string(subject)]);
			case ["String.split", subject, [separator]]: runtime(Split, [string(subject), string(separator)], call);
			case ["Array.concat", subject, [more]]: PhpFunctionCall("\\array_merge", [list(subject), lowerer.lowerListValue(more, subject.t)]);
			case ["Array.slice", subject, [start]]: PhpFunctionCall("\\array_slice", [list(subject), int(start)]);
			case ["Array.slice", subject, [start, end]]:
				if (isNull(end)) {
					return PhpFunctionCall("\\array_slice", [list(subject), int(start)]);
				}
				final from = PhpTypedAstLowerer.constantIntValue(start);
				final to = PhpTypedAstLowerer.constantIntValue(end);
				// PHP takes a length, or a place before the end when it is negative.
				if (from == 0 || (from != null && to != null && to < 0)) {
					PhpFunctionCall("\\array_slice", [list(subject), int(start), int(end)]);
				} else if (from != null && to != null && from > 0) {
					PhpFunctionCall("\\array_slice", [list(subject), int(start), PhpInt(to > from ? to - from : 0)]);
				} else {
					runtime(ListSlice, [list(subject), int(start), int(end)], call);
				}
			case _: null;
		}
	}

	/** `Std.parseInt(text)` as a value that may be null, for `??`. **/
	public function parsedInt(call:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(call);
		return standard != null
			&& standard.name == "Std.parseInt"
			&& standard.arguments.length == 1 ? runtime(ParseInt, [string(standard.arguments[0])], call) : null;
	}

	/** Refuses a call of the standard library that nothing here lowers, and names the functions that compile. **/
	public function refuseOther(call:TypedExpr):Void {
		final standard = standardCall(call);
		if (standard == null) {
			return;
		}
		final owner = standard.name.split(".")[0];
		if (COMPILED.exists(owner)) {
			Context.error("reflaxe.php does not compile this use of " + standard.name + "; of " + owner + " it compiles " + COMPILED.get(owner), call.pos);
		}
	}

	/** `value.sort(...)`, `ArraySort.sort(value, ...)` or `value.reverse()`: the function's name and its arguments. Null for any other call. **/
	public static function reorders(call:TypedExpr):Null<{name:String, list:TypedExpr, arguments:Array<TypedExpr>}> {
		final standard = standardCall(call);
		return standard == null ? null : switch [standard.name, standard.subject, standard.arguments] {
			case ["Array.sort" | "Array.reverse", subject, arguments] if (subject != null): {name: standard.name, list: subject, arguments: arguments};
			case ["ArraySort.sort", _, [sorted, compare]]: {name: standard.name, list: sorted, arguments: [compare]};
			case _: null;
		}
	}

	static function standardCall(call:TypedExpr):Null<StandardCall> {
		return switch (call.expr) {
			case TMeta(_, inner) | TParenthesis(inner): standardCall(inner);
			case TCall({expr: TField(subject, FInstance(_.get() => {pack: [], name: owner}, _, fieldRef))}, arguments)
				if (owner == "String" || owner == "Array"): {
					name: owner + "." + fieldRef.get().name,
					subject: subject,
					arguments: arguments
				};
			case TCall({expr: TField(_, FStatic(_.get() => {pack: pack, name: owner}, fieldRef))}, arguments)
				if ((pack.length == 0 && ["String", "StringTools", "Std", "Math"].contains(owner))
					|| (pack.join(".") == "haxe.ds" && owner == "ArraySort")): {
					name: owner + "." + fieldRef.get().name,
					subject: null,
					arguments: arguments
				};
			case _: null;
		}
	}

	/** `mb_substr`, which counts a negative position or length as Haxe's substr does. **/
	function part(arguments:Array<PhpExpr>):PhpExpr {
		return PhpFunctionCall("\\mb_substr", arguments.concat(arguments.length == 2 ? [PhpNull, PhpString(UTF8)] : [PhpString(UTF8)]));
	}

	/** `text.substring(start)`: a start before the text counts as 0. **/
	function tail(call:TypedExpr, value:Null<TypedExpr>, start:TypedExpr):PhpExpr {
		return part([string(value), fromZero(start)]);
	}

	/** `text.substring(start, end)`, which exchanges the two when the end comes first. **/
	function between(call:TypedExpr, value:Null<TypedExpr>, start:TypedExpr, end:TypedExpr):PhpExpr {
		final from = PhpTypedAstLowerer.constantIntValue(start);
		final to = PhpTypedAstLowerer.constantIntValue(end);
		if (from == 0) {
			return part([string(value), PhpInt(0), fromZero(end)]);
		}
		if (from != null && to != null && from >= 0 && to >= from) {
			return part([string(value), PhpInt(from), PhpInt(to - from)]);
		}
		return runtime(Substring, [string(value), int(start), int(end)], call);
	}

	/** An Int, or 0 for one below 0. **/
	function fromZero(value:TypedExpr):PhpExpr {
		return isFromZero(value) ? int(value) : PhpFunctionCall("\\max", [PhpInt(0), int(value)]);
	}

	/** Haxe removes these six characters. PHP's own list has the character 0 and not the form feed. **/
	function trimmed(name:String, value:TypedExpr):PhpExpr {
		return PhpFunctionCall(name, [string(value), PhpString(" \n\r\t\x0b\x0c")]);
	}

	function inList(values:Null<TypedExpr>, value:TypedExpr):PhpExpr {
		requireOneRunsCode([values, value]);
		return PhpFunctionCall("\\in_array", [element(values, value), list(values), PhpBool(true)]);
	}

	/** A value to look for in a list of String or Int. Haxe looks for the same object in a list of records, and PHP for an equal one. **/
	function element(values:Null<TypedExpr>, value:TypedExpr):PhpExpr {
		final type = values == null ? null : PhpHaxeTypes.listElement(values.t);
		return switch (type == null ? HaxeOtherType : PhpHaxeTypes.classify(type)) {
			case HaxeString: string(value);
			case HaxeInt: int(value);
			case _:
				refuse("reflaxe.php looks for a value only in a list of String or Int; look for a field of a record in a loop, such as for (card in cards) if (card.id == id) return true;",
					value);
		}
	}

	/** `Std.int(Math.max(first, second))`: the numbers are all Int, so the result is one, too. **/
	function larger(value:TypedExpr):Null<PhpExpr> {
		final standard = standardCall(value);
		return standard == null ? null : switch [standard.name, standard.arguments] {
			case ["Math.max" | "Math.min", [first, second]]:
				PhpFunctionCall(standard.name == "Math.max" ? "\\max" : "\\min", [
					for (one in [first, second]) {
						final nested = larger(one);
						if (nested != null) {
							nested;
						} else if (PhpTypedAstLowerer.isExactIntValue(one)) {
							int(one);
						} else {
							refuse("reflaxe.php supports Math.max and Math.min only for Int values, inside Std.int", one);
						}
					}
				]);
			case _: null;
		}
	}

	/** `Math.floor(first / second)` and the like, for Int operands and a divisor that is surely not 0. **/
	function rounded(name:String, value:TypedExpr, halfUp:Bool, call:TypedExpr):Null<PhpExpr> {
		final constant = constantFloat(value);
		if (constant != null) {
			// Haxe's targets differ at the smallest Int.
			final whole = name == "\\ceil" ? Math.fceil(constant) : Math.ffloor(halfUp ? constant + 0.5 : constant);
			return whole > -2147483648.0 && whole <= 2147483647.0 ? PhpInt(Std.int(whole)) : null;
		}
		final operands = PhpTypedAstLowerer.intDivisionOperands(value);
		if (operands == null
			|| !PhpTypedAstLowerer.isExactIntValue(operands.left)
			|| !PhpTypedAstLowerer.isExactIntValue(operands.right)) {
			return null;
		}
		final divisor = PhpTypedAstLowerer.constantIntValue(operands.right);
		final least = lowerer.bounds.atLeast(operands.right);
		// The smallest Int divided by -1 is not an Int.
		if (!(least != null && least >= 1) && !(divisor != null && divisor < -1)) {
			return refuse(PhpTypedAstLowerer.UNPROVEN_DIVISOR, call);
		}
		final quotient = PhpBinop("/", int(operands.left), int(operands.right));
		return PhpCastInt(PhpFunctionCall(name, [halfUp ? PhpBinop("+", quotient, PhpFloat(0.5)) : quotient]));
	}

	/**
		A number with a point in it. Haxe works out a division of two numbers
		in the code, such as `-1 / 2`, when it inlines `map` or `filter`.

		Haxe keeps the text of such a number, and parseFloat stops at the first
		character it does not know, without an error. So this reads only digits
		with a point and an exponent, after the `_` between digits is removed
		and `.5` and `5.` have a digit on each side; any other text is refused.
	**/
	static function constantFloat(value:TypedExpr):Null<Float> {
		return switch (PhpTypedAstLowerer.withoutParentheses(value).expr) {
			case TConst(TFloat(written)):
				final digits = StringTools.replace(written, "_", "");
				final parts = ~/^(-?)([0-9]*)(\.([0-9]*))?([eE][+-]?[0-9]+)?$/;
				if (!parts.match(digits) || (parts.matched(2) + (parts.matched(4) ?? "")) == "") {
					return null;
				}
				Std.parseFloat(parts.matched(1) + "0" + parts.matched(2) + "." + (parts.matched(4) ?? "") + "0" + (parts.matched(5) ?? ""));
			case _: null;
		}
	}

	static function fromStart(search:String):String {
		return "reflaxe.php supports indexOf only from the start; search in the rest, and add its start to a place that is found, such as final found = "
			+ search
			+ "; final place = found == -1 ? -1 : found + 3;";
	}

	/** Whether a number surely is 0 or more. **/
	function isFromZero(value:TypedExpr):Bool {
		final least = lowerer.bounds.atLeast(value);
		return least != null && least >= 0;
	}

	/** `'' === $end || ...`, for a text that every text starts and ends with. It reads `value` only sometimes. **/
	function emptyOr(end:TypedExpr, value:TypedExpr, otherwise:PhpExpr):PhpExpr {
		if (lowerer.runsProgramCode(value)) {
			refuse("reflaxe.php needs this text in a local first, such as final name = ...; StringTools.endsWith(name, end)", value);
		}
		return PhpParenthesized(PhpBinop("||", PhpTypedAstLowerer.equality("===", string(end), PhpString("")), otherwise));
	}

	/** Where a text of the length of `end` starts, as PHP's substr counts from the end. **/
	function fromEnd(end:TypedExpr):PhpExpr {
		return switch (bytes(end)) {
			case PhpInt(count): PhpInt(-count);
			case count: PhpNegate(count);
		}
	}

	/** The number of bytes, as PHP's text functions without `mb_` count. **/
	function bytes(value:TypedExpr):PhpExpr {
		final constant = textInCode(value);
		return constant == null ? PhpFunctionCall("\\strlen", [string(value)]) : PhpInt(haxe.io.Bytes.ofString(constant).length);
	}

	/** Refuses a value that PHP reads twice, unless reading it again changes nothing. **/
	function requireRepeatable(value:TypedExpr, name:String):Bool {
		final repeatable = isRepeatable(value);
		if (!repeatable) {
			refuse("reflaxe.php supports StringTools."
				+ name
				+ " only with a text in the code, a local or a field of a record to look for; give the value to a local first",
				value);
		}
		return repeatable;
	}

	static function isRepeatable(value:TypedExpr):Bool {
		return switch (PhpTypedAstLowerer.withoutParentheses(value).expr) {
			case TConst(_) | TLocal(_): true;
			case _: PhpTypedAstLowerer.recordRead(value) != null;
		}
	}

	/** Refuses values that PHP evaluates in another order when more than one of them runs code of the program, which can show the order. **/
	function requireOneRunsCode(values:Array<Null<TypedExpr>>):Void {
		final running = values.filter(value -> value != null && lowerer.runsProgramCode(value));
		if (running.length > 1) {
			refuse("reflaxe.php evaluates these values in another order than Haxe, which their method calls could show; give this one to a local first",
				running[0]);
		}
	}

	/** Whether a value is a text written in the code, with at least one character. **/
	static function isTextInCode(value:TypedExpr):Bool {
		final constant = textInCode(value);
		return constant != null && constant != "";
	}

	static function textInCode(value:TypedExpr):Null<String> {
		return switch (PhpTypedAstLowerer.withoutParentheses(value).expr) {
			case TConst(TString(constant)): constant;
			case _: null;
		}
	}

	static function isAsciiCharacter(value:TypedExpr):Bool {
		final constant = textInCode(value);
		return constant != null && ~/^[ -~]$/.match(constant);
	}

	/** `Std.string(count)`. **/
	static function isNumberText(value:TypedExpr):Bool {
		final standard = standardCall(value);
		return standard != null && standard.name == "Std.string";
	}

	static function isNull(value:TypedExpr):Bool {
		return value.expr.match(TConst(TNull));
	}

	function runtime(name:PhpLibraryFunction, arguments:Array<PhpExpr>, call:TypedExpr):PhpExpr {
		return lowerer.libraryCall(name, arguments, call.pos);
	}

	function string(value:Null<TypedExpr>):PhpExpr {
		return value == null ? PhpString("") : lowerer.lowerStringValue(value);
	}

	function int(value:TypedExpr):PhpExpr {
		return lowerer.lowerIntValue(value);
	}

	function list(value:Null<TypedExpr>):PhpExpr {
		return value == null ? PhpNull : lowerer.lowerListValue(value, value.t);
	}

	function refuse(message:String, value:TypedExpr):PhpExpr {
		Context.error(message, value.pos);
		return PhpNull;
	}
	#end
}
