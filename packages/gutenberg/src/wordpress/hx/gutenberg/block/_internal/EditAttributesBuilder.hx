package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;

/**
	Checks an attribute update, an object literal or a field selector with a
	value, and emits one native partial attribute object. Each value must
	already have its field's type: no `null`, no dynamically typed value, no
	implicit abstract conversion, and no type conversion or unchecked block in
	it, because WordPress stores exactly what the editor passes.
**/
@:allow(wordpress.hx.gutenberg.block._internal.InnerBlocksBuilder)
@:allow(wordpress.hx.gutenberg.block._internal.BlockVariations)
@:allow(wordpress.hx.gutenberg.block._internal.BlockTransforms)
class EditAttributesBuilder {
	public static function build(props:Expr, update:Expr, values:Array<Expr>):Expr {
		final attributesType = editAttributesType(Context.follow(Context.typeof(props)), props.pos);
		return switch update.expr {
			case EObjectDecl(fields): literalUpdate(props, attributesType, update, fields, values);
			case _: selectorUpdate(props, attributesType, update, values);
		};
	}

	/**
		`{minutes: 35, vegetarian: true}`: the literal itself is the native
		update. Haxe rejects a field given twice when it types the literal.
	**/
	static function literalUpdate(props:Expr, attributesType:ClassType, update:Expr, fields:Array<ObjectField>, values:Array<Expr>):Expr {
		if (values.length > 0) {
			Context.error("WPX6102: an object-literal attribute update takes no value argument; put each attribute in the object.", values[0].pos);
		}
		final checked:Array<ObjectField> = [
			for (entry in fields)
				{
					field: entry.field,
					expr: checkValue(attributesType, classField(attributesType, entry.field, entry.expr.pos), entry.expr),
					quotes: entry.quotes
				}
		];
		final object:Expr = {expr: EObjectDecl(checked), pos: update.pos};
		return macro @:pos(update.pos) wordpress.hx.gutenberg.block._internal.EditAttributesRuntime.apply($props, $object);
	}

	/** `attributes -> attributes.message` and one value. */
	static function selectorUpdate(props:Expr, attributesType:ClassType, selector:Expr, values:Array<Expr>):Expr {
		final selected = selectedField(selector);
		final field = classField(attributesType, selected.name, selected.position);
		if (values.length != 1) {
			Context.error('WPX6102: a selector update takes one value, as in EditAttributes.set(props, attributes -> attributes.${selected.name}, value), or use an object literal: EditAttributes.set(props, {${selected.name}: value}).',
				values.length == 0 ? selector.pos : values[1].pos);
		}
		final update:Expr = {
			expr: EObjectDecl([{field: selected.name, expr: checkValue(attributesType, field, values[0])}]),
			pos: selector.pos
		};
		return macro @:pos(selector.pos) wordpress.hx.gutenberg.block._internal.EditAttributesRuntime.apply($props, $update);
	}

	/**
		Rejects a value of the attribute `field` of `owner` that Haxe would let
		through only by unifying loosely, and returns it as
		`(value : FieldType)`, so the emitted literal is typed against the
		attribute class rather than against `{}`.
	**/
	static function checkValue(owner:ClassType, field:ClassField, value:Expr, label:String = "EditAttributes.set"):Expr {
		if (containsEnum(field.type)) {
			Context.error('WPX6106: ${label} cannot write the enum attribute ${field.name} yet: the editor would store the Haxe enum value, not its @:wpValue string.',
				value.pos);
		}
		// An unchecked conversion or block types as an unknown type, which the unification below would make the attribute's
		// type, whatever the value is. A checked conversion is refused too: it defers the check to run time.
		final unsafe = unsafeExpr(value);
		if (unsafe != null) {
			final expected = TypeTools.toString(field.type);
			Context.error('WPX6103: `${label}` sets `${field.name}` of `${typePath(owner)}` to `${written(value)}`, where `${written(unsafe)}` skips the type check, so the block could store a value that is not ${article(expected)} `${expected}`. Fix: Write ${article(expected)} `${expected}` value.',
				unsafe.pos);
		}
		checkStored(field, field.type, Context.typeExpr(value), value.pos, Context.getPosInfos(value.pos), false);
		return {expr: ECheckType(value, TypeTools.toComplexType(field.type)), pos: value.pos};
	}

	/**
		Rejects `stored`, a value of the attribute `field` typed from the value
		written at `written`, unless it has the type `expected`, and then each
		value written in it that it ends with: inside parentheses, metadata and
		type checks, in both branches of a conditional, in each case of a
		switch, as the last value of a block, in the body and the catches of a
		`try`, and, for an array attribute, in each item of an array literal or
		an array comprehension. A type check, `(x : T)`, types as `T` whatever
		`x` is, and a conditional takes the type of one of its branches, so a
		`null` or dynamically typed value there would pass the check of the
		whole value. Code that Haxe inlines into the value is checked by its
		type only, at `reported`, the position of the nearest written value
		around it.
	**/
	static function checkStored(field:ClassField, expected:Type, stored:TypedExpr, reported:Position, written:{min:Int, max:Int, file:String}, item:Bool):Void {
		final writtenHere = isWrittenIn(stored.pos, written);
		final position = writtenHere ? stored.pos : reported;
		final found:Null<String> = switch stored.expr {
			// `(null : String)` types the null as a String.
			case TConst(TNull): isNullable(expected) ? null : "null";
			case _ if ((isNullable(stored.t) && !isNullable(expected))
				|| !Context.unify(stored.t, expected)
				|| !sameAttributeType(stored.t, expected)): TypeTools.toString(stored.t);
			case _: null;
		};
		if (found != null) {
			final subject = item ? 'an item of attribute ${field.name}' : 'attribute ${field.name}';
			Context.error('WPX6103: ${subject} expects ${TypeTools.toString(expected)}, found ${found}.', position);
		}
		if (!writtenHere) {
			return;
		}
		final checkEnd = (end:TypedExpr) -> switch end.expr {
			// No value: the branch leaves the function, the loop or the code around it.
			case TThrow(_) | TReturn(_) | TBreak | TContinue:
			case _: checkStored(field, expected, end, position, written, item);
		};
		switch stored.expr {
			// A type check applies an abstract's `@:to` conversion as a call, whose result has the attribute's type.
			case TMeta({name: ":implicitCast"}, {expr: TCall(_, [converted])}):
				checkEnd(converted);
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null):
				checkEnd(inner);
			case TBlock(values) if (values.length > 0):
				checkEnd(values[values.length - 1]);
				final itemType = arrayItemType(expected);
				if (itemType != null) {
					for (entry in comprehensionItems(values)) {
						checkStored(field, itemType, entry, position, written, true);
					}
				}
			case TIf(_, then, otherwise):
				checkEnd(then);
				if (otherwise != null) {
					checkEnd(otherwise);
				}
			case TSwitch(_, cases, otherwise):
				for (entry in cases) {
					checkEnd(entry.expr);
				}
				if (otherwise != null) {
					checkEnd(otherwise);
				}
			case TTry(body, catches):
				checkEnd(body);
				for (entry in catches) {
					checkEnd(entry.expr);
				}
			case TArrayDecl(items):
				final itemType = arrayItemType(expected);
				if (itemType != null) {
					for (entry in items) {
						checkStored(field, itemType, entry, position, written, true);
					}
				}
			case _:
		}
	}

	/**
		The values that an array comprehension, `[for (...) value]`, adds:
		Haxe types it as a block that declares an empty array, pushes each
		value to it, and ends with it. None for another block.
	**/
	static function comprehensionItems(values:Array<TypedExpr>):Array<TypedExpr> {
		final array = switch [values[0].expr, values[values.length - 1].expr] {
			case [TVar(declared, {expr: TArrayDecl([])}), TLocal(result)] if (values.length > 1 && declared.id == result.id): declared;
			case _: return [];
		};
		final items:Array<TypedExpr> = [];
		function collect(expression:TypedExpr):Void {
			switch expression.expr {
				case TCall({expr: TField({expr: TLocal(target)}, FInstance(_, _, method))}, [item]) if (target.id == array.id && method.get().name == "push"):
					items.push(item);
				case _:
					TypedExprTools.iter(expression, collect);
			}
		}
		for (index in 1...values.length - 1) {
			collect(values[index]);
		}
		return items;
	}

	/** Whether `position` lies in the written value `written`, rather than in code that Haxe inlined from elsewhere. */
	static function isWrittenIn(position:Position, written:{min:Int, max:Int, file:String}):Bool {
		final infos = Context.getPosInfos(position);
		return infos.file == written.file && infos.min >= written.min && infos.max <= written.max;
	}

	/** `T` of `Array<T>`, seen through typedefs; null for another type. */
	static function arrayItemType(type:Type):Null<Type> {
		return switch Context.follow(type) {
			case TInst(reference, [itemType]) if (reference.toString() == "Array"): itemType;
			case _: null;
		};
	}

	/** `Null<T>`, seen through typedefs, monomorphs, and lazy types but not through other abstracts. */
	static function isNullable(type:Type):Bool {
		return switch type {
			case TAbstract(reference, [_]): final declaration = reference.get(); declaration.pack.length == 0 && declaration.name == "Null";
			case TMono(reference): final bound = reference.get(); bound != null && isNullable(bound);
			case TLazy(resolve): isNullable(resolve());
			case TType(_, _): isNullable(Context.follow(type, true));
			case _: false;
		};
	}

	/**
		The value's type is the attribute's type, apart from typedefs: no
		dynamically typed value (also as an array item), and no abstract that
		converts with `@:to`. An `Int` is accepted for a `Float` attribute;
		both are JSON numbers.
	**/
	static function sameAttributeType(value:Type, expected:Type):Bool {
		return switch [Context.follow(value), Context.follow(expected)] {
			case [TAbstract(actual, []), TAbstract(wanted, [])]: final left = actual.get(); final right = wanted.get(); (left.module == right.module
					&& left.name == right.name) || (left.module == "StdTypes" && left.name == "Int" && right.module == "StdTypes" && right.name == "Float");
			case [TInst(actual, actualParameters), TInst(wanted, wantedParameters)]:
				final left = actual.get();
				final right = wanted.get();
				left.module == right.module
				&& left.name == right.name
				&& actualParameters.length == wantedParameters.length
				&& [
					for (index in 0...actualParameters.length)
						sameAttributeType(actualParameters[index], wantedParameters[index])
				].indexOf(false) < 0;
			case _: false;
		};
	}

	/**
		The first type conversion (an `ECast` node) or unchecked block (an
		`EUntyped` node) in `expression`, which would let a value of another
		type through the type check; null without one.
	**/
	static function unsafeExpr(expression:Expr):Null<Expr> {
		return switch expression.expr {
			case ECast(_, _) | EUntyped(_): expression;
			case _:
				var found:Null<Expr> = null;
				ExprTools.iter(expression, inner -> found = found ?? unsafeExpr(inner));
				found;
		};
	}

	/** `expression` as written: Haxe prints a parenthesized type check, `("x" : T)`, with its parentheses twice. */
	static function written(expression:Expr):String {
		return switch expression.expr {
			case EParenthesis(inner = {expr: ECheckType(_, _)}): ExprTools.toString(inner);
			case _: ExprTools.toString(expression);
		};
	}

	static function article(typeName:String):String {
		return ~/^[AEIOUaeiou]/.match(typeName) ? "an" : "a";
	}

	/** Enum attributes travel as their `@:wpValue` strings, which the editor does not map yet. */
	static function containsEnum(type:Type):Bool {
		return switch Context.follow(type) {
			case TEnum(_, _): true;
			case TInst(_, parameters): Lambda.exists(parameters, containsEnum);
			case _: false;
		};
	}

	static function editAttributesType(type:Type, position:Position):ClassType {
		return switch type {
			case TInst(reference, [TInst(attributes, parameters)]):
				final props = reference.get();
				if (props.module != "wordpress.hx.gutenberg.block.EditProps" || props.name != "EditProps" || parameters.length != 0) {
					Context.error('WPX6101: EditAttributes.set expects EditProps<Attributes>, found ${TypeTools.toString(type)}.', position);
				}
				attributes.get();
			case _:
				Context.error('WPX6101: EditAttributes.set expects EditProps<Attributes>, found ${TypeTools.toString(type)}.', position);
		};
	}

	static function selectedField(selector:Expr):{final name:String; final position:Position;} {
		return switch selector.expr {
			case EFunction(_, fn):
				if (fn.args.length != 1) {
					Context.error("WPX6102: attribute selector must be a one-argument field-selection function.", selector.pos);
				}
				final parameter = fn.args[0].name;
				final body = unwrapReturn(fn.expr);
				switch body.expr {
					case EField({expr: EConst(CIdent(owner))}, name):
						if (owner != parameter) {
							Context.error("WPX6102: attribute selector must read from its own argument.", body.pos);
						}
						{name: name, position: body.pos};
					case _:
						Context.error("WPX6102: attribute selector must directly select one field, for example `attributes -> attributes.message`.", body.pos);
				}
			case _:
				Context.error("WPX6102: EditAttributes.set takes an object literal written in the call, as in EditAttributes.set(props, {count: 1}), or a field selector and a value, as in EditAttributes.set(props, attributes -> attributes.count, 1).",
					selector.pos);
		};
	}

	static function unwrapReturn(expression:Expr):Expr {
		return switch expression.expr {
			case EParenthesis(value) | EMeta(_, value): unwrapReturn(value);
			case EReturn(value): value == null ? expression : unwrapReturn(value);
			case EBlock([value]): unwrapReturn(value);
			case _: expression;
		};
	}

	static function classField(owner:ClassType, name:String, position:Position):ClassField {
		for (field in owner.fields.get()) {
			if (field.name == name && field.isPublic) {
				return field;
			}
		}
		return Context.error('WPX6102: ${typePath(owner)} has no public attribute field ${name}.', position);
	}

	/** `pack.Module` for a module's main type, `pack.Module.Type` for another type in that module. */
	static function typePath(owner:ClassType):String {
		final moduleName = owner.module.substr(owner.module.lastIndexOf(".") + 1);
		return moduleName == owner.name ? owner.module : owner.module + "." + owner.name;
	}
}
#end
