package reflaxe.php.compiler;

#if macro
import haxe.macro.Expr.Binop;
import haxe.macro.Type;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordType;
#end

/**
	What the code has checked about the numbers and list lengths of a method,
	at the place that is being lowered.

	Haxe gives null for an element outside a list, where PHP writes a warning,
	and PHP throws where Haxe divides by zero. So an element read or a divisor
	that is known only at run time compiles where the code before it shows
	that it is safe:

	```
	if (names.length == 0) return "";
	return names[0];
	```

	This only remembers what cannot stop being true: a fact about a local that
	the method never assigns again, about the length of such a list (a list
	that no code shortens can only grow), and about a record's field, which is
	final. A fact holds in the branch, the rest of the block or the loop body
	that its condition guards; the lowerer takes `snapshot` before it enters
	one and gives it to `restore` after.
**/
class PhpProvenBounds {
	#if macro
	// Locals that the method assigns again, and lists it takes elements from, by id.
	final changed:Map<Int, Bool>;
	final shortened:Map<Int, Bool>;

	// What a local of Haxe's typer stands for, such as the subject of a switch, by id.
	final subjects:Map<Int, TypedExpr> = [];

	// By key: the smallest value a number can have, and whether it is surely not 0.
	var least:Map<String, Int> = [];
	var notZero:Map<String, Bool> = [];

	// "index<length", for each number that is surely below a length.
	var below:Map<String, Bool> = [];

	public function new(changed:Map<Int, Bool>, shortened:Map<Int, Bool>) {
		this.changed = changed;
		this.shortened = shortened;
	}

	public function snapshot():{least:Map<String, Int>, notZero:Map<String, Bool>, below:Map<String, Bool>} {
		return {least: least.copy(), notZero: notZero.copy(), below: below.copy()};
	}

	public function restore(earlier:{least:Map<String, Int>, notZero:Map<String, Bool>, below:Map<String, Bool>}):Void {
		least = earlier.least;
		notZero = earlier.notZero;
		below = earlier.below;
	}

	/** Remembers the value of a local that Haxe's typer made. **/
	public function setSubject(variable:TVar, value:TypedExpr):Void {
		subjects.set(variable.id, value);
	}

	/** Remembers what the first value of a local says about it: the least number of elements of a list, or an Int. **/
	public function setLocal(variable:TVar, value:TypedExpr):Void {
		final key = listKey(variable);
		if (key != null) {
			raise(key, leastLength(value));
		} else if (PhpHaxeTypes.classify(variable.t) == HaxeInt) {
			compare({expr: TLocal(variable), pos: value.pos, t: variable.t}, OpEq, value);
		}
	}

	/** Remembers the values of the index of `for (index in start...end)`. **/
	public function setIndex(index:TVar, start:TypedExpr, end:TypedExpr):Void {
		final from = atLeast(start);
		final key = "value" + index.id;
		if (from != null) {
			raise(key, from);
		}
		final limit = keyOf(end);
		if (limit != null) {
			below.set(key + "<" + limit, true);
		}
	}

	/** Remembers what follows from a condition that is true, or false when `holds` is false. **/
	public function learn(condition:TypedExpr, holds:Bool):Void {
		switch (condition.expr) {
			case TMeta(_, inner) | TParenthesis(inner):
				learn(inner, holds);
			case TUnop(OpNot, _, inner):
				learn(inner, !holds);
			case TBinop(OpBoolAnd, left, right) if (holds):
				learn(left, true);
				learn(right, true);
			case TBinop(OpBoolOr, left, right) if (!holds):
				learn(left, false);
				learn(right, false);
			case TBinop(operation = OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right):
				final known = holds ? operation : opposite(operation);
				compare(left, known, right);
				compare(right, turned(known), left);
			case _:
		}
	}

	/** The smallest value an Int surely has, or null when nothing is known. **/
	public function atLeast(value:TypedExpr):Null<Int> {
		final constant = PhpTypedAstLowerer.constantIntValue(value);
		if (constant != null) {
			return constant;
		}
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): atLeast(inner);
			case TLocal(variable) if (subjects.exists(variable.id)): atLeast(subjects.get(variable.id));
			case TField(list, FInstance(classRef, _, fieldRef)) if (PhpForLoopShape.isArrayClass(classRef.get())
				&& fieldRef.get().name == "length"):
				leastLength(list);
			case TField(_, FInstance(_.get() => {
				pack: [],
				name: "String"
			}, _, _.get() => {name: "length"})): final key = keyOf(value); key != null && least.exists(key) ? least.get(key) : 0;
			case TBinop(OpMod, number, divisor): final from = atLeast(number); from != null && from >= 0 && isNotZero(divisor) ? 0 : null;
			case _:
				final key = keyOf(value);
				key == null ? null : least.get(key);
		}
	}

	public function isNotZero(value:TypedExpr):Bool {
		final constant = PhpTypedAstLowerer.constantIntValue(value);
		if (constant != null) {
			return constant != 0;
		}
		final from = atLeast(value);
		final key = keyOf(value);
		return (from != null && from > 0) || (key != null && notZero.exists(key));
	}

	/** Whether `list[index]` surely is an element of the list. **/
	public function isInside(list:TypedExpr, index:TypedExpr):Bool {
		final length = leastLength(list);
		final constant = PhpTypedAstLowerer.constantIntValue(index);
		if (constant != null) {
			return constant >= 0 && constant < length;
		}
		if (fromEnd(list, index) != null || isRemainder(list, index, length)) {
			return true;
		}
		final from = atLeast(index);
		final key = keyOf(index);
		final limit = lengthKey(list);
		return from != null && from >= 0 && key != null && limit != null && below.exists(key + "<" + limit);
	}

	/** The 1 of `names[names.length - 1]`, when the list surely has so many elements; null for any other index. **/
	public function fromEnd(list:TypedExpr, index:TypedExpr):Null<Int> {
		return switch (withoutParentheses(index).expr) {
			case TBinop(OpSub, length, count): final back = PhpTypedAstLowerer.constantIntValue(count); final key = lengthKey(list); back != null && back >= 1 && back <= leastLength(list) && key != null && keyOf(length) == key ? back : null;
			case _: null;
		}
	}

	/** Whether an index is `number % 3` of a list with 3 elements or more, or `number % names.length`, for a number that surely is 0 or more. **/
	function isRemainder(list:TypedExpr, index:TypedExpr, length:Int):Bool {
		return switch (withoutParentheses(index).expr) {
			case TBinop(OpMod, number, divisor):
				final from = atLeast(number);
				final count = PhpTypedAstLowerer.constantIntValue(divisor);
				final key = lengthKey(list);
				from != null
				&& from >= 0
				&& length > 0
				&& (count == null ? key != null && keyOf(divisor) == key : count > 0 && count <= length);
			case _: false;
		}
	}

	/** The number of elements a list surely has. **/
	function leastLength(list:TypedExpr):Int {
		return switch (withoutParentheses(list).expr) {
			case TArrayDecl(values): values.length;
			case TLocal(variable): final key = listKey(variable); key != null && least.exists(key) ? least.get(key) : 0;
			case TCall(target = {expr: TField(copied, _)}, []) if (PhpListSharing.isCopy(target)): leastLength(copied);
			// Text always has a part before the first separator.
			case TCall({expr: TField(_, FInstance(_.get() => {pack: [], name: "String"}, _, _.get() => {name: "split"}))},
				[_.expr => TConst(TString(separator))])
				if (separator != ""): 1;
			case _: 0;
		}
	}

	/** `value operation limit` is true. **/
	function compare(value:TypedExpr, operation:Binop, limit:TypedExpr):Void {
		final key = keyOf(value);
		if (key == null) {
			return;
		}
		final from = atLeast(limit);
		switch (operation) {
			case OpEq:
				if (from != null) {
					raise(key, from);
				}
				if (isNotZero(limit)) {
					notZero.set(key, true);
				}
			case OpGte if (from != null):
				raise(key, from);
			case OpGt if (from != null && from < 2147483647):
				raise(key, from + 1);
			case OpNotEq:
				final other = PhpTypedAstLowerer.constantIntValue(limit);
				if (other == 0) {
					notZero.set(key, true);
				}
				if (other != null && other < 2147483647 && atLeast(value) == other) {
					raise(key, other + 1);
				}
			case OpLt | OpLte:
				final most = PhpTypedAstLowerer.constantIntValue(limit);
				if (most != null && (most < 0 || (most == 0 && operation == OpLt))) {
					notZero.set(key, true);
				}
				final other = keyOf(limit);
				// A list on the left could have grown when its length is read again.
				if (operation == OpLt && other != null && !StringTools.startsWith(key, "length")) {
					below.set(key + "<" + other, true);
				}
			case _:
		}
	}

	function raise(key:String, value:Int):Void {
		final known = least.get(key);
		if (known == null || known < value) {
			least.set(key, value);
		}
	}

	/** A name for a number whose facts stay true: a local, the length of a list or text, or a record's field. Null for any other. **/
	function keyOf(value:TypedExpr):Null<String> {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): keyOf(inner);
			case TLocal(variable) if (subjects.exists(variable.id)): keyOf(subjects.get(variable.id));
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeInt && !changed.exists(variable.id)): "value" + variable.id;
			case TField(list, FInstance(classRef, _, fieldRef)) if (PhpForLoopShape.isArrayClass(classRef.get())
				&& fieldRef.get().name == "length"):
				lengthKey(list);
			case TField(text, FInstance(_.get() => {pack: [], name: "String"}, _, _.get() => {name: "length"})):
				switch (withoutParentheses(text).expr) {
					case TLocal(variable) if (!changed.exists(variable.id)): "length" + variable.id;
					case _: null;
				}
			case TField(record, FAnon(fieldRef) | FInstance(_, _, fieldRef)):
				switch (withoutParentheses(record).expr) {
					case TLocal(variable) if (!changed.exists(variable.id) && PhpHaxeTypes.record(variable.t).match(Record(_))): "field"
						+ variable.id
						+ "."
						+ fieldRef.get().name;
					case _: null;
				}
			case _: null;
		}
	}

	function lengthKey(list:TypedExpr):Null<String> {
		return switch (withoutParentheses(list).expr) {
			case TLocal(variable): listKey(variable);
			case _: null;
		}
	}

	function listKey(variable:TVar):Null<String> {
		return PhpHaxeTypes.listElement(variable.t) == null
			|| changed.exists(variable.id)
			|| shortened.exists(variable.id) ? null : "length" + variable.id;
	}

	static function opposite(operation:Binop):Binop {
		return switch (operation) {
			case OpEq: OpNotEq;
			case OpNotEq: OpEq;
			case OpLt: OpGte;
			case OpLte: OpGt;
			case OpGt: OpLte;
			case OpGte: OpLt;
			case other: other;
		}
	}

	/** The operation of `right ? left` that says the same as `left ? right`. **/
	static function turned(operation:Binop):Binop {
		return switch (operation) {
			case OpLt: OpGt;
			case OpLte: OpGte;
			case OpGt: OpLt;
			case OpGte: OpLte;
			case other: other;
		}
	}

	static function withoutParentheses(value:TypedExpr):TypedExpr {
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): withoutParentheses(inner);
			case _: value;
		}
	}
	#end
}
