package reflaxe.php.compiler;

import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;

/** A function of the library runtime, by the name of its PHP method. **/
enum abstract PhpLibraryFunction(String) to String {
	final CharAt = "charAt";
	final IndexOf = "indexOf";
	final ListIndexOf = "listIndexOf";
	final ListSlice = "listSlice";
	final Lpad = "lpad";
	final ParseInt = "parseInt";
	final ShiftLeft = "shiftLeft";
	final ShiftRight = "shiftRight";
	final ShiftRightUnsigned = "shiftRightUnsigned";
	final Sort = "sort";
	final Split = "split";
	final Substring = "substring";
}

/** Compiler-owned runtime declarations required by admitted ordinary-Haxe operations. **/
class PhpRuntimeLibrary {
	public static inline final STRING_IDENTITY = "runtime:string";
	public static inline final STRING_PATH = "runtime/ReflaxePhpStringRuntime.php";
	public static inline final STRING_CLASS = "ReflaxePhpStringRuntime";
	public static inline final INT32_IDENTITY = "runtime:int32";
	public static inline final INT32_PATH = "runtime/ReflaxePhpInt32Runtime.php";
	public static inline final INT32_CLASS = "ReflaxePhpInt32Runtime";
	public static inline final LIBRARY_IDENTITY = "runtime:library";
	public static inline final LIBRARY_PATH = "runtime/ReflaxePhpLibraryRuntime.php";
	public static inline final LIBRARY_CLASS = "ReflaxePhpLibraryRuntime";

	public static function stringRuntime(source:PhpSourceRange):PhpClass {
		if (source == null || !source.isExact) {
			throw "reflaxe.php String runtime requires an exact triggering Haxe range";
		}
		return new PhpClass(PhpClassKindClass, PhpIdentifier.named("ReflaxePhpStringRuntime"), source, null, [], [], [
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("length"), [PhpParameter.named(PhpIdentifier.named("value"), PhpStringType)], source,
				PhpIntType, [
					PhpLocal("characters", PhpFunctionCall("\\preg_split", [PhpString("//u"), PhpVar("value"), PhpInt(-1), PhpConst("PREG_SPLIT_NO_EMPTY")])),
					// The constant comes first (a Yoda condition), which strict PHP coding standards require.
					PhpIf(PhpBinop("===", PhpBool(false), PhpVar("characters")), [
						PhpThrow(PhpNew("\\RuntimeException", [PhpString("reflaxe.php String runtime received invalid UTF-8")]))
					]),
					PhpReturn(PhpFunctionCall("\\count", [PhpVar("characters")]))
				], "runtime:string-length")
		], "runtime:string");
	}

	/** Preserve Haxe's signed 32-bit `Int` result on the admitted 64-bit PHP profile. **/
	public static function int32Runtime(source:PhpSourceRange):PhpClass {
		if (source == null || !source.isExact) {
			throw "reflaxe.php Int32 runtime requires an exact triggering Haxe range";
		}
		final platformGuard = platformGuard();
		return new PhpClass(PhpClassKindClass, PhpIdentifier.named("ReflaxePhpInt32Runtime"), source, null, [], [], [
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("add"), [
				PhpParameter.named(PhpIdentifier.named("left"), PhpIntType),
				PhpParameter.named(PhpIdentifier.named("right"), PhpIntType)
			],
				source, PhpIntType, [platformGuard, PhpReturn(wrap32(PhpBinop("+", PhpVar("left"), PhpVar("right"))))], "runtime:int32-add"),
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("subtract"), [
				PhpParameter.named(PhpIdentifier.named("left"), PhpIntType),
				PhpParameter.named(PhpIdentifier.named("right"), PhpIntType)
			],
				source, PhpIntType, [platformGuard, PhpReturn(wrap32(PhpBinop("-", PhpVar("left"), PhpVar("right"))))], "runtime:int32-subtract"),
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("multiply"), [
				PhpParameter.named(PhpIdentifier.named("left"), PhpIntType),
				PhpParameter.named(PhpIdentifier.named("right"), PhpIntType)
			],
				source, PhpIntType, [platformGuard, PhpReturn(wrap32(PhpBinop("*", PhpVar("left"), PhpVar("right"))))], "runtime:int32-multiply"),
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("negate"), [PhpParameter.named(PhpIdentifier.named("value"), PhpIntType)], source,
				PhpIntType, [platformGuard, PhpReturn(wrap32(PhpNegate(PhpVar("value"))))], "runtime:int32-negate"),
			new PhpMethod(PhpPublic, true, false, PhpIdentifier.named("divide"), [
				PhpParameter.named(PhpIdentifier.named("left"), PhpIntType),
				PhpParameter.named(PhpIdentifier.named("right"), PhpIntType)
			], source, PhpIntType, [
				platformGuard,
				PhpReturn(wrap32(PhpFunctionCall("\\intdiv", [PhpVar("left"), PhpVar("right")])))
			], "runtime:int32-divide")
		], "runtime:int32");
	}

	/**
		Functions of Haxe's standard library that no PHP function matches for
		every value. Unlike the other two classes it holds only the functions
		that the program calls, so a program pays for no other.
	**/
	public static function libraryRuntime(source:PhpSourceRange, functions:Array<String>):PhpClass {
		if (source == null || !source.isExact) {
			throw "reflaxe.php library runtime requires an exact triggering Haxe range";
		}
		final all:Array<PhpLibraryFunction> = [
			CharAt,
			IndexOf,
			ListIndexOf,
			ListSlice,
			Lpad,
			ParseInt,
			ShiftLeft,
			ShiftRight,
			ShiftRightUnsigned,
			Sort,
			Split,
			Substring
		];
		return new PhpClass(PhpClassKindClass, PhpIdentifier.named(LIBRARY_CLASS), source, null, [], [], [
			for (name in all)
				if (functions.contains(name)) libraryFunction(name, source)
		], LIBRARY_IDENTITY);
	}

	static function libraryFunction(name:PhpLibraryFunction, source:PhpSourceRange):PhpMethod {
		final text = PhpVar("text");
		final list = PhpVar("list");
		final part = PhpVar("part");
		final value = PhpVar("value");
		final zero = PhpInt(0);
		final utf8 = PhpString("UTF-8");
		final length = (of:PhpExpr) -> PhpFunctionCall("\\mb_strlen", [of, utf8]);
		final when = (condition:PhpExpr, result:PhpExpr) -> PhpIf(condition, [PhpReturn(result)]);
		final shiftCount = PhpParenthesized(PhpBinop("&", PhpVar("count"), PhpInt(31)));
		final shift = [parameter("value", PhpIntType), parameter("count", PhpIntType)];
		final listDoc = PhpDocType.array(PhpDocType.integer(), PhpDocType.mixed());
		final ofList = new PhpDocParameter(PhpIdentifier.named("list"), listDoc, "The list.");
		final method = (parameters:Array<PhpParameter>, returns:PhpType, body:Array<PhpStmt>,
			?documentation:PhpMethodDoc) -> new PhpMethod(PhpPublic, true, false, PhpIdentifier.named(name), parameters, source, returns, body,
				"runtime:library-" + name, documentation);
		return switch (name) {
			case CharAt:
				method([parameter("text", PhpStringType), parameter("index", PhpIntType)], PhpStringType, [
					PhpReturn(PhpTernary(PhpBinop("<", PhpVar("index"), zero), PhpString(""),
						PhpFunctionCall("\\mb_substr", [text, PhpVar("index"), PhpInt(1), utf8])))
				]);
			case IndexOf:
				method([parameter("text", PhpStringType), parameter("part", PhpStringType)], PhpIntType, [
					// PHP 7.4 refuses to look for a text without characters.
					when(PhpBinop("===", PhpString(""), part), zero),
					PhpLocal("bytes", PhpFunctionCall("\\strpos", [text, part])),
					PhpReturn(PhpTernary(PhpBinop("===", PhpBool(false), PhpVar("bytes")), PhpInt(-1),
						length(PhpFunctionCall("\\substr", [text, zero, PhpVar("bytes")]))))
				]);
			case ListIndexOf:
				method([
					parameter("list", PhpArrayType),
					PhpParameter.named(PhpIdentifier.named("value"), null)
				], PhpIntType, [
					PhpLocal("index", PhpFunctionCall("\\array_search", [value, list, PhpBool(true)])),
					PhpReturn(PhpTernary(PhpBinop("===", PhpBool(false), PhpVar("index")), PhpInt(-1), PhpCastInt(PhpVar("index"))))
				], new PhpMethodDoc("Finds a value in a list.", [
					ofList,
					new PhpDocParameter(PhpIdentifier.named("value"), PhpDocType.mixed(), "The value to find.")
					], PhpDocType.integer(), "Its index, or -1."));
			case ListSlice:
				final fromEnd = (place:String) -> PhpIf(PhpBinop("<", PhpVar(place), zero), [
					PhpAssign(PhpVar(place), PhpFunctionCall("\\max", [zero, PhpBinop("+", PhpFunctionCall("\\count", [list]), PhpVar(place))]))
				]);
				method([
					parameter("list", PhpArrayType),
					parameter("start", PhpIntType),
					parameter("end", PhpIntType)
				], PhpArrayType, [
					fromEnd("start"),
					fromEnd("end"),
					PhpReturn(PhpFunctionCall("\\array_slice", [
						list,
						PhpVar("start"),
						PhpFunctionCall("\\max", [zero, PhpBinop("-", PhpVar("end"), PhpVar("start"))])
					]))
				],
					new PhpMethodDoc("Takes the elements between two places.", [ofList], listDoc, "The elements."));
			case Lpad:
				final missing = PhpVar("missing");
				method([
					parameter("text", PhpStringType),
					parameter("padding", PhpStringType),
					parameter("length", PhpIntType)
				], PhpStringType, [
					PhpLocal("missing", PhpBinop("-", PhpVar("length"), length(text))),
					when(PhpBinop("||", PhpBinop("===", PhpString(""), PhpVar("padding")), PhpBinop("<=", missing, zero)), text),
					PhpReturn(PhpBinop(".", PhpFunctionCall("\\str_repeat", [
						PhpVar("padding"),
						PhpCastInt(PhpFunctionCall("\\ceil", [PhpBinop("/", missing, length(PhpVar("padding")))]))
					]), text))
				]);
			case ParseInt:
				final parts = PhpVar("parts");
				final number = PhpVar("number");
				method([parameter("text", PhpStringType)], PhpNullableType(PhpIntType), [
					platformGuard(),
					when(PhpBinop("!==", PhpInt(1), PhpFunctionCall("\\preg_match", [
						PhpString("/^[ \\t\\n\\r\\x0b\\x0c]*([+-]?)(?:0x([0-9a-f]+)|(?!0x)([0-9]+))/i"),
						text,
						parts
					])), PhpNull),
					PhpIf(PhpBinop("===", PhpString(""), PhpArrayRead(parts, PhpInt(2))),
						[
							PhpLocal("number",
								PhpCastInt(PhpBinop(".", PhpArrayRead(parts, PhpInt(1)), PhpNullCoalesce(PhpArrayRead(parts, PhpInt(3)), PhpString(""))))),
							PhpReturn(PhpTernary(PhpBinop("===", wrap32(number), number), number, PhpNull))
						]),
					PhpLocal("digits", PhpFunctionCall("\\ltrim", [PhpArrayRead(parts, PhpInt(2)), PhpString("0")])),
					when(PhpBinop(">", PhpFunctionCall("\\strlen", [PhpVar("digits")]), PhpInt(8)), PhpNull),
					PhpLocal("number", PhpCastInt(PhpFunctionCall("\\hexdec", [PhpVar("digits")]))),
					PhpReturn(wrap32(PhpTernary(PhpBinop("===", PhpString("-"), PhpArrayRead(parts, PhpInt(1))), PhpNegate(number), number)))
				]);
			case ShiftLeft:
				method(shift, PhpIntType, [platformGuard(), PhpReturn(wrap32(PhpBinop("<<", value, shiftCount)))]);
			case ShiftRight:
				method(shift, PhpIntType, [PhpReturn(PhpBinop(">>", value, shiftCount))]);
			case ShiftRightUnsigned:
				// The 32 bits as a number that is not negative.
				final unsigned = PhpBinop("&", value, PhpParenthesized(PhpBinop("-", PhpParenthesized(PhpBinop("<<", PhpInt(1), PhpInt(32))), PhpInt(1))));
				method(shift, PhpIntType, [
					platformGuard(),
					PhpReturn(wrap32(PhpBinop(">>", PhpParenthesized(unsigned), shiftCount)))
				]);
			case Sort:
				final left = PhpVar("left");
				final right = PhpVar("right");
				final order = PhpVar("order");
				final elementAt = (position:PhpExpr) -> PhpArrayRead(list, position);
				method([parameter("list", PhpArrayType), parameter("compare", PhpCallableType)], PhpArrayType, [
					PhpLocal("positions", PhpFunctionCall("\\array_keys", [list])),
					// PHP 7.4 does not keep equal elements in their order, so their places decide.
					PhpExprStmt(PhpFunctionCall("\\usort",
						[
							PhpVar("positions"),
							PhpClosure([parameter("left", PhpIntType), parameter("right", PhpIntType)], [
								new PhpClosureCapture(PhpIdentifier.named("list")),
								new PhpClosureCapture(PhpIdentifier.named("compare"))
							], [
								PhpLocal("order", PhpInvoke(PhpVar("compare"), [elementAt(left), elementAt(right)])),
								PhpReturn(PhpTernary(PhpBinop("===", PhpInt(0), order), PhpBinop("-", left, right), order))
							],
								true, PhpIntType)
						])),
					PhpLocal("sorted", PhpLongArray([])),
					PhpForeach(PhpVar("positions"), "position", [PhpAssign(PhpArrayAppend(PhpVar("sorted")), elementAt(PhpVar("position")))]),
					PhpReturn(PhpVar("sorted"))
				],
					new PhpMethodDoc("Sorts a list and keeps equal elements in their order.", [ofList], listDoc, "The sorted list."));
			case Split:
				method([parameter("text", PhpStringType), parameter("separator", PhpStringType)], PhpArrayType, [
					when(PhpBinop("!==", PhpString(""), PhpVar("separator")), PhpFunctionCall("\\explode", [PhpVar("separator"), text])),
					PhpLocal("characters", PhpFunctionCall("\\preg_split", [PhpString("//u"), text, PhpInt(-1), PhpConst("PREG_SPLIT_NO_EMPTY")])),
					PhpIf(PhpBinop("===", PhpBool(false), PhpVar("characters")),
						[
							PhpThrow(PhpNew("\\RuntimeException", [PhpString("reflaxe.php library runtime received invalid UTF-8")]))
						]),
					PhpReturn(PhpVar("characters"))
				],
					new PhpMethodDoc("Splits a text, into its characters when the separator has none.", [],
						PhpDocType.array(PhpDocType.integer(), PhpDocType.string()), "The parts."));
			case Substring:
				method([
					parameter("text", PhpStringType),
					parameter("start", PhpIntType),
					parameter("end", PhpIntType)
				], PhpStringType, [
					PhpAssign(PhpVar("start"), PhpFunctionCall("\\max", [zero, PhpVar("start")])),
					PhpAssign(PhpVar("end"), PhpFunctionCall("\\max", [zero, PhpVar("end")])),
					PhpReturn(PhpFunctionCall("\\mb_substr", [
						text,
						PhpFunctionCall("\\min", [PhpVar("start"), PhpVar("end")]),
						PhpFunctionCall("\\abs", [PhpBinop("-", PhpVar("end"), PhpVar("start"))]),
						utf8
					]))
				]);
		}
	}

	static function parameter(name:String, type:PhpType):PhpParameter {
		return PhpParameter.named(PhpIdentifier.named(name), type);
	}

	public static function isRuntimeIdentity(identity:String):Bool {
		return identity == STRING_IDENTITY || identity == INT32_IDENTITY || identity == LIBRARY_IDENTITY;
	}

	static function platformGuard():PhpStmt {
		return PhpIf(PhpBinop("!==", PhpConst("PHP_INT_SIZE"), PhpInt(8)), [
			PhpThrow(PhpNew("\\RuntimeException", [PhpString("reflaxe.php Int32 runtime requires 64-bit PHP")]))
		]);
	}

	static function wrap32(value:PhpExpr):PhpExpr {
		return PhpBinop(">>", PhpParenthesized(PhpBinop("<<", PhpParenthesized(value), PhpInt(32))), PhpInt(32));
	}
}
