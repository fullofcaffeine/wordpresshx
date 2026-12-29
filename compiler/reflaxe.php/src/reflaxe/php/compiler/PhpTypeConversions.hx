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
	  parameter, and the code around it keeps the types that it had for the
	  parameter. The parameter can take more types, as
	  `EitherType<String, CheckedText>` does, so `card.text` can be typed as a
	  CheckedText where the `card` that is there now has a String.

	So the type of each expression must follow from the types of its parts:
	what a field, an element, a call, a choice or a literal gives is what its
	owner, function, branches or items really give, and each value fits where
	it goes. When every step holds, a type that an expression claims is true.
	A type that says nothing, such as EitherType, takes every value, and no value
	of it goes where a type is wanted.

	Haxe adds an unchecked conversion of its own around an argument for a
	`Null<T>` parameter. It is accepted, because the value would fit without it.
	Nothing depends on where a conversion is written or who wrote it.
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

	/** The parentheses that `requireGiven` has just checked. **/
	var parenthesesOfMacro:Null<TypedExpr> = null;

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

	/** Checks that the type of each expression in `code` follows from its parts. `result` is what a `return` gives. **/
	function visit(code:TypedExpr, result:Type):Void {
		switch (code.expr) {
			case TCast(inner, _):
				if (!isEnumAbstract(code.t) && !fits(inner.t, code.t)) {
					// Where PHP shows the difference, the lowering refuses it, too, and says more.
					if (PhpHaxeTypes.samePhpValue(inner.t, code.t)) {
						Context.error(message(inner.t, code.t), code.pos);
					}
					report(message(inner.t, code.t), code.pos);
				}
			case TConst(TString(_) | TInt(_) | TFloat(_) | TBool(_)) if (!isEnumAbstract(code.t)):
				requirePlain(code);
			case TLocal(variable):
				require(variable.t, code.t, code.pos);
			case TVar(variable, value) if (value != null):
				give(value, variable.t);
			case TBinop(OpAssign, target, value):
				final real = memberType(target);
				give(value, real == null ? target.t : real);
				give(value, code.t);
			case TBinop(_, _, _) | TUnop(_, _, _):
				requireOperator(code);
			case TReturn(value) if (value != null):
				give(value, result);
			case TField(_, _) | TArray(_, _):
				final real = memberType(code);
				if (real == null) {
					refuse(code.t, code.pos);
				} else if (!fits(real, code.t)) {
					report(memberMessage(code), code.pos);
				}
			case TCall(called, arguments):
				giveArguments(called, arguments, called.t);
				switch (TypeTools.follow(called.t)) {
					case TFun(_, given):
						require(given, code.t, code.pos);
					case _:
						require(called.t, code.t, code.pos);
				}
			case TNew(classRef, parameters, arguments) if (classRef.get().constructor != null):
				final classType = classRef.get();
				giveArguments(null, arguments, TypeTools.applyTypeParameters(classType.constructor.get().type, classType.params, parameters));
			case TMeta({name: name}, inner) if (name != GIVEN_TYPE):
				give(inner, code.t);
			case TMeta(_, inner):
				requireGiven(code, inner);
			case TParenthesis(inner) if (code != parenthesesOfMacro):
				give(inner, code.t);
			case TIf(_, chosen, other) if (other != null):
				give(chosen, code.t);
				give(other, code.t);
			case TSwitch(_, cases, other):
				for (entry in cases) {
					give(entry.expr, code.t);
				}
				if (other != null) {
					give(other, code.t);
				}
			case TTry(tried, catches):
				give(tried, code.t);
				for (entry in catches) {
					give(entry.expr, code.t);
				}
			case TBlock(statements) if (statements.length > 0):
				give(statements[statements.length - 1], code.t);
			case TArrayDecl(values):
				final element = PhpHaxeTypes.listElement(code.t);
				for (value in values) {
					give(value, element == null ? code.t : element);
				}
			case TObjectDecl(values):
				for (entry in values) {
					final field = fieldType(code.t, entry.name);
					if (field != null) {
						give(entry.expr, field);
					} else if (!TypeTools.follow(code.t).match(TAnonymous(_))) {
						refuse(code.t, code.pos);
					}
				}
			case TFunction(literal):
				visit(literal.expr, literal.t);
				return;
			case TFor(_, _, _) | TEnumParameter(_, _, _) | TIdent(_):
				refuse(code.t, code.pos);
			case _:
		}
		TypedExprTools.iter(code, child -> visit(PhpHaxeTypes.stringReadOperand(code, child), result));
	}

	/**
		Checks an expression that a macro gave another type. A macro that takes
		a value of its library's abstract, to write it into text, puts
		parentheses of the type String around it, inside the metadata. Haxe
		gives them the type of what is in them again where it inlines a
		function. There the value can be another one than the macro saw, so it
		is refused.
	**/
	function requireGiven(code:TypedExpr, inner:TypedExpr):Void {
		switch (inner.expr) {
			case TParenthesis(value):
				if (!isText(inner.t)) {
					report("reflaxe.php does not take "
						+ TypeTools.toString(value.t)
						+
						" here, because Haxe inlines the function around it, and the value can then be another one than the macro checked, such as a child of markup; "
						+ "make that function not inline",
						inner.pos);
				}
				// The parentheses have the macro's type, not the value's.
				parenthesesOfMacro = inner;
			case _ if (isOpen(inner.t)):
				refuse(code.t, code.pos);
			case _:
		}
	}

	/**
		What a field or an element really is, by the type of its owner. Haxe
		keeps the type that the field had for the parameter of an inlined
		function when it puts an argument in the place of the parameter. Null
		when the owner does not say it.
	**/
	static function memberType(member:TypedExpr):Null<Type> {
		return switch (member.expr) {
			case TField(owner, FInstance(classRef, parameters, fieldRef)) | TField(owner, FClosure({c: classRef, params: parameters}, fieldRef)):
				final field = fieldRef.get();
				if (fits(owner.t, TInst(classRef, parameters))) {
					// A type parameter of the method itself is what the call makes it.
					final own = [for (_ in field.params) Context.makeMonomorph()];
					TypeTools.applyTypeParameters(TypeTools.applyTypeParameters(field.type, classRef.get().params, parameters), field.params, own);
				} else {
					null;
				}
			case TField(owner, FAnon(field) | FClosure(null, field)): fieldType(owner.t, field.get().name);
			case TField(_, FStatic(_, _) | FEnum(_, _)): member.t;
			case TArray(list, _): PhpHaxeTypes.listElement(list.t);
			case _: null;
		}
	}

	static function fieldType(owner:Type, name:String):Null<Type> {
		return switch (TypeTools.follow(owner)) {
			case TAnonymous(_.get() => {fields: fields}):
				final field = Lambda.find(fields, field -> field.name == name);
				field == null ? null : field.type;
			case TInst(_.get() => classType, parameters):
				final field = TypeTools.findField(classType, name);
				field == null ? null : TypeTools.applyTypeParameters(field.type, classType.params, parameters);
			case _: null;
		}
	}

	/** An operator gives plain text, a plain number or a Bool, or what an operand is where an abstract declares an operator of its own. **/
	function requireOperator(code:TypedExpr):Void {
		final operands = switch (code.expr) {
			case TBinop(_, left, right): [left, right];
			case TUnop(_, _, operand): [operand];
			case _: [];
		}
		if (PhpHaxeTypes.classify(code.t) != HaxeOtherType || !Lambda.exists(operands, operand -> fits(operand.t, code.t))) {
			requirePlain(code);
		}
	}

	/** Checks the type of a constant or an operator's result, which is only a String, an Int, a Float or a Bool. **/
	function requirePlain(code:TypedExpr):Void {
		if (!isBasic(code.t) && !Lambda.exists(["String", "Int", "Float", "Bool"], name -> {
			final plain = Context.getType(name);
			PhpHaxeTypes.classify(plain) == PhpHaxeTypes.classify(code.t)
			&& fits(plain, code.t);
		})) {
			refuse(code.t, code.pos);
		}
	}

	/** `called` takes `arguments`. A method of an abstract is a static function in Haxe, and takes the value itself first, as `this`. **/
	function giveArguments(called:Null<TypedExpr>, arguments:Array<TypedExpr>, type:Type):Void {
		final owner = called == null ? null : abstractOf(called);
		switch (TypeTools.follow(type)) {
			case TFun(parameters, _):
				for (index => argument in arguments) {
					if (index < parameters.length) {
						final isThis = owner != null && index == 0 && parameters[0].name == "this";
						give(argument, isThis ? owner : parameters[index].t);
					}
				}
			case _:
				refuse(type, arguments.length > 0 ? arguments[0].pos : Context.currentPos());
		}
	}

	static function abstractOf(called:TypedExpr):Null<Type> {
		return switch (called.expr) {
			case TField(_, FStatic(_.get() => {kind: KAbstractImpl(abstractRef)}, _)) if (abstractRef.get().params.length == 0): TAbstract(abstractRef, []);
			case _: null;
		}
	}

	/**
		Checks a value that goes where the code asks for one of `type`. `null`
		fits every type here, and a jump gives no value. Haxe writes a member of
		an enum abstract as its plain constant; the lowering checks which
		constants and values an enum abstract takes.
	**/
	function give(value:TypedExpr, type:Type):Void {
		if (!isNull(value) && !jumps(value) && !(isEnumAbstract(type) && isBasic(value.t))) {
			require(value.t, type, value.pos);
		}
	}

	function require(from:Type, to:Type, position:Position):Void {
		if (problem == null && !fits(from, to)) {
			report(message(from, to), position);
		}
	}

	/** Refuses an expression whose parts do not say what it gives, unless its type promises nothing. **/
	function refuse(type:Type, position:Position):Void {
		if (!isOpen(type)) {
			report(message(null, type), position);
		}
	}

	function report(message:String, position:Position):Void {
		if (problem == null) {
			problem = {message: message, position: position};
		}
	}

	static function message(from:Null<Type>, to:Type):String {
		final wanted = TypeTools.toString(to);
		return if (from == null || isOpen(from)) {"reflaxe.php cannot tell what this value is"
			+ (from == null ? "" : ", because its type is " + TypeTools.toString(from))
			+ ", and the code asks for "
			+ wanted
			+ "; give the parameter or list that it comes from an exact type";
		} else {"reflaxe.php does not take "
			+ TypeTools.toString(from)
			+ " for "
			+ wanted
			+ ": casts, and functions that Haxe inlines with a parameter of another type, can hide this from Haxe; give a value that already is "
			+ wanted
			+ ", such as one that its library makes";
		}
	}

	static function memberMessage(member:TypedExpr):String {
		final read = switch (member.expr) {
			case TField(owner, FInstance(_, _, field) | FAnon(field) | FClosure(_, field)): field.get().name + " of " + TypeTools.toString(owner.t);
			case TArray(list, _): "an element of " + TypeTools.toString(list.t);
			case _: "this";
		}
		return "reflaxe.php does not take "
			+ read
			+ " as "
			+ TypeTools.toString(member.t)
			+ ": the function that Haxe inlines here has a parameter of another type; give it a value of the parameter's own type";
	}

	/**
		Whether each value of the first type is one of the second. Haxe's own
		answer is not enough: it takes a value whose type says nothing for every
		type, also inside another type and through an abstract that converts to
		or from such a type.
	**/
	static function fits(from:Type, to:Type, depth:Int = 0):Bool {
		return if (isOpen(to) || isVoid(to) || TypeTools.toString(from) == TypeTools.toString(to)) {
			true;
		} else if (isEnumAbstract(from) && isBasic(to)) {
			// An inlined method of the enum abstract, which reads the constant itself.
			fits(underlying(from), to, depth);
		} else if (depth > 10 || isOpen(from) || !Context.unify(from, to)) {
			false;
		} else {
			partsFit(TypeTools.follow(from), TypeTools.follow(to), depth + 1);
		}
	}

	static function partsFit(from:Type, to:Type, depth:Int):Bool {
		return switch [from, to] {
			// A class given as another one, such as its superclass or an interface,
			// does not get its type parameters compared. That is safe only while
			// the lowering refuses inheritance.
			case [TInst(_.get() => left, given), TInst(_.get() => right, wanted)] if (isSame(left, right) && given.length == wanted.length):
				allFit(given, wanted, depth);
			case [TFun(given, gives), TFun(wanted, wants)]: allFit([for (parameter in wanted) parameter.t], [for (parameter in given) parameter.t],
					depth) && fits(gives, wants, depth);
			case [_, TAnonymous(_.get() => {fields: fields})] if (!isWrapper(from)):
				Lambda.foreach(fields, field -> {
					final real = fieldType(from, field.name);
					real == null
					|| fits(real, field.type, depth);
				});
			case [TAbstract(_.get() => left, given), TAbstract(_.get() => right, wanted)] if (isSame(left, right) && given.length == wanted.length):
				allFit(given, wanted, depth);
			case [TAbstract(_.get() => definition, given), _]
				if (Lambda.exists(definition.to, conversion -> isOpen(TypeTools.applyTypeParameters(conversion.t, definition.params, given)))):
				// Haxe takes it for every type, so only what is inside it counts.
				fits(underlying(from), to, depth);
			case _: // An abstract is what is inside it, whatever it says that it converts from and to.
				final wraps = isWrapper(from); final wrapped = isWrapper(to); (!wraps && !wrapped) || (wraps && fits(underlying(from), to,
					depth)) || (wrapped && fits(from, underlying(to), depth));
		}
	}

	/** Whether two definitions are one. Another package can have a type of the same name. **/
	static function isSame(left:BaseType, right:BaseType):Bool {
		return left.module == right.module && left.name == right.name;
	}

	static function allFit(given:Array<Type>, wanted:Array<Type>, depth:Int):Bool {
		return Lambda.foreach([for (index in 0...given.length) index],
			index -> index >= wanted.length || isUnbound(given[index]) || fits(given[index], wanted[index], depth));
	}

	/** Whether a type says nothing about its values: any value, a type parameter, or an abstract over one of them, such as EitherType. **/
	static function isOpen(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TDynamic(_) | TMono(_) | TLazy(_) | TInst(_.get() => {kind: KTypeParameter(_)}, _): true;
			case TAbstract(_.get() => {pack: [], name: "Void" | "Int" | "Float" | "Bool" | "Class" | "Enum"}, _): false;
			case TAbstract(_.get() => definition, parameters): definition.meta.has(":coreType") || isOpen(TypeTools.applyTypeParameters(definition.type,
					definition.params, parameters));
			case _: false;
		}
	}

	/** The element type of a list literal without elements. **/
	static function isUnbound(type:Type):Bool {
		return switch (type) {
			case TMono(_.get() => bound): bound == null || isUnbound(bound);
			case _: false;
		}
	}

	/** Whether a type is an abstract that is written in Haxe over another type. **/
	static function isWrapper(type:Type):Bool {
		return switch (type) {
			case TAbstract(_.get() => definition, _): !definition.meta.has(":coreType");
			case _: false;
		}
	}

	static function underlying(type:Type):Type {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => definition, parameters): TypeTools.applyTypeParameters(definition.type, definition.params, parameters);
			case _: type;
		}
	}

	static function isVoid(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Void"}, _): true;
			case _: false;
		}
	}

	static function isEnumAbstract(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => definition, _): definition.meta.has(":enum");
			case _: false;
		}
	}

	static function isBasic(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TAbstract(_.get() => {pack: [], name: "Int" | "Float" | "Bool"}, _): true;
			case _: isText(type);
		}
	}

	static function isText(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(_.get() => {pack: [], name: "String"}, _): true;
			case _: false;
		}
	}

	static function isNull(value:TypedExpr):Bool {
		return switch (value.expr) {
			case TConst(TNull): true;
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, _): isNull(inner);
			case _: false;
		}
	}

	/** Whether the code leaves here, and so gives no value. **/
	static function jumps(code:TypedExpr):Bool {
		return switch (code.expr) {
			case TReturn(_) | TThrow(_) | TBreak | TContinue: true;
			case TMeta(_, inner) | TParenthesis(inner): jumps(inner);
			case TBlock(statements): statements.length > 0 && jumps(statements[statements.length - 1]);
			case TIf(_, chosen, other): other != null && jumps(chosen) && jumps(other);
			case _: false;
		}
	}
	#end
}
