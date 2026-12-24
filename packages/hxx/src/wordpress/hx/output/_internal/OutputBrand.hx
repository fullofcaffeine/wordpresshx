package wordpress.hx.output._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

/**
	Compiler-owned construction of output-contract values.

	`ServerMarkup`, `ValidatedUrl`, and `KsesHtml` have no constructor, so
	application code cannot create them from a `String`. Their only producers
	are compile-time macros: the server HXX lowerer after it escaped every
	value, `Url.literal` after it checked the literal, and `Kses` after it
	branded the policy. Each one types its expression as a `String` and then
	wraps that typed expression in metadata that carries the contract type.
	This is the narrow boundary ADR-012 calls a compiler-owned constructor; it
	adds no code at run time, where every contract value is the PHP string
	itself.

	The guarantee holds for programs reflaxe.php compiles: it rejects every
	member Haxe marks `:has_untyped`, refuses a value whose real
	type is not the one that its place asks for, and rejects a native extern
	call used as a value unless the extern is declared to return `String`. This class is public so the SDK's
	macros can share it; an application macro could call it too, and is,
	like a library that replaces an SDK module on the class path, outside
	the guarantee (ADR-012).
**/
class OutputBrand {
	/** The metadata with which a macro tells reflaxe.php that it gives an expression another type on purpose (PhpTypeConversions.GIVEN_TYPE). **/
	static inline final GIVEN_TYPE = ":phpGivenType";

	/** The metadata around a value that keeps the type which the macro saw. **/
	static inline final CHECKED_TYPE = ":phpCheckedType";

	/**
		The typed expression inside metadata that carries the contract type.
		The expression itself keeps its own type, so a later pass still sees
		what it really is: reflaxe.php must still see that an extern call was
		declared to return ServerMarkup, and reject it. Haxe keeps the type of
		metadata where it inlines a function, so an inlined function can
		return markup or a checked URL. What it was made from is a String,
		which was escaped or checked as one, whichever String it is.
	**/
	public static function relabel(typed:TypedExpr, contract:Type, position:Position):Expr {
		if (identity(typed.t) != "String") {
			Context.error('internal error: only a String expression can become ${describe(contract)}', position);
		}
		return wrap(typed, contract, position);
	}

	static function wrap(typed:TypedExpr, type:Type, position:Position):Expr {
		return Context.storeTypedExpr({expr: TMeta({name: GIVEN_TYPE, params: [], pos: position}, typed), pos: position, t: type});
	}

	/**
		Reports `message` at `position` and stands in an empty value of the
		contract type, so later passes such as reflaxe.php's lowering add no
		errors about the same code. The build still fails, so the stand-in is
		never emitted.
	**/
	public static function reject(message:String, position:Position, contract:Type):Expr {
		Context.reportError(message, position);
		return Context.storeTypedExpr({expr: TConst(TString("")), pos: position, t: contract});
	}

	/** A contract value that markup writes as text: the lowerer or the value's own producer already escaped it. **/
	public static function asString(typed:TypedExpr, position:Position):Expr {
		return child(typed, Context.getType("String"), position);
	}

	/**
		A contract value where markup takes it, typed as `type`.

		Haxe can inline the function around this markup, and then puts an
		argument in the place of the value that was checked here. Two layers
		inside the metadata let reflaxe.php see that:

		- The parentheses have the type String only until Haxe inlines them.
		  Then reflaxe.php refuses the markup, with a message.
		- The second metadata keeps the contract type, which the value must
		  still have.
	**/
	public static function child(typed:TypedExpr, type:Type, position:Position):Expr {
		final checked = {expr: TMeta({name: CHECKED_TYPE, params: [], pos: position}, typed), pos: position, t: typed.t};
		return wrap({expr: TParenthesis(checked), pos: position, t: Context.getType("String")}, type, position);
	}

	/**
		The dotted path of the nominal type a value has, after bound monomorphs
		and typedefs. Abstracts keep their own path, so `ValidatedUrl` and
		`Null<String>` are not `String`.
	**/
	public static function identity(type:Type):String {
		return switch type {
			case TMono(_.get() => bound) if (bound != null): identity(bound);
			case TLazy(resolve): identity(resolve());
			case TType(_.get() => definition, parameters):
				identity(TypeTools.applyTypeParameters(definition.type, definition.params, parameters));
			case TInst(_.get() => classType, _): path(classType.pack, classType.name);
			case TAbstract(_.get() => abstractType, _): path(abstractType.pack, abstractType.name);
			case TEnum(_.get() => enumType, _): path(enumType.pack, enumType.name);
			default: TypeTools.toString(type);
		}
	}

	/** The type parameters of a nominal type, after typedefs. **/
	public static function parameters(type:Type):Array<Type> {
		return switch type {
			case TMono(_.get() => bound) if (bound != null): parameters(bound);
			case TLazy(resolve): parameters(resolve());
			case TType(_.get() => definition, typeParameters):
				parameters(TypeTools.applyTypeParameters(definition.type, definition.params, typeParameters));
			case TInst(_, typeParameters) | TAbstract(_, typeParameters) | TEnum(_, typeParameters): typeParameters;
			default: [];
		}
	}

	public static function describe(type:Type):String {
		return TypeTools.toString(type);
	}

	static function path(pack:Array<String>, name:String):String {
		return pack.concat([name]).join(".");
	}
}
#end
