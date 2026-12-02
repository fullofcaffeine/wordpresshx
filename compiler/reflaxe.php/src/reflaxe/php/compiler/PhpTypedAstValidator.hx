package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import reflaxe.data.ClassFuncData;
import reflaxe.php.ir.PhpIdentifier;

using reflaxe.helpers.ClassFieldHelper;

private enum ConstantIntOperation {
	Add;
	Subtract;
	Multiply;
	Modulo;
}

private typedef PhpExceptionValidationState = {
	var tryCount:Int;
	final methodLocalNames:Map<String, Bool>;
}

private typedef PhpIntDivisionOperands = {
	final left:TypedExpr;
	final right:TypedExpr;
}
#end

/** Rejects unsupported application AST before Reflaxe's after-generation emission phase. **/
class PhpTypedAstValidator {
	#if macro
	public static function nativeGlobalName(classType:ClassType, field:ClassField):Null<String> {
		final matches = field.meta.get().filter(entry -> entry.name == ":phpGlobalFunction");
		if (matches.length == 0) {
			return null;
		}
		if (matches.length != 1) {
			Context.fatalError("reflaxe.php native global functions require exactly one @:phpGlobalFunction annotation", field.pos);
		}
		if (!classType.isExtern || !field.isPublic) {
			Context.fatalError("reflaxe.php @:phpGlobalFunction is allowed only on public static extern methods", field.pos);
		}
		final entry = matches[0];
		if (entry.params.length != 1) {
			Context.fatalError("reflaxe.php @:phpGlobalFunction requires one literal PHP function name", entry.pos);
		}
		final name = switch (entry.params[0].expr) {
			case EConst(CString(value, _)): value;
			case _:
				Context.fatalError("reflaxe.php @:phpGlobalFunction requires one literal PHP function name", entry.params[0].pos);
				"";
		}
		try {
			PhpIdentifier.named(name);
		} catch (_:String) {
			Context.fatalError("reflaxe.php @:phpGlobalFunction contains an invalid PHP function name", entry.params[0].pos);
		}
		return "\\" + name;
	}

	public static function validateModules(moduleTypes:Array<ModuleType>):Void {
		PhpSemanticCapabilities.requireAdmitted(UnsupportedAstDiagnostic);
		final config = new PhpCompilerConfig();
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef):
					final classType = classRef.get();
					if (config.owns(classType.pos)) {
						validateClass(classType);
					}
				case TEnumDecl(enumRef):
					final enumType = enumRef.get();
					if (config.owns(enumType.pos)) {
						Context.error("reflaxe.php tracer does not yet support application enums", enumType.pos);
					}
				case _:
			}
		}
	}

	public static function validateClass(classType:ClassType):Void {
		if (classType.superClass != null || classType.interfaces.length != 0) {
			Context.error("reflaxe.php instance layout does not yet support inheritance or interfaces", classType.pos);
		}
		if (classType.constructor != null) {
			final constructorData = classType.constructor.get().findFuncData(classType, false);
			if (constructorData == null) {
				Context.error("reflaxe.php application constructor has no typed function data", classType.constructor.get().pos);
			} else {
				validateMethod(constructorData);
			}
		}
		validateFields(classType, classType.fields.get(), false);
		validateFields(classType, classType.statics.get(), true);
		requireCaseDistinctMethodNames(classType.fields.get().concat(classType.statics.get()));
	}

	/**
		PHP method names ignore letter case, so `label` and `Label` would be one
		method in PHP. Report the clash at the Haxe field instead of emitting a
		class that PHP refuses to load.
	**/
	static function requireCaseDistinctMethodNames(fields:Array<ClassField>):Void {
		final methodNames:Map<String, String> = [];
		for (field in fields) {
			switch (field.kind) {
				case FMethod(_):
					final phpName = field.name.toLowerCase();
					final previous = methodNames.get(phpName);
					if (previous != null) {
						Context.fatalError("reflaxe.php cannot emit methods " + previous + " and " + field.name
							+ " in one class because PHP method names ignore letter case",
							field.pos);
					}
					methodNames.set(phpName, field.name);
				case FVar(_, _):
			}
		}
	}

	static function validateFields(classType:ClassType, fields:Array<ClassField>, isStatic:Bool):Void {
		for (field in fields) {
			switch (field.kind) {
				case FVar(_, write):
					if (isStatic || field.isPublic || TypeTools.toString(field.type) != "String") {
						Context.error("reflaxe.php supports only private instance String fields in the admitted instance-layout slice", field.pos);
					}
					if (field.hasDefaultValue()) {
						Context.error("reflaxe.php instance fields do not yet support declaration initializers", field.pos);
					}
					switch (write) {
						case AccCtor:
						case _:
							Context.error("reflaxe.php instance fields must be constructor-initialized and immutable after construction", field.pos);
					}
				case FMethod(_):
					final functionData = field.findFuncData(classType, isStatic);
					if (functionData == null) {
						Context.error("reflaxe.php application method has no typed function data", field.pos);
					} else {
						validateMethod(functionData);
					}
			}
		}
	}

	static function validateMethod(functionData:ClassFuncData):Void {
		final isConstructor = functionData.field.name == "new";
		if (isConstructor) {
			if (functionData.isStatic || TypeTools.toString(functionData.ret) != "Void" || functionData.args.length == 0) {
				Context.error("reflaxe.php constructors require at least one required String parameter", functionData.field.pos);
			}
			validateRequiredParameters(functionData, "String");
		} else if (!functionData.isStatic && TypeTools.toString(functionData.ret) != "String") {
			Context.error("reflaxe.php supports only String-returning instance methods in the admitted instance-layout slice", functionData.field.pos);
		}
		if (!isConstructor)
			switch (TypeTools.toString(functionData.ret)) {
				case "Void":
					if (functionData.args.length != 0) {
						Context.error("reflaxe.php Void methods do not yet support parameters", functionData.field.pos);
					}
				case "Int":
					validateRequiredParameters(functionData, "Int");
				case "Bool":
					if (hasRequiredNullableStringParameter(functionData)) {
						validateRequiredParameters(functionData, "Null<String>");
					} else if (hasRequiredParameters(functionData, "Int")) {
						validateRequiredParameters(functionData, "Int");
					} else if (hasRequiredParameters(functionData, "String")) {
						validateRequiredParameters(functionData, "String");
					} else {
						validateRequiredParameters(functionData, "Bool");
					}
				case "String":
					validateRequiredParameters(functionData, "String");
				case "Null<String>":
					if (!hasRequiredNullableStringParameter(functionData)) {
						Context.error("reflaxe.php nullable String returns require exactly one required Null<String> parameter", functionData.field.pos);
					} else {
						validateRequiredParameters(functionData, "Null<String>");
					}
				case _:
					Context.error("reflaxe.php supports only Void, Int, Bool, String, and Null<String> method returns in the admitted semantic slice",
						functionData.field.pos);
			}
		if (functionData.expr == null) {
			Context.error("reflaxe.php application methods require a typed body", functionData.field.pos);
			return;
		}
		final methodLocalNames:Map<String, Bool> = [];
		for (argument in functionData.args) {
			requireNonSuperglobalName(argument.getName(), functionData.field.pos);
			methodLocalNames.set(argument.getName(), true);
		}
		validateStatement(functionData.expr, new Map<Int, Int>(), {tryCount: 0, methodLocalNames: methodLocalNames}, true);
	}

	static function validateRequiredParameters(functionData:ClassFuncData, haxeType:String):Void {
		if (functionData.args.length == 0) {
			Context.error("reflaxe.php " + haxeType + "-returning methods currently require at least one " + haxeType + " parameter", functionData.field.pos);
		}
		for (argument in functionData.args) {
			if (argument.opt || argument.expr != null) {
				Context.error("reflaxe.php supports only required parameters without defaults", functionData.field.pos);
			}
			if (TypeTools.toString(argument.type) != haxeType) {
				Context.error("reflaxe.php supports only "
					+ haxeType
					+ " parameters for "
					+ haxeType
					+ "-returning methods in the admitted semantic slice",
					functionData.field.pos);
			}
		}
	}

	static function validateStatement(expression:TypedExpr, intArrayLengths:Map<Int, Int>, exceptionState:PhpExceptionValidationState,
			allowDirectArrayMutation:Bool):Void {
		switch (expression.expr) {
			case TBlock(expressions):
				for (child in expressions) {
					validateStatement(child, intArrayLengths, exceptionState, allowDirectArrayMutation);
				}
			case TCall(target, arguments):
				if (!tryValidateIntArrayPush(expression, target, arguments, intArrayLengths, allowDirectArrayMutation)
					&& !tryValidateIntArrayPop(expression, target, arguments, intArrayLengths, allowDirectArrayMutation)) {
					validateCall(expression, target, arguments);
				}
			case TVar(variable, initialValue):
				reserveMethodLocalName(variable.name, expression, exceptionState);
				if (initialValue == null) {
					Context.error("reflaxe.php local bindings require an initial value", expression.pos);
				} else {
					switch (TypeTools.toString(variable.t)) {
						case "Int": validateIntValue(initialValue, intArrayLengths);
						case "Bool": validateBoolValue(initialValue);
						case "String": validateStringValue(initialValue);
						case "Null<String>": validateNullableStringValue(initialValue);
						case "Array<Int>": validateIntArrayLiteral(variable, initialValue, intArrayLengths);
						case _:
							if (isIntArrayPopCall(initialValue)) {
								Context.error("reflaxe.php Array<Int>.pop return values are not yet admitted", initialValue.pos);
							} else if (PhpStringClosureShape.isType(variable.t)) {
								validateStringClosure(initialValue, exceptionState);
							} else if (PhpStringClosureShape.isFunctionType(variable.t)) {
								Context.error("reflaxe.php supports only required unary String closures with read-only String captures", expression.pos);
							} else if (ownedClass(variable.t) == null) {
								Context.error("reflaxe.php supports only admitted scalar, Array<Int>, and source-owned object local bindings", expression.pos);
							} else {
								validateObjectValue(initialValue);
							}
					}
				}
			case TIf(condition, thenBranch, elseBranch):
				validateCondition(condition, intArrayLengths);
				validateStatement(thenBranch, intArrayLengths, exceptionState, false);
				if (elseBranch == null) {
					Context.error("reflaxe.php requires an else branch in the admitted semantic slice", expression.pos);
				} else {
					validateStatement(elseBranch, intArrayLengths, exceptionState, false);
				}
			case TWhile(condition, body, true):
				validateIntCondition(condition, intArrayLengths);
				validateStatement(body, intArrayLengths, exceptionState, false);
			case TWhile(_, _, false):
				Context.error("reflaxe.php does not yet support do-while loops", expression.pos);
			case TBinop(OpAssign, target, value):
				switch (target.expr) {
					case TField(receiver, FInstance(classRef, _, fieldRef))
						if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(fieldRef.get().type) == "String"):
						validateObjectValue(receiver);
						validateStringValue(value);
					case _: validateIntAssignment(expression, target, value, intArrayLengths, allowDirectArrayMutation);
				}
			case TBinop(OpAssignOp(_), _, _):
				Context.error("reflaxe.php does not yet support compound assignment", expression.pos);
			case TReturn(null):
			case TReturn(value):
				switch (TypeTools.toString(value.t)) {
					case "Int": validateIntValue(value, intArrayLengths);
					case "Bool": validateBoolValue(value);
					case "String": validateStringValue(value);
					case "Null<String>": validateNullableStringValue(value);
					case _:
						Context.error("reflaxe.php supports only Int, Bool, String, and Null<String> return expressions in the admitted semantic slice",
							value.pos);
				}
			case TTry(tryExpression, catches):
				validateHaxeExceptionTry(expression, tryExpression, catches, intArrayLengths, exceptionState);
			case TMeta(_, inner) | TParenthesis(inner):
				validateStatement(inner, intArrayLengths, exceptionState, allowDirectArrayMutation);
			case _:
				Context.error("reflaxe.php tracer does not support statement " + expression.expr.getName(), expression.pos);
		}
	}

	/** Validates one straight-line push and advances the exact local array length used by later bounds checks. */
	static function tryValidateIntArrayPush(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>, intArrayLengths:Map<Int, Int>,
			allowDirectArrayMutation:Bool):Bool {
		if (!isIntArrayPushTarget(target)) {
			return false;
		}
		if (!allowDirectArrayMutation) {
			Context.error("reflaxe.php Array<Int>.push is admitted only as a direct straight-line statement", call.pos);
			return true;
		}
		if (arguments.length != 1) {
			Context.error("reflaxe.php Array<Int>.push requires exactly one Int value", call.pos);
			return true;
		}
		final receiver = switch (target.expr) {
			case TField(value, _): value;
			case _: return false;
		}
		switch (receiver.expr) {
			case TLocal(variable) if (intArrayLengths.exists(variable.id)):
				validateIntValue(arguments[0], intArrayLengths);
				final length = intArrayLengths.get(variable.id);
				if (length == null) {
					Context.error("reflaxe.php Array<Int>.push requires a compiler-owned non-null Array<Int> local", call.pos);
				} else {
					intArrayLengths.set(variable.id, length + 1);
				}
			case _:
				Context.error("reflaxe.php Array<Int>.push requires a compiler-owned non-null Array<Int> local", call.pos);
		}
		return true;
	}

	/** Validates one straight-line pop and reduces the exact local array length used by later bounds checks. */
	static function tryValidateIntArrayPop(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>, intArrayLengths:Map<Int, Int>,
			allowDirectArrayMutation:Bool):Bool {
		if (!isIntArrayPopTarget(target)) {
			return false;
		}
		if (!allowDirectArrayMutation) {
			Context.error("reflaxe.php Array<Int>.pop is admitted only as a direct straight-line statement", call.pos);
			return true;
		}
		if (arguments.length != 0) {
			Context.error("reflaxe.php Array<Int>.pop does not accept arguments", call.pos);
			return true;
		}
		final receiver = switch (target.expr) {
			case TField(value, _): value;
			case _: return false;
		}
		switch (receiver.expr) {
			case TLocal(variable) if (intArrayLengths.exists(variable.id)):
				final length = intArrayLengths.get(variable.id);
				if (length == null || length <= 0) {
					Context.error("reflaxe.php Array<Int>.pop requires a compiler-proven non-empty Array<Int> local", call.pos);
				} else {
					intArrayLengths.set(variable.id, length - 1);
				}
			case _:
				Context.error("reflaxe.php Array<Int>.pop requires a compiler-owned non-null Array<Int> local", call.pos);
		}
		return true;
	}

	static function validateIntArrayLiteral(variable:TVar, initialValue:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch (initialValue.expr) {
			case TArrayDecl(values):
				for (value in values) {
					validateIntValue(value, intArrayLengths);
				}
				intArrayLengths.set(variable.id, values.length);
			case _:
				Context.error("reflaxe.php supports only direct Array<Int> literals in the admitted semantic slice", initialValue.pos);
		}
	}

	/** Validates one direct scalar or indexed assignment without widening the tracked Array ownership boundary. */
	static function validateIntAssignment(assignment:TypedExpr, target:TypedExpr, value:TypedExpr, intArrayLengths:Map<Int, Int>,
			allowDirectArrayMutation:Bool):Void {
		switch (target.expr) {
			case TLocal(variable) if (TypeTools.toString(variable.t) == "Int"):
				validateIntValue(value, intArrayLengths);
			case TArray(base, index):
				if (!allowDirectArrayMutation) {
					Context.error("reflaxe.php Array<Int> indexed assignment is admitted only as a direct straight-line statement", assignment.pos);
				} else {
					validateProvenIntArrayIndex(assignment, base, index, intArrayLengths);
					validateIntValue(value, intArrayLengths);
				}
			case _:
				Context.error("reflaxe.php supports assignment only to Int variables or proven Array<Int> indices in the admitted semantic slice",
					assignment.pos);
		}
	}

	static function validateCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):Void {
		switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)) if (classRef.get().module == "Sys" && fieldRef.get().name == "println" && arguments.length == 1):
				validateStringValue(arguments[0]);
			case TField(_, FStatic(classRef, fieldRef)) if (nativeGlobalName(classRef.get(), fieldRef.get()) != null):
				for (argument in arguments) {
					validateStringValue(argument);
				}
			case _:
				Context.error("reflaxe.php tracer supports only Sys.println or a typed @:phpGlobalFunction extern call with admitted String arguments",
					call.pos);
		}
	}

	static function validateStringValue(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TConst(TString(_)):
			case TLocal(variable) if (TypeTools.toString(variable.t) == "String"):
			case TBinop(OpAdd, left, right):
				if (TypeTools.toString(left.t) != "String" || TypeTools.toString(right.t) != "String") {
					Context.error("reflaxe.php String concatenation accepts only String operands; implicit coercion is not admitted", expression.pos);
				} else {
					validateStringValue(left);
					validateStringValue(right);
				}
			case TCall(target, arguments):
				switch (target.expr) {
					case TField(receiver, FInstance(classRef, _, fieldRef))
						if (isHaxeExceptionClass(classRef.get()) && fieldRef.get().name == "get_message" && arguments.length == 0):
						validateCaughtExceptionReceiver(receiver);
					case _:
						validateStaticApplicationStringCall(expression, target, arguments);
				}
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isHaxeExceptionClass(classRef.get())
				&& fieldRef.get().name == "message"):
				validateCaughtExceptionReceiver(receiver);
			case TField(receiver, FInstance(classRef, _, fieldRef))
				if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(fieldRef.get().type) == "String"):
				validateObjectValue(receiver);
			case TMeta(_, inner) | TParenthesis(inner):
				validateStringValue(inner);
			case _:
				Context.error("reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion",
					expression.pos);
		}
	}

	static function validateStringClosure(expression:TypedExpr, exceptionState:PhpExceptionValidationState):Void {
		final plan = PhpStringClosureShape.analyze(expression);
		if (plan == null) {
			Context.error("reflaxe.php supports only required unary String closures with read-only String captures", expression.pos);
			return;
		}
		for (argument in plan.functionData.args) {
			requireNonSuperglobalName(argument.v.name, expression.pos);
		}
		validateStatement(plan.functionData.expr, new Map<Int, Int>(), exceptionState, false);
	}

	static function validateHaxeExceptionTry(expression:TypedExpr, tryExpression:TypedExpr, catches:Array<{v:TVar, expr:TypedExpr}>,
			intArrayLengths:Map<Int, Int>, exceptionState:PhpExceptionValidationState):Void {
		if (exceptionState.tryCount != 0) {
			Context.error("reflaxe.php supports only one non-nested haxe.Exception try/catch per method", expression.pos);
		}
		if (catches.length != 1 || !isHaxeExceptionType(catches[0].v.t)) {
			Context.error("reflaxe.php supports exactly one haxe.Exception catch", expression.pos);
		}
		exceptionState.tryCount++;
		reserveMethodLocalName(catches[0].v.name, catches[0].expr, exceptionState);
		switch (tryExpression.expr) {
			case TBlock([throwExpression]):
				switch (throwExpression.expr) {
					case TThrow(value): validateHaxeExceptionThrow(value);
					case _:
						Context.error("reflaxe.php exception try blocks require one immediate haxe.Exception throw", tryExpression.pos);
				}
			case _:
				Context.error("reflaxe.php exception try blocks require one immediate haxe.Exception throw", tryExpression.pos);
		}
		validateStatement(catches[0].expr, intArrayLengths, exceptionState, false);
	}

	static function validateHaxeExceptionThrow(value:TypedExpr):Void {
		switch (value.expr) {
			case TNew(classRef, _, arguments) if (isHaxeExceptionClass(classRef.get()) && arguments.length == 1):
				validateStringValue(arguments[0]);
			case _:
				Context.error("reflaxe.php supports throwing only a new haxe.Exception with one admitted String message", value.pos);
		}
	}

	static function validateCaughtExceptionReceiver(receiver:TypedExpr):Void {
		switch (receiver.expr) {
			case TLocal(variable) if (isHaxeExceptionType(variable.t)):
			case _:
				Context.error("reflaxe.php reads exception messages only from the exact caught haxe.Exception local", receiver.pos);
		}
	}

	/**
		PHP variable names that always refer to request-wide state.

		Assigning to `$_SERVER` inside a function replaces the superglobal for the
		whole request, and a parameter with one of these names is a PHP compile
		error, so a Haxe local or parameter must not take one of these names.
	**/
	static final phpSuperglobalNames = [
		"GLOBALS",
		"_COOKIE",
		"_ENV",
		"_FILES",
		"_GET",
		"_POST",
		"_REQUEST",
		"_SERVER",
		"_SESSION"
	];

	static function requireNonSuperglobalName(name:String, position:Position):Void {
		if (phpSuperglobalNames.contains(name)) {
			Context.error("reflaxe.php cannot use " + name + " as a local or parameter name because PHP reserves $" + name + " as a superglobal", position);
		}
	}

	static function reserveMethodLocalName(name:String, expression:TypedExpr, exceptionState:PhpExceptionValidationState):Void {
		requireNonSuperglobalName(name, expression.pos);
		if (exceptionState.methodLocalNames.exists(name)) {
			Context.error("reflaxe.php requires unique method-local PHP names across Haxe lexical scopes", expression.pos);
		}
		exceptionState.methodLocalNames.set(name, true);
	}

	static function validateBoolValue(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TConst(TBool(_)):
			case TLocal(variable) if (TypeTools.toString(variable.t) == "Bool"):
			case TUnop(OpNot, _, value):
				validateBoolValue(value);
			case TBinop(OpBoolAnd | OpBoolOr, left, right):
				validateBoolValue(left);
				validateBoolValue(right);
			case TBinop(OpNotEq, left, right) if (isExactIntValue(left) && isExactIntValue(right)):
				validateIntValue(left, new Map<Int, Int>());
				validateIntValue(right, new Map<Int, Int>());
			case TBinop(OpNotEq, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				validateStringValue(left);
				validateStringValue(right);
			case TBinop(OpLt | OpLte | OpGt | OpGte, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				validateStringValue(left);
				validateStringValue(right);
			case TBinop(OpEq | OpNotEq, left, right):
				if (isExactBoolValue(left) && isExactBoolValue(right)) {
					validateBoolValue(left);
					validateBoolValue(right);
				} else if (isNullableStringLocal(left) && isNullLiteral(right)) {
					validateNullableStringNullCheck(expression, left, right);
				} else {
					Context.error("reflaxe.php equality requires exact Bool operands, exact Int operands for !=, or an exact Null<String> local compared with null",
						expression.pos);
				}
			case TCall(target, arguments):
				validateStaticApplicationBoolCall(expression, target, arguments);
			case TMeta(_, inner) | TParenthesis(inner):
				validateBoolValue(inner);
			case _:
				Context.error("reflaxe.php supports only Bool literals, Bool locals, logical negation, lazy Bool conjunction/disjunction, and source-owned static Bool calls",
					expression.pos);
		}
	}

	static function isExactBoolValue(expression:TypedExpr):Bool {
		return TypeTools.toString(expression.t) == "Bool" && !isNullLiteral(expression);
	}

	static function isExactIntValue(expression:TypedExpr):Bool {
		return TypeTools.toString(expression.t) == "Int" && !isNullLiteral(expression);
	}

	static function isExactStringValue(expression:TypedExpr):Bool {
		return TypeTools.toString(expression.t) == "String" && !isNullLiteral(expression);
	}

	static function validateNullableStringValue(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TConst(TNull | TString(_)):
			case TLocal(variable) if (isNullableStringType(variable.t)):
			case TCall(target, arguments):
				validateStaticApplicationNullableStringReturnCall(expression, target, arguments);
			case TMeta(_, inner) | TParenthesis(inner):
				validateNullableStringValue(inner);
			case _:
				Context.error("reflaxe.php nullable String values support only null, String literals, and exact Null<String> locals", expression.pos);
		}
	}

	static function validateStaticApplicationNullableStringReturnCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):Void {
		switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef))
				if (new PhpCompilerConfig().owns(classRef.get().pos)
					&& isRequiredNullableStringReturnField(classRef.get(), fieldRef.get())):
				if (arguments.length != 1) {
					Context.error("reflaxe.php nullable String return calls require exactly one argument", call.pos);
				} else {
					validateNullableStringValue(arguments[0]);
				}
			case _:
				Context.error("reflaxe.php supports only source-owned nullable String return calls in the admitted semantic slice", call.pos);
		}
	}

	static function validateNullableStringNullCheck(expression:TypedExpr, left:TypedExpr, right:TypedExpr):Void {
		if (isNullableStringLocal(left) && isNullLiteral(right)) {
			return;
		}
		Context.error("reflaxe.php nullable String checks require an exact Null<String> local on the left and null on the right", expression.pos);
	}

	static function validateIntValue(expression:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch (expression.expr) {
			case TConst(TInt(_)):
			case TLocal(variable) if (TypeTools.toString(variable.t) == "Int"):
			case TBinop(OpAdd, left, right):
				validateIntValue(left, intArrayLengths);
				validateIntValue(right, intArrayLengths);
			case TBinop(OpSub, left, right):
				validateIntValue(left, intArrayLengths);
				validateIntValue(right, intArrayLengths);
			case TBinop(OpMult, left, right):
				validateIntValue(left, intArrayLengths);
				validateIntValue(right, intArrayLengths);
			case TBinop(OpMod, left, right):
				final divisor = constantIntValue(right);
				if (TypeTools.toString(expression.t) != "Int"
					|| TypeTools.toString(left.t) != "Int"
					|| TypeTools.toString(right.t) != "Int"
					|| divisor == null
					|| divisor == 0) {
					Context.error("reflaxe.php Int remainder requires exact Int operands and a compiler-proven nonzero divisor", expression.pos);
				} else {
					validateIntValue(left, intArrayLengths);
					validateIntValue(right, intArrayLengths);
				}
			case TUnop(OpNeg, false, inner):
				if (TypeTools.toString(expression.t) != "Int" || TypeTools.toString(inner.t) != "Int") {
					Context.error("reflaxe.php Int negation requires an exact Int operand and result", expression.pos);
				} else {
					validateIntValue(inner, intArrayLengths);
				}
			case TArray(base, index):
				validateProvenIntArrayIndex(expression, base, index, intArrayLengths);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isStringClass(classRef.get()) && fieldRef.get().name == "length"):
				validateStringValue(receiver);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isArrayClass(classRef.get()) && fieldRef.get().name == "length"):
				validateProvenIntArrayLength(expression, receiver, intArrayLengths);
			case TCall(target, arguments):
				if (isIntArrayPushTarget(target)) {
					Context.error("reflaxe.php Array<Int>.push return values are not yet admitted", expression.pos);
				} else if (isStdIntDivisionCall(target, arguments)) {
					final operands = arguments.length == 1 ? intDivisionOperands(arguments[0]) : null;
					if (operands == null
						|| TypeTools.toString(operands.left.t) != "Int"
						|| TypeTools.toString(operands.right.t) != "Int"
						|| constantIntValue(operands.right) == null
						|| constantIntValue(operands.right) == 0) {
						Context.error("reflaxe.php Std.int division requires exact Int operands and a compiler-proven nonzero divisor", expression.pos);
					} else if (constantTruncatedIntDivisionValue(arguments[0]) == null && constantIntValue(operands.left) != null) {
						Context.error("reflaxe.php constant Int division must produce a signed 32-bit result", expression.pos);
					} else if (constantTruncatedIntDivisionValue(arguments[0]) == null) {
						validateIntValue(operands.left, intArrayLengths);
						validateIntValue(operands.right, intArrayLengths);
					}
				} else {
					validateStaticApplicationIntCall(expression, target, arguments, intArrayLengths);
				}
			case TMeta(_, inner):
				validateIntValue(inner, intArrayLengths);
			case TParenthesis(inner):
				validateIntValue(inner, intArrayLengths);
			case _:
				Context.error("reflaxe.php supports only admitted Int literals, locals, addition, subtraction, multiplication, division, remainder, negation, grouping, proven array reads, and source-owned calls",
					expression.pos);
		}
	}

	static function constantIntValue(expression:TypedExpr):Null<Int> {
		return switch (expression.expr) {
			case TConst(TInt(value)): value;
			case TBinop(OpAdd, left, right): constantIntBinaryValue(left, right, Add);
			case TBinop(OpSub, left, right): constantIntBinaryValue(left, right, Subtract);
			case TBinop(OpMult, left, right): constantIntBinaryValue(left, right, Multiply);
			case TBinop(OpMod, left, right): constantIntBinaryValue(left, right, Modulo);
			case TUnop(OpNeg, false, inner): constantIntNegatedValue(inner);
			case TMeta(_, inner) | TParenthesis(inner): constantIntValue(inner);
			case _: null;
		}
	}

	/** True when native PHP arithmetic cannot leave Haxe's signed 32-bit range. **/
	public static function isCompilerProvenInt32(expression:TypedExpr):Bool {
		return constantIntValue(expression) != null;
	}

	static function constantIntNegatedValue(expression:TypedExpr):Null<Int> {
		final value = constantIntValue(expression);
		if (value == null) {
			return null;
		}
		final result = -1.0 * value;
		return result < -2147483648.0 || result > 2147483647.0 ? null : Std.int(result);
	}

	static function constantIntBinaryValue(left:TypedExpr, right:TypedExpr, operation:ConstantIntOperation):Null<Int> {
		final leftValue = constantIntValue(left);
		final rightValue = constantIntValue(right);
		if (leftValue == null || rightValue == null) {
			return null;
		}
		if (operation == Modulo && rightValue == 0) {
			return null;
		}
		final result:Float = switch (operation) {
			case Add: leftValue * 1.0 + rightValue;
			case Subtract: leftValue * 1.0 - rightValue;
			case Multiply: leftValue * 1.0 * rightValue;
			case Modulo: leftValue % rightValue;
		}
		return result < -2147483648.0 || result > 2147483647.0 ? null : Std.int(result);
	}

	static function constantTruncatedIntDivisionValue(expression:TypedExpr):Null<Int> {
		final operands = intDivisionOperands(expression);
		if (operands == null) {
			return null;
		}
		if (TypeTools.toString(operands.left.t) != "Int" || TypeTools.toString(operands.right.t) != "Int") {
			return null;
		}
		final leftValue = constantIntValue(operands.left);
		final rightValue = constantIntValue(operands.right);
		if (leftValue == null || rightValue == null || rightValue == 0) {
			return null;
		}
		final result = leftValue * 1.0 / rightValue;
		return result < -2147483648.0 || result > 2147483647.0 ? null : Std.int(result);
	}

	/** True when an exact constant division is safe to emit as native PHP `intdiv`. **/
	public static function isCompilerProvenTruncatedIntDivision(expression:TypedExpr):Bool {
		return constantTruncatedIntDivisionValue(expression) != null;
	}

	static function intDivisionOperands(expression:TypedExpr):Null<PhpIntDivisionOperands> {
		return switch (expression.expr) {
			case TBinop(OpDiv, left, right): {left: left, right: right};
			case TMeta(_, inner) | TParenthesis(inner): intDivisionOperands(inner);
			case _: null;
		}
	}

	static function isStdIntTarget(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)): classRef.get().module == "Std" && fieldRef.get().name == "int";
			case _: false;
		}
	}

	static function isStdIntDivisionCall(target:TypedExpr, arguments:Array<TypedExpr>):Bool {
		return isStdIntTarget(target) && arguments.length == 1 && intDivisionOperands(arguments[0]) != null;
	}

	static function isStringClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "String";
	}

	static function isArrayClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "Array";
	}

	static function isIntArrayPushTarget(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FInstance(classRef, _, fieldRef)): isArrayClass(classRef.get()) && fieldRef.get().name == "push";
			case _: false;
		}
	}

	static function isIntArrayPopTarget(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FInstance(classRef, _, fieldRef)): isArrayClass(classRef.get()) && fieldRef.get().name == "pop";
			case _: false;
		}
	}

	static function isIntArrayPopCall(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TCall(target, _): isIntArrayPopTarget(target);
			case _: false;
		}
	}

	static function validateProvenIntArrayLength(read:TypedExpr, receiver:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch (receiver.expr) {
			case TLocal(variable) if (intArrayLengths.exists(variable.id)):
			case _:
				Context.error("reflaxe.php Array<Int> length requires a compiler-owned non-null Array<Int> local", read.pos);
		}
	}

	static function validateProvenIntArrayIndex(access:TypedExpr, base:TypedExpr, index:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch [base.expr, index.expr] {
			case [TLocal(variable), TConst(TInt(value))] if (intArrayLengths.exists(variable.id)):
				final length = intArrayLengths.get(variable.id);
				if (length == null || value < 0 || value >= length) {
					Context.error("reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant", access.pos);
				}
			case _:
				Context.error("reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant", access.pos);
		}
	}

	static function validateStaticApplicationIntCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>, intArrayLengths:Map<Int, Int>):Void {
		switch (target.expr) {
			case TField(_, FStatic(classRef, _)) if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(call.t) == "Int"):
				for (argument in arguments) {
					validateIntValue(argument, intArrayLengths);
				}
			case _:
				Context.error("reflaxe.php supports only source-owned static Int calls in the admitted semantic slice", call.pos);
		}
	}

	static function validateStaticApplicationStringCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):Void {
		switch (target.expr) {
			case TLocal(_) if (PhpStringClosureShape.isType(target.t) && TypeTools.toString(call.t) == "String"):
				if (arguments.length != 1) {
					Context.error("reflaxe.php String closures require exactly one String argument", call.pos);
				} else {
					validateStringValue(arguments[0]);
				}
			case TField(_, FStatic(classRef, _)) if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(call.t) == "String"):
				for (argument in arguments) {
					validateStringValue(argument);
				}
			case TField(receiver, FInstance(classRef, _, _)) if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(call.t) == "String"):
				validateObjectValue(receiver);
				for (argument in arguments) {
					validateStringValue(argument);
				}
			case _:
				Context.error("reflaxe.php supports only source-owned static String calls in the admitted semantic slice", call.pos);
		}
	}

	static function validateObjectValue(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TConst(TThis):
			case TLocal(variable) if (ownedClass(variable.t) != null):
			case TNew(classRef, _, arguments) if (new PhpCompilerConfig().owns(classRef.get().pos)):
				for (argument in arguments) {
					validateStringValue(argument);
				}
			case TMeta(_, inner) | TParenthesis(inner):
				validateObjectValue(inner);
			case _:
				Context.error("reflaxe.php supports only this, source-owned object locals, and source-owned construction", expression.pos);
		}
	}

	static function ownedClass(type:Type):Null<ClassType> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _):
				final classType = classRef.get();
				new PhpCompilerConfig().owns(classType.pos) ? classType : null;
			case _: null;
		}
	}

	static function isHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isHaxeExceptionClass(classRef.get());
			case _: false;
		}
	}

	static function isHaxeExceptionClass(classType:ClassType):Bool {
		return classType.pack.join(".") == "haxe" && classType.name == "Exception";
	}

	static function validateStaticApplicationBoolCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):Void {
		switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)) if (new PhpCompilerConfig().owns(classRef.get().pos) && TypeTools.toString(call.t) == "Bool"):
				if (isRequiredNullableStringBoolField(classRef.get(), fieldRef.get())) {
					if (arguments.length != 1) {
						Context.error("reflaxe.php nullable String Bool calls require exactly one argument", call.pos);
					} else {
						validateNullableStringValue(arguments[0]);
					}
				} else if (isRequiredIntBoolField(classRef.get(), fieldRef.get())) {
					for (argument in arguments) {
						validateIntValue(argument, new Map<Int, Int>());
					}
				} else if (isRequiredStringBoolField(classRef.get(), fieldRef.get())) {
					for (argument in arguments) {
						validateStringValue(argument);
					}
				} else {
					for (argument in arguments) {
						validateBoolValue(argument);
					}
				}
			case _:
				Context.error("reflaxe.php supports only source-owned static Bool calls in the admitted semantic slice", call.pos);
		}
	}

	static function hasRequiredNullableStringParameter(functionData:ClassFuncData):Bool {
		return functionData.args.length == 1 && isNullableStringType(functionData.args[0].type);
	}

	static function hasRequiredParameters(functionData:ClassFuncData, haxeType:String):Bool {
		if (functionData.args.length == 0) {
			return false;
		}
		for (argument in functionData.args) {
			if (TypeTools.toString(argument.type) != haxeType) {
				return false;
			}
		}
		return true;
	}

	static function isRequiredNullableStringBoolField(classType:ClassType, field:ClassField):Bool {
		final functionData = field.findFuncData(classType, true);
		return functionData != null && TypeTools.toString(functionData.ret) == "Bool" && hasRequiredNullableStringParameter(functionData);
	}

	static function isRequiredIntBoolField(classType:ClassType, field:ClassField):Bool {
		final functionData = field.findFuncData(classType, true);
		return functionData != null && TypeTools.toString(functionData.ret) == "Bool" && hasRequiredParameters(functionData, "Int");
	}

	static function isRequiredStringBoolField(classType:ClassType, field:ClassField):Bool {
		final functionData = field.findFuncData(classType, true);
		return functionData != null && TypeTools.toString(functionData.ret) == "Bool" && hasRequiredParameters(functionData, "String");
	}

	static function isRequiredNullableStringReturnField(classType:ClassType, field:ClassField):Bool {
		final functionData = field.findFuncData(classType, true);
		return functionData != null && isNullableStringType(functionData.ret) && hasRequiredNullableStringParameter(functionData);
	}

	static function isNullableStringType(type:Type):Bool {
		return TypeTools.toString(type) == "Null<String>";
	}

	static function isNullableStringLocal(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TLocal(variable): isNullableStringType(variable.t);
			case TMeta(_, inner) | TParenthesis(inner): isNullableStringLocal(inner);
			case _: false;
		}
	}

	static function isNullLiteral(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TConst(TNull): true;
			case TMeta(_, inner) | TParenthesis(inner): isNullLiteral(inner);
			case _: false;
		}
	}

	static function validateIntCondition(expression:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch (expression.expr) {
			case TBinop(OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right):
				validateIntValue(left, intArrayLengths);
				validateIntValue(right, intArrayLengths);
			case TMeta(_, inner) | TParenthesis(inner):
				validateIntCondition(inner, intArrayLengths);
			case _:
				Context.error("reflaxe.php supports only exact Int equality, inequality, and ordering conditions in the admitted semantic slice",
					expression.pos);
		}
	}

	static function validateCondition(expression:TypedExpr, intArrayLengths:Map<Int, Int>):Void {
		switch (expression.expr) {
			// Unwrap first. On a warm `haxe --wait` server, Haxe hands this
			// after-typing pass the cached tree of an unchanged module, which has
			// already been through its filters and gains TParenthesis around `if`
			// conditions. The Bool catch-all below must not see the wrapper.
			case TMeta(_, inner) | TParenthesis(inner):
				validateCondition(inner, intArrayLengths);
			case TBinop(OpEq | OpNotEq, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				validateStringValue(left);
				validateStringValue(right);
			case TBinop(OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right)
				if (TypeTools.toString(left.t) == "Int" && TypeTools.toString(right.t) == "Int"):
				validateIntCondition(expression, intArrayLengths);
			case _ if (TypeTools.toString(expression.t) == "Bool"):
				validateBoolValue(expression);
			case _:
				Context.error("reflaxe.php supports only admitted Int, String, and Bool conditions", expression.pos);
		}
	}
	#end
}
