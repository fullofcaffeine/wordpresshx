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
	  takes more types, as `EitherType<String, CheckedText>` does, or a list
	  of any values, a String can end where the function returned a
	  CheckedText.

	A value is accepted where Haxe accepts it without a conversion. So the one
	that Haxe adds around an argument for a `Null<T>` parameter is accepted, and
	nothing depends on where a conversion is written or who wrote it.

	Two types that are the same in PHP are compared, and so are two records or
	objects, because the fields of one can be checked text where those of the
	other are not. A value whose type does not say what it is in PHP, such as
	EitherType, is refused where the code asks for a type that does. The
	lowering refuses every other mix, such as an Int for a String.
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

	/**
		The first value of each local, by its id. `give` looks through a local
		only when its type says nothing about the PHP value, such as
		EitherType. The first value is then the only one that matters, because
		the lowering refuses to keep such a local: it accepts
		one only where Haxe made it for a single use and its value is put back.
		**Code that lets such a local stay must also check its later values.**
	**/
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

	/** Checks the default of a record class's field, as `check` does. **/
	public static function checkDefault(value:TypedExpr, type:Type):Null<PhpTypeProblem> {
		final conversions = new PhpTypeConversions();
		conversions.visit(value, type);
		conversions.give(value, type);
		return conversions.problem;
	}

	/** Checks each place in `code` where a value meets a type. `result` is what a `return` gives. **/
	function visit(code:TypedExpr, result:Type):Void {
		switch (code.expr) {
			case TCast(inner, _):
				if (changesType(inner.t, code.t)) {
					Context.error(wrongType(inner.t, code.t), code.pos);
				}
				give(inner, code.t);
			case TVar(variable, value) if (value != null):
				initials.set(variable.id, value);
				give(value, variable.t);
			case TBinop(OpAssign, target, value):
				give(value, target.t);
			case TReturn(value) if (value != null):
				give(value, result);
			case TCall(called, arguments):
				giveArguments(arguments, calledType(called));
			case TNew(classRef, parameters, arguments) if (classRef.get().constructor != null):
				final classType = classRef.get();
				giveArguments(arguments, TypeTools.applyTypeParameters(classType.constructor.get().type, classType.params, parameters));
			case TMeta({name: GIVEN_TYPE}, inner):
				give(inner, inner.t);
			// Haxe took the type from the function that it inlined here, so each choice must really have it.
			case TIf(_, _, _) | TSwitch(_, _, _) | TBlock(_):
				give(code, code.t);
			case TFunction(literal):
				visit(literal.expr, literal.t);
				return;
			case _:
		}
		TypedExprTools.iter(code, child -> visit(child, result));
	}

	/** The type of a called function. A method of a list takes what the list holds: see `realType`. **/
	function calledType(called:TypedExpr):Type {
		return switch (called.expr) {
			case TField(list, FInstance(classRef, _, method)):
				final element = PhpHaxeTypes.listElement(realType(list));
				element == null ? called.t : TypeTools.applyTypeParameters(method.get().type, classRef.get().params, [element]);
			case _: called.t;
		}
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
				give(statements[statements.length - 1], type);
			case TMeta({name: name}, inner) if (name != GIVEN_TYPE):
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
			// A local that Haxe made for an inlined parameter of a type that takes more types.
			case TLocal(variable) if (initials.exists(variable.id) && !isKnown(variable.t)):
				give(initials.get(variable.id), type);
			case _ if (problem == null && isKnown(type)):
				final from = realType(value);
				if (!isKnown(from)) {
					problem = {message: unknownType(from, type), position: value.pos};
				} else if (changesType(from, type)) {
					problem = {message: wrongType(from, type), position: value.pos};
				}
			case _:
		}
	}

	/**
		The type of a value. For an element it is what the list holds: where
		Haxe puts an `Array<String>` in the place of a parameter `names` that
		takes a list of any values, `names[0]` still has no type of its own.
	**/
	function realType(value:TypedExpr):Type {
		return switch (value.expr) {
			case TArray(list, _):
				final element = PhpHaxeTypes.listElement(realType(list));
				element == null ? value.t : element;
			// Haxe's own `map` and `filter` keep the list in a local of the declared type.
			case TLocal(variable) if (initials.exists(variable.id) && !isKnown(variable.t)): realType(initials.get(variable.id));
			case _: value.t;
		}
	}

	static function wrongType(from:Type, to:Type):String {
		final wanted = TypeTools.toString(to);
		return "reflaxe.php does not take "
			+ TypeTools.toString(from)
			+ " for "
			+ wanted
			+ ": casts, and functions that Haxe inlines with a parameter of another type, can hide this from Haxe; give a value that already is "
			+ wanted
			+ ", such as one that its library makes";
	}

	static function unknownType(from:Type, to:Type):String {
		return "reflaxe.php cannot tell what this value is, because its type is "
			+ TypeTools.toString(from)
			+ ", and the code asks for "
			+ TypeTools.toString(to)
			+ "; give the parameter or list that it comes from an exact type";
	}

	/** Whether the two types are the same in PHP and Haxe does not take the first for the second. **/
	static function changesType(from:Type, to:Type):Bool {
		return (PhpHaxeTypes.samePhpValue(from, to) || (isStructured(from) && isStructured(to))) && !Context.unify(from, to);
	}

	/** Whether a type says what its values are in PHP. **/
	static function isKnown(type:Type):Bool {
		return PhpHaxeTypes.hasPhpValue(type) || isStructured(type) || switch (TypeTools.follow(type)) {
			// An enum abstract, say. EitherType is over a type that says nothing.
			case TAbstract(_.get() => definition, parameters) if (!definition.meta.has(":coreType")):
				isKnown(TypeTools.applyTypeParameters(definition.type, definition.params, parameters));
			case _: false;
		}}

	/** A record, or an object of a class. What its fields and methods give depends on which one it is. **/
	static function isStructured(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(_.get() => {kind: KTypeParameter(_)}, _): false;
			case TInst(_, _): PhpHaxeTypes.listElement(type) == null && PhpHaxeTypes.classify(type) != HaxeString;
			case _: PhpHaxeTypes.record(type).match(Record(_));
		}
	}
	#end
}
