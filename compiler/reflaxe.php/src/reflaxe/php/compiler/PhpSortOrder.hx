package reflaxe.php.compiler;

#if macro
import haxe.macro.Expr.Binop;
import haxe.macro.Type;

/** One value that a comparison sorts by, such as `card.count`, and its direction. **/
typedef PhpSortKey = {
	/** The value as text, with `#` for the element (see PhpSortOrder.valueText); `#` alone is the element itself. **/
	final value:String;

	final descending:Bool;
}
#end

/**
	Reads the order that a comparison `(a, b) -> ...` sorts by.

	Two sorts give the same result only when the comparison is an order: it
	gives 0 for equal elements, the opposite when the two are exchanged, and
	never puts a before b, b before c and c before a. Many are not, such as
	`a.count > b.count ? 1 : -1`, and the result then depends on which pairs a
	sort happens to compare. So this accepts only a comparison that it can
	show to be an order: one that compares the same values of both elements
	(`a.count` with `b.count`), and decides by the first that differs.

	It tries each combination of less, equal and more for those values, so
	any way of writing the choice is accepted.
**/
class PhpSortOrder {
	#if macro
	static inline final MOST_VALUES = 4;

	final left:TVar;
	final right:TVar;
	final values:Array<String> = [];

	function new(left:TVar, right:TVar) {
		this.left = left;
		this.right = right;
	}

	/** The values a comparison sorts by, the most important first, or null when it is not surely an order. **/
	public static function analyze(left:TVar, right:TVar, result:TypedExpr):Null<Array<PhpSortKey>> {
		final order = new PhpSortOrder(left, right);
		if (!order.collect(result) || order.values.length == 0 || order.values.length > MOST_VALUES) {
			return null;
		}
		return order.byFirstDifference(result, order.values, []);
	}

	/**
		The order among `open` values when the others are equal: the first of
		them that alone decides each time it differs, then the rest.
	**/
	function byFirstDifference(result:TypedExpr, open:Array<String>, equal:Array<String>):Null<Array<PhpSortKey>> {
		final cases = combinations(open, [for (value in equal) value => 0]);
		if (Lambda.foreach(cases, signs -> number(result, signs) == 0)) {
			return [];
		}
		for (value in open) {
			for (direction in [1, -1]) {
				if (Lambda.foreach(cases, signs -> signs.get(value) == 0 || number(result, signs) == signs.get(value) * direction)) {
					final rest = byFirstDifference(result, open.filter(other -> other != value), equal.concat([value]));
					if (rest == null) {
						return null;
					}
					final key:PhpSortKey = {value: value, descending: direction == -1};
					return [key].concat(rest);
				}
			}
		}
		return null;
	}

	static function combinations(open:Array<String>, known:Map<String, Int>):Array<Map<String, Int>> {
		var all = [known];
		for (value in open) {
			final next:Array<Map<String, Int>> = [];
			for (signs in all) {
				for (sign in [-1, 0, 1]) {
					final more = signs.copy();
					more.set(value, sign);
					next.push(more);
				}
			}
			all = next;
		}
		return all;
	}

	/** Lists the values the comparison compares. False when it does anything else. **/
	function collect(result:TypedExpr):Bool {
		return switch (result.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]) | TUnop(OpNeg | OpNot, _, inner): collect(inner);
			case TConst(TInt(_) | TBool(_)): true;
			case TIf(condition, thenBranch, elseBranch): elseBranch != null && collect(condition) && collect(thenBranch) && collect(elseBranch);
			case TBinop(OpBoolAnd | OpBoolOr, first, second): collect(first) && collect(second);
			case TBinop(OpSub | OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, first, second):
				final compared = comparedValue(first, second);
				if (compared != null && !values.contains(compared.value)) {
					values.push(compared.value);
				}
				compared != null;
			case _: false;
		}
	}

	/** The sign of the number the comparison gives when the values compare as `signs` says. **/
	function number(result:TypedExpr, signs:Map<String, Int>):Int {
		return switch (result.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]): number(inner, signs);
			case TConst(TInt(value)): sign(value);
			case TUnop(OpNeg, _, inner): -number(inner, signs);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null): number(holds(condition, signs) ? thenBranch : elseBranch, signs);
			case TBinop(OpSub, first, second): compared(first, second, signs);
			case _: 0;
		}
	}

	function holds(condition:TypedExpr, signs:Map<String, Int>):Bool {
		return switch (condition.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]): holds(inner, signs);
			case TConst(TBool(value)): value;
			case TUnop(OpNot, _, inner): !holds(inner, signs);
			case TBinop(OpBoolAnd, first, second): holds(first, signs) && holds(second, signs);
			case TBinop(OpBoolOr, first, second): holds(first, signs) || holds(second, signs);
			case TBinop(operation, first, second):
				final difference = compared(first, second, signs);
				switch (operation) {
					case OpEq: difference == 0;
					case OpNotEq: difference != 0;
					case OpLt: difference < 0;
					case OpLte: difference <= 0;
					case OpGt: difference > 0;
					case _: difference >= 0;
				}
			case _: false;
		}
	}

	function compared(first:TypedExpr, second:TypedExpr, signs:Map<String, Int>):Int {
		final value = comparedValue(first, second);
		final difference = value == null ? null : signs.get(value.value);
		return value == null || difference == null ? 0 : value.turned ? -difference : difference;
	}

	/** The value of an element that both sides read, one of the left element and one of the right. `turned` when the right one comes first. **/
	function comparedValue(first:TypedExpr, second:TypedExpr):Null<{value:String, turned:Bool}> {
		final straight = valueText(first, left);
		if (straight != null && straight == valueText(second, right)) {
			return {value: straight, turned: false};
		}
		final turned = valueText(first, right);
		return turned != null && turned == valueText(second, left) ? {value: turned, turned: true} : null;
	}

	/**
		A value as text that is the same for the same code, with `#` for
		`element`, or null for one that reads the other element, or that has
		no part of the element in it.
	**/
	function valueText(value:TypedExpr, element:TVar):Null<String> {
		final text = textOf(value, element);
		return text != null && text.indexOf("#") != -1 ? text : null;
	}

	function textOf(value:TypedExpr, element:TVar):Null<String> {
		return switch (value.expr) {
			case TParenthesis(inner) | TMeta(_, inner) | TBlock([inner]): textOf(inner, element);
			case TLocal(variable): variable.id == element.id ? "#" : variable.id == left.id
					|| variable.id == right.id ? null : "$" + variable.id;
			case TConst(TInt(number)): Std.string(number);
			// The length says where the text ends, so that no text looks like other code.
			case TConst(TString(text)): "'" + text.length + ":" + StringTools.replace(text, "#", "\\h") + "'";
			case TField(receiver, FInstance(_, _, fieldRef) | FAnon(fieldRef)): joined([receiver], element, "." + fieldRef.get().name);
			case TField(_, FStatic(classRef, fieldRef)): classRef.toString() + "." + fieldRef.get().name;
			case TCall(target, arguments): joined([target].concat(arguments), element, "()");
			case TArray(list, index): joined([list, index], element, "[]");
			case TUnop(OpNeg, _, inner): joined([inner], element, "-");
			case TBinop(operation, first, second) if (!isAssignment(operation)): joined([first, second], element, operation.getName());
			case _: null;
		}
	}

	function joined(parts:Array<TypedExpr>, element:TVar, name:String):Null<String> {
		final texts:Array<String> = [];
		for (part in parts) {
			final text = textOf(part, element);
			if (text == null) {
				return null;
			}
			texts.push(text);
		}
		return name + "(" + texts.join(",") + ")";
	}

	static function isAssignment(operation:Binop):Bool {
		return operation.match(OpAssign | OpAssignOp(_));
	}

	static function sign(value:Int):Int {
		return value < 0 ? -1 : value > 0 ? 1 : 0;
	}
	#end
}
