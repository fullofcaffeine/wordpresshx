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
	member Haxe marks `:has_untyped`, refuses a value whose type Haxe
	would not accept without a conversion, and rejects a native extern call used as a value unless the
	extern is declared to return `String`. This class is public so the SDK's
	macros can share it; an application macro could call it too, and is,
	like a library that replaces an SDK module on the class path, outside
	the guarantee (ADR-012).
**/
class OutputBrand {
	/** The metadata with which a macro tells reflaxe.php that it gives an expression another type on purpose (PhpTypeConversions.GIVEN_TYPE). **/
	static inline final GIVEN_TYPE = ":phpGivenType";

	/** The metadata around the value itself, which has the type that the macro saw. **/
	static inline final CHECKED_TYPE = ":phpCheckedType";

	public static function relabel(typed:TypedExpr, contract:Type, position:Position):Expr {
		if (identity(typed.t) != "String") {
			Context.error('internal error: only a String expression can become ${describe(contract)}', position);
		}
		return wrap(typed, contract, position);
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

	/** The same typed expression, typed as `String`: a contract value written into markup that the lowerer already escaped. **/
	public static function asString(typed:TypedExpr, position:Position):Expr {
		return wrap(typed, Context.getType("String"), position);
	}

	/**
		The typed expression inside metadata that carries the new type. The
		expression itself keeps its own type, so a later pass still sees what
		it really is: reflaxe.php must still see that an extern call was
		declared to return ServerMarkup, and reject it. Parentheses would not
		do: Haxe drops them, and the new type with them, where it inlines a
		function.

		A second metadata inside it keeps the type that the macro checked.
		Haxe puts an argument of an inlined function in the place of `typed`,
		and the argument can be a String where the parameter was ServerMarkup.
		reflaxe.php then compares the two.
	**/
	static function wrap(typed:TypedExpr, type:Type, position:Position):Expr {
		final checked = {expr: TMeta({name: CHECKED_TYPE, params: [], pos: position}, typed), pos: position, t: typed.t};
		return Context.storeTypedExpr({expr: TMeta({name: GIVEN_TYPE, params: [], pos: position}, checked), pos: position, t: type});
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
