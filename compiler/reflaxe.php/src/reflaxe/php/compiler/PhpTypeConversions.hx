package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;

/** A value that has another type than the code around it asks for. **/
typedef PhpTypeProblem = {
	final message:String;
	final position:Position;
}
#end

/**
	Refuses a method in which a value gets a type that Haxe would not give it.

	A plain abstract over String, such as `abstract CheckedText(String) {}`, is
	a promise: only its own code, or a macro, makes one. In PHP it is a string
	like any other, so the lowering, which asks what a value is in PHP, cannot
	see that a String was passed off as one. This looks at the Haxe types.

	Haxe itself never mixes them up, with three exceptions:

	- an unchecked conversion (TCast), which the author can write;
	- a parameter's default, from which Haxe drops the conversion;
	- an inlined function. Haxe puts the argument in the place of the
	  parameter, and the argument keeps its own type. When the parameter's type
	  takes two types, as `EitherType<String, CheckedText>` does, a String can
	  end where the function returned a CheckedText.

	A value is accepted where Haxe accepts it without a conversion. So the one
	that Haxe adds around an argument for a `Null<T>` parameter is accepted, and
	nothing depends on where a conversion is written or who wrote it.

	Only two types that are the same in PHP are compared. The lowering refuses
	every other mix, such as an Int for a String.
**/
class PhpTypeConversions {
	#if macro
	/**
		The metadata with which a library's macro makes a value of its own
		abstract: `TMeta({name: ":phpGivenType"}, value)`, whose type is the
		abstract. Only a macro can write it. Haxe drops this metadata from
		source code, so `@:phpGivenType value` gives nothing a type.
	**/
	public static inline final GIVEN_TYPE = ":phpGivenType";

	/** The first value of each local, by its id. **/
	final initials:Map<Int, TypedExpr> = [];

	/** The first value, other than a TCast, that has the wrong type. **/
	var problem:Null<PhpTypeProblem> = null;

	function new() {}

	/**
		Checks the parameters' defaults and the body of one method. A TCast is
		an error at once. Another value with the wrong type is the result:
		Haxe goes on after a type error of its own, and leaves the same mix
		there. So the caller reports the result only when Haxe found no error.
	**/
	public static function check(functionData:ClassFuncData):Null<PhpTypeProblem> {
		final conversions = new PhpTypeConversions();
		for (argument in functionData.args) {
			if (argument.expr != null) {
				conversions.give(argument.expr, argument.type);
			}
		}
		if (functionData.expr != null) {
			conversions.visit(functionData.expr, functionData.ret);
		}
		return conversions.problem;
	}

	/** Checks each place in `code` where a value meets a type. `result` is what a `return` gives. **/
	function visit(code:TypedExpr, result:Type):Void {
		switch (code.expr) {
			case TCast(inner, _):
				if (changesType(inner.t, code.t)) {
					Context.error("reflaxe.php refuses casts that change a type, and this one gives "
						+ TypeTools.toString(inner.t)
						+ " the type "
						+ TypeTools.toString(code.t),
						code.pos);
				}
				give(inner, code.t);
			case TVar(variable, value) if (value != null):
				initials.set(variable.id, value);
				give(value, variable.t);
			case TBinop(OpAssign, target, value):
				give(value, target.t);
			case TReturn(value) if (value != null):
				give(value, result);
			case TCall({t: called}, arguments):
				giveArguments(arguments, called);
			case TNew(classRef, parameters, arguments) if (classRef.get().constructor != null):
				final classType = classRef.get();
				giveArguments(arguments, TypeTools.applyTypeParameters(classType.constructor.get().type, classType.params, parameters));
			case TMeta({name: GIVEN_TYPE}, inner):
				give(inner, inner.t);
			case TFunction(literal):
				visit(literal.expr, literal.t);
				return;
			case _:
		}
		TypedExprTools.iter(code, child -> visit(child, result));
	}

	function giveArguments(arguments:Array<TypedExpr>, called:Type):Void {
		switch (TypeTools.follow(called)) {
			case TFun(parameters, _):
				for (index => argument in arguments) {
					if (index < parameters.length) {
						give(argument, parameters[index].t);
					}
				}
			case _:
		}
	}

	/** Checks a value where the code asks for one of `type`: each value that it can be. **/
	function give(value:TypedExpr, type:Type):Void {
		switch (value.expr) {
			case TIf(_, chosen, other) if (other != null):
				give(chosen, type);
				give(other, type);
			case TSwitch(_, cases, other):
				for (entry in cases) {
					give(entry.expr, type);
				}
				if (other != null) {
					give(other, type);
				}
			case TBlock(statements) if (statements.length > 0):
				for (statement in statements) {
					switch (statement.expr) {
						case TVar(variable, initial) if (initial != null): initials.set(variable.id, initial);
						case _:
					}
				}
				give(statements[statements.length - 1], type);
			case TMeta({name: name}, inner) if (name != GIVEN_TYPE):
				give(inner, type);
			case TParenthesis(inner):
				give(inner, type);
			case TArrayDecl(values) if (PhpHaxeTypes.listElement(type) != null):
				for (element in values) {
					give(element, PhpHaxeTypes.listElement(type));
				}
			case TObjectDecl(values):
				switch (TypeTools.follow(type)) {
					case TAnonymous(_.get() => {fields: fields}):
						for (entry in values) {
							for (field in fields) {
								if (field.name == entry.name) {
									give(entry.expr, field.type);
								}
							}
						}
					case _:
				}
			// A TCast to a type that may take both, or a local that Haxe made for an inlined parameter of such a type.
			case TCast(inner, _) if (!PhpHaxeTypes.hasPhpValue(value.t)):
				give(inner, type);
			case TLocal(variable) if (initials.exists(variable.id) && !PhpHaxeTypes.hasPhpValue(variable.t)):
				give(initials.get(variable.id), type);
			case _ if (changesType(value.t, type)):
				if (problem == null) {
					problem = {message: "reflaxe.php needs the type "
						+ TypeTools.toString(type)
						+ " here, and this value has the type "
						+ TypeTools.toString(value.t),
						position: value.pos
					};
				}
			case _:
		}
	}

	/** Whether the two types are the same in PHP and Haxe does not take the first for the second. **/
	static function changesType(from:Type, to:Type):Bool {
		return PhpHaxeTypes.samePhpValue(from, to) && !Context.unify(from, to);
	}
	#end
}
