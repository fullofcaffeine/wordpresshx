package reflaxe.php.compiler;

#if macro
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordType;

typedef PhpStringComprehensionPlan = {
	/** The comprehension's variable, bound to each element in turn. **/
	final variable:TVar;

	/** The Array<String> value, or the list of records, the comprehension reads. **/
	final source:TypedExpr;

	/** The String written for each element. **/
	final body:TypedExpr;

	/** Locals of the enclosing code that the body reads, ordered by name. **/
	final captures:Array<TVar>;
}
#end

/**
	Recognizes an array comprehension `[for (name in values) text]` that
	reads an Array<String> value, or a list of records (an `Array<Record>`,
	see PhpHaxeTypes.record), and writes a String for each element.

	The Haxe 4.3 typer has already turned the comprehension into a loop:

	```
	{
		var result = [];
		{
			var index = 0;
			var copy = values; // only when values is not a local
			while (index < copy.length) {
				var name = copy[index];
				++index;
				result.push(text);
			}
		}
		result;
	}
	```

	The typer names `result`, `index`, and `copy` with a backtick, which
	source code cannot write. This class accepts exactly that tree, so a
	hand-written loop or a guard (`[for (x in xs) if (c) x]`) is not
	mistaken for one.

	The body is an expression, and no admitted expression in a loop assigns a
	local (PhpTypedAstLowerer refuses `++` there) or changes an array. Each local the body reads therefore keeps one value for
	the whole loop, so a PHP closure may copy it, and reading `copy.length`
	and `copy[index]` on each step sees the same elements as one pass over
	the array. Only String, Bool, Int, Array<String>, record, and
	list-of-records locals may be read (an Array<String> or a list by a
	comprehension inside the text, a record by reading its fields); `this`
	and function expressions are rejected. A record and a list of records,
	like an Array<String>, are PHP arrays that admitted code never changes,
	so the closure's copy is exact.
**/
class PhpStringComprehensionShape {
	#if macro
	static inline final GENERATED = "`";

	public static function analyze(expression:TypedExpr):Null<PhpStringComprehensionPlan> {
		return switch (unwrap(expression).expr) {
			case TBlock([
				{expr: TVar(result, {expr: TArrayDecl([])})},
				{expr: TBlock(loop)},
				{expr: TLocal(returned)}
			]) if (result.name == GENERATED && returned.id == result.id):
				analyzeLoop(loop, result);
			case _: null;
		}
	}

	static function analyzeLoop(loop:Array<TypedExpr>, result:TVar):Null<PhpStringComprehensionPlan> {
		if (loop.length == 0) {
			return null;
		}
		final index = switch (loop[0].expr) {
			case TVar(variable, {expr: TConst(TInt(0))}) if (variable.name == GENERATED): variable;
			case _: return null;
		}
		var copy:Null<TVar> = null;
		var source:Null<TypedExpr> = null;
		var whileLoop:Null<TypedExpr> = null;
		switch (loop) {
			case [_, {expr: TVar(variable, initialValue)}, last] if (variable.name == GENERATED && initialValue != null):
				copy = variable;
				source = initialValue;
				whileLoop = last;
			case [_, last]:
				whileLoop = last;
			case _:
				return null;
		}
		final array = switch (whileLoop.expr) {
			case TWhile(condition, body, true):
				final array = lengthBound(condition, index);
				if (array == null) {
					return null;
				}
				array;
			case _: return null;
		}
		if (copy == null) {
			// Without a copy, the loop reads the source local itself.
			source = array.expression;
		} else if (array.variable.id != copy.id) {
			return null;
		}
		final step = switch (whileLoop.expr) {
			case TWhile(_, body, true): unwrap(body);
			case _: return null;
		}
		final generatedIds = [result.id, index.id].concat(copy == null ? [] : [copy.id]);
		final statements = switch (step.expr) {
			case TBlock(statements) if (statements.length == 3): statements;
			case _: return null;
		}
		// Haxe keeps the parentheses of `[for (x in xs) (text)]` around the push.
		return switch [statements[0].expr, statements[1].expr, unwrap(statements[2]).expr] {
			case [
				TVar(variable, {expr: TArray({expr: TLocal(read)}, {expr: TLocal(readIndex)})}),
				TUnop(OpIncrement, false, {expr: TLocal(incremented)}),
				TCall({expr: TField({expr: TLocal(target)}, FInstance(_.get() => arrayClass, _, _.get() => push))}, [text])
			]
				if (read.id == array.variable.id
					&& readIndex.id == index.id
					&& incremented.id == index.id
					&& target.id == result.id
					&& isArrayClass(arrayClass)
					&& push.name == "push"
					&& (isStringLoop(variable, source) || isRecordLoop(variable, source))
					&& PhpHaxeTypes.classify(text.t) == HaxeString):
				final captures = bodyCaptures(text, variable, generatedIds);
				captures == null ? null : {
					variable: variable,
					source: source,
					body: text,
					captures: captures
				};
			case _: null;
		}
	}

	static function isStringLoop(variable:TVar, source:TypedExpr):Bool {
		return PhpHaxeTypes.classify(variable.t) == HaxeString && PhpHaxeTypes.classify(source.t) == HaxeStringArray;
	}

	/** A loop over a list of records whose variable is a record with exactly the list's fields. **/
	static function isRecordLoop(variable:TVar, source:TypedExpr):Bool {
		final element = PhpHaxeTypes.listElement(source.t);
		return switch [
			PhpHaxeTypes.record(variable.t),
			element == null ? NotRecord : PhpHaxeTypes.record(element)
		] {
			case [Record(variableFields), Record(elementFields)]: PhpHaxeTypes.sameRecordFields(variableFields,
					elementFields) && recordClassName(variable.t) == recordClassName(element);
			case _: false;
		}
	}

	/** The module and name of a record class, or null for a structure. **/
	static function recordClassName(type:Type):Null<String> {
		final recordClass = PhpHaxeTypes.recordClassOf(type);
		return recordClass == null ? null : recordClass.module + "." + recordClass.name;
	}

	/** An `Array<Record>`: a list of records. **/
	static function isRecordList(type:Type):Bool {
		final element = PhpHaxeTypes.listElement(type);
		return element != null && PhpHaxeTypes.record(element).match(Record(_));
	}

	/** The array local and its expression in `index < array.length`, or null for any other condition. **/
	static function lengthBound(condition:TypedExpr, index:TVar):Null<{variable:TVar, expression:TypedExpr}> {
		return switch (unwrap(condition).expr) {
			case TBinop(OpLt, {expr: TLocal(compared)},
				{
					expr: TField(arrayExpression = {expr: TLocal(array)}, FInstance(_.get() => arrayClass, _, _.get() => length))
				}) if (compared.id == index.id && isArrayClass(arrayClass) && length.name == "length"):
					{variable: array, expression: arrayExpression};
			case _: null;
		}
	}

	/** The locals of the enclosing code that `body` reads, or null when it reads one this slice cannot copy. **/
	static function bodyCaptures(body:TypedExpr, variable:TVar, generatedIds:Array<Int>):Null<Array<TVar>> {
		final declared:Map<Int, Bool> = [variable.id => true];
		final captures:Map<Int, TVar> = [];
		if (!visit(body, declared, captures, generatedIds)) {
			return null;
		}
		final ordered = [for (capture in captures) capture];
		ordered.sort(compareVariables);
		return ordered;
	}

	static function visit(expression:TypedExpr, declared:Map<Int, Bool>, captures:Map<Int, TVar>, generatedIds:Array<Int>):Bool {
		return switch (expression.expr) {
			case TFunction(_) | TConst(TThis): false;
			case TVar(variable, initialValue):
				final initialValid = initialValue == null || visit(initialValue, declared, captures, generatedIds);
				declared.set(variable.id, true);
				initialValid;
			case TLocal(local):
				if (generatedIds.contains(local.id)) {
					false;
				} else if (declared.exists(local.id)) {
					true;
				} else {
					switch (PhpHaxeTypes.classify(local.t)) {
						case HaxeString | HaxeBool | HaxeInt | HaxeStringArray:
							captures.set(local.id, local);
							true;
						case HaxeOtherType if (PhpHaxeTypes.record(local.t).match(Record(_)) || isRecordList(local.t)):
							captures.set(local.id, local);
							true;
						case _: false;
					}
				}
			case _:
				var valid = true;
				TypedExprTools.iter(expression, child -> {
					if (valid && !visit(child, declared, captures, generatedIds)) {
						valid = false;
					}
				});
				valid;
		}
	}

	static function unwrap(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): unwrap(inner);
			case _: expression;
		}
	}

	static function isArrayClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "Array";
	}

	static function compareVariables(left:TVar, right:TVar):Int {
		return left.name < right.name ? -1 : left.name > right.name ? 1 : left.id - right.id;
	}
	#end
}
