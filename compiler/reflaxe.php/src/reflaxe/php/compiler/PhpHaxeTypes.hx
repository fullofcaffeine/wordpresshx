package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypeTools;

/** The Haxe types that reflaxe.php lowers. **/
enum PhpHaxeType {
	HaxeVoid;
	HaxeInt;
	HaxeBool;
	HaxeString;
	HaxeNullableString;
	HaxeIntArray;
	HaxeOtherType;
}
#end

/**
	Recognizes the Haxe types that reflaxe.php lowers by their module and type
	path, never by their printed name.

	A typedef is followed to the type it names, so `typedef Count = Int` is an
	Int. A plain abstract is followed to its underlying type: one that is not a
	core type and declares nothing that runs code, so it has no methods, enum
	values, operator overloads (with or without a body), `@:from` or `@:to`
	functions, array access, or field resolution. Each value of a plain abstract
	is the underlying value at run time, and its `from` and `to` conversions are
	checks the typer makes without adding code. Every other abstract keeps its
	own identity, so `haxe.Int32`, `UInt`, enum abstracts, and abstracts with
	operators or methods are not treated as Int.
**/
class PhpHaxeTypes {
	#if macro
	public static function classify(type:Type):PhpHaxeType {
		return switch (underlying(type)) {
			case TAbstract(_.get() => abstractType, []) if (isTopLevel(abstractType, "StdTypes", "Void")): HaxeVoid;
			case TAbstract(_.get() => abstractType, []) if (isTopLevel(abstractType, "StdTypes", "Int")): HaxeInt;
			case TAbstract(_.get() => abstractType, []) if (isTopLevel(abstractType, "StdTypes", "Bool")): HaxeBool;
			case TAbstract(_.get() => abstractType, [inner]) if (isTopLevel(abstractType, "StdTypes", "Null")
				&& classify(inner) == HaxeString):
				HaxeNullableString;
			case TInst(_.get() => classType, []) if (isTopLevel(classType, "String", "String")): HaxeString;
			case TInst(_.get() => classType, [element]) if (isTopLevel(classType, "Array", "Array")
				&& classify(element) == HaxeInt): HaxeIntArray;
			case _: HaxeOtherType;
		}
	}

	/** The Haxe spelling of an admitted type, for diagnostics. **/
	public static function describe(type:PhpHaxeType):String {
		return switch (type) {
			case HaxeVoid: "Void";
			case HaxeInt: "Int";
			case HaxeBool: "Bool";
			case HaxeString: "String";
			case HaxeNullableString: "Null<String>";
			case HaxeIntArray: "Array<Int>";
			case HaxeOtherType: "unsupported type";
		}
	}

	/**
		Follows bound monomorphs, typedefs, and plain abstracts to the type a
		value has at run time. `TypeTools.follow` is not used because it also
		drops `Null<T>`, and `Null<String>` must stay distinct from `String`.
	**/
	static function underlying(type:Type):Type {
		return switch (type) {
			case TMono(_.get() => bound) if (bound != null): underlying(bound);
			case TLazy(resolve): underlying(resolve());
			case TType(_.get() => definition, parameters):
				underlying(TypeTools.applyTypeParameters(definition.type, definition.params, parameters));
			case TAbstract(_.get() => abstractType, parameters) if (isPlainAbstract(abstractType)):
				underlying(TypeTools.applyTypeParameters(abstractType.type, abstractType.params, parameters));
			case _: type;
		}
	}

	/**
		An abstract that adds no code of its own. Operators are checked apart from
		the implementation class: an `@:op` declared without a body forwards to
		the underlying operator and does not appear among its fields.
	**/
	static function isPlainAbstract(abstractType:AbstractType):Bool {
		if (abstractType.meta.has(":coreType") || abstractType.binops.length != 0 || abstractType.unops.length != 0 || abstractType.array.length != 0
			|| abstractType.resolve != null || abstractType.resolveWrite != null) {
			return false;
		}
		for (conversion in abstractType.from.concat(abstractType.to)) {
			if (conversion.field != null) {
				return false;
			}
		}
		if (abstractType.impl == null) {
			return true;
		}
		final implementation = abstractType.impl.get();
		return implementation.statics.get().length == 0 && implementation.fields.get().length == 0;
	}

	static function isTopLevel(type:BaseType, module:String, name:String):Bool {
		return type.pack.length == 0 && type.module == module && type.name == name;
	}
	#end
}
