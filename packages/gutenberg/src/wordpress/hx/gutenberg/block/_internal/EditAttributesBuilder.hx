package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import wordpress.hx.build._internal.ClosedSet;

/**
	Checks an attribute update, an object literal or a field selector with a
	value, and emits one native partial attribute object. Each value must
	already have its field's type: no `null`, no dynamically typed value, no
	implicit abstract conversion, and no type conversion or unchecked block in
	it, because WordPress stores exactly what the editor passes.
**/
/** Where an attribute value is written, and the locals that it declares. */
private typedef WrittenValue = {
	final file:String;
	final min:Int;
	final max:Int;
	final declared:Array<Int>;
}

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
		return apply(props, attributesType, checked, update.pos);
	}

	/** `attributes -> attributes.message` and one value. */
	static function selectorUpdate(props:Expr, attributesType:ClassType, selector:Expr, values:Array<Expr>):Expr {
		final selected = selectedField(selector);
		final field = classField(attributesType, selected.name, selected.position);
		if (values.length != 1) {
			Context.error('WPX6102: a selector update takes one value, as in EditAttributes.set(props, attributes -> attributes.${selected.name}, value), or use an object literal: EditAttributes.set(props, {${selected.name}: value}).',
				values.length == 0 ? selector.pos : values[1].pos);
		}
		return apply(props, attributesType, [{field: selected.name, expr: checkValue(attributesType, field, values[0])}], selector.pos);
	}

	/** `EditAttributes.selectControl`: the props of a `SelectControl` for the attribute, of an enum abstract over `String`, that `selector` names. */
	public static function selectControl(props:Expr, selector:Expr):Expr {
		final attributesType = editAttributesType(Context.follow(Context.typeof(props)), props.pos);
		final selected = selectedField(selector);
		final field = classField(attributesType, selected.name, selected.position);
		// An attribute type that no block takes is the first thing to fix.
		final words = BlockAttributeDeriver.enumNames(field);
		final set = ClosedSet.of(field.type);
		if (set == null) {
			final type = TypeTools.toString(field.type);
			final fix = EnumAttributeValues.isArray(field.type) ? 'Write the control yourself, such as one ToggleControl for each value, and set the whole array with `EditAttributes.set(props, {${field.name}: next})`.' : 'Give ${field.name} a type such as `enum abstract ${field.name.charAt(0).toUpperCase() + field.name.substr(1)}(String) {final First = "first";}`, or write the options of the SelectControl.';
			Context.error('WPX6106: EditAttributes.selectControl edits one value of an enum abstract over String, and attribute ${field.name} is ${article(type)} ${type}. Fix: ${fix}',
				selected.position);
		}
		// A plugin's text domain is its slug, as in block.json (BlockOptions).
		final textDomain = Context.definedValue("wordpress-hx-project-id");
		final items:Array<Expr> = [
			for (constant in ClosedSet.constants(set)) {
				final word = words.get(constant.name);
				final label = ClosedSet.label(constant);
				final shown = textDomain == null ? macro $v{label} : macro wordpress.hx.gutenberg.i18n.I18n.__($v{label}, $v{textDomain});
				macro {label: $shown, word: $v{word}, constant: ${ClosedSet.constant(set, word, selector.pos)}};
			}
		];
		final update:Expr = {expr: EObjectDecl([{field: field.name, expr: macro value}]), pos: selector.pos};
		return macro @:pos(selector.pos) wordpress.hx.gutenberg.block._internal.AttributeChoice.props($props, [$a{items}], $selector,
			(props, value) -> wordpress.hx.gutenberg.block._internal.EditAttributesRuntime.apply(props, $update));
	}

	/** The native call with the checked `fields`. */
	static function apply(props:Expr, attributesType:ClassType, fields:Array<ObjectField>, position:Position):Expr {
		final update:Expr = {expr: EObjectDecl(fields), pos: position};
		final stored = Lambda.exists(fields, entry -> EnumAttributeValues.isConverted(classField(attributesType, entry.field, position).type));
		return stored ? macro @:pos(position) wordpress.hx.gutenberg.block._internal.EditAttributesRuntime.applyStored($props,
			$update) : macro @:pos(position) wordpress.hx.gutenberg.block._internal.EditAttributesRuntime.apply($props, $update);
	}

	/**
		Rejects a value of the attribute `field` of `owner` that Haxe would let
		through only by unifying loosely, and returns it as
		`(value : FieldType)`, so the emitted literal is typed against the
		attribute class rather than against `{}`. An enum value is returned as
		the code that gives its `@:wpValue` string, which WordPress stores.
	**/
	static function checkValue(owner:ClassType, field:ClassField, value:Expr, label:String = "EditAttributes.set"):Expr {
		// An unchecked conversion or block types as an unknown type, which the unification below would make the attribute's
		// type, whatever the value is. A checked conversion is refused too: it defers the check to run time.
		final unsafe = unsafeExpr(value);
		if (unsafe != null) {
			final expected = TypeTools.toString(field.type);
			Context.error('WPX6103: `${label}` sets `${field.name}` of `${typePath(owner)}` to `${written(value)}`, where `${written(unsafe)}` skips the type check, so the block could store a value that is not ${article(expected)} `${expected}`. Fix: Write ${article(expected)} `${expected}` value.',
				unsafe.pos);
		}
		final typed = containsEnum(field.type) ? typedEnumValue(field, value) : Context.typeExpr(value);
		final infos = Context.getPosInfos(value.pos);
		checkStored(field, field.type, typed, value.pos, {
			file: infos.file,
			min: infos.min,
			max: infos.max,
			declared: declaredLocals(typed)
		}, false, false);
		return containsEnum(field.type) ? storedEnumValue(field, value) : {expr: ECheckType(value, TypeTools.toComplexType(field.type)), pos: value.pos};
	}

	/**
		`value` typed for the enum attribute `field`. Haxe finds a constructor
		or a constant by its name alone, such as `Warning`, where the enum is expected, so a
		value that does not type alone, or types as something else, is typed
		again as the argument that the emitted code passes. That keeps the
		value's own type for `checkStored`. A value of unknown type stays as
		it is, as the argument's type would hide it.
	**/
	static function typedEnumValue(field:ClassField, value:Expr):TypedExpr {
		final alone = try {
			Context.typeExpr(value);
		} catch (_:Error) {
			null;
		};
		if (alone != null && (isUnknown(alone.t) || sameAttributeType(alone.t, field.type))) {
			return alone;
		}
		final expected = try {
			Context.typeExpr(storedEnumValue(field, value));
		} catch (error:Error) {
			if (alone != null) {
				return alone;
			}
			// Without Haxe's second line, which names a parameter of the emitted call.
			Context.error(error.message.split("\n")[0], error.pos);
		};
		return switch expected.expr {
			case TCall(_, [_, _, argument]) if (EnumAttributeValues.isConverted(field.type)): argument;
			case _: expected;
		};
	}

	static function storedEnumValue(field:ClassField, value:Expr):Expr {
		return EnumAttributeValues.stored(value, field.type, BlockAttributeDeriver.enumNames(field), value.pos);
	}

	/**
		Rejects `stored`, a value of the attribute `field` typed from the value
		written at `written`, unless it has the type `expected`. When the value
		is always one of the values written in it, those are checked instead:
		the value inside parentheses and metadata, both branches of a
		conditional, each case of a switch with a default, the last value of a
		block, the body and the catches of a `try`, both sides of `??`, and,
		for an array attribute, each item of an array literal or an array
		comprehension. A type check is checked and so is the value it checks.
		A type check, `(x : T)`, types as `T` whatever `x` is, and a
		conditional takes the type of one of its branches, so a `null` or
		dynamically typed value there would pass the check of the whole value.
		Every other value is checked by its type only, at `reported`, the
		position of the nearest written value around it when it is code that
		Haxe inlined from elsewhere. `nonNull` is set where a `null` cannot be the value,
		such as the left side of `??`.
	**/
	static function checkStored(field:ClassField, expected:Type, stored:TypedExpr, reported:Position, written:WrittenValue, item:Bool, nonNull:Bool):Void {
		final writtenHere = isWrittenIn(stored.pos, written);
		final position = writtenHere ? stored.pos : reported;
		if (writtenHere) {
			var followed = true;
			final check = (value:TypedExpr, valueNonNull:Bool) -> switch value.expr {
				// No value: the branch leaves the function, the loop or the code around it.
				case TThrow(_) | TReturn(_) | TBreak | TContinue:
					// Code that Haxe inlined, such as the body of `Std.parseFloat`: the value around it is checked by its type.
				case _ if (!isWrittenIn(value.pos, written)): followed = false;
				case _: checkStored(field, expected, value, position, written, item, valueNonNull);
			};
			final checkItems = (items:Array<TypedExpr>, itemType:Type) -> for (entry in items) {
				checkStored(field, itemType, entry, position, written, true, false);
			};
			final itemType = arrayItemType(expected);
			// Whether the value is always one of the values checked here, so that its own type tells nothing more.
			final complete = switch stored.expr {
				case TMeta({name: ":implicitCast"}, conversion):
					// A type check applies an abstract's `@:to` conversion: a call, or the inlined body that reads the value as `this`.
					final converted = switch conversion.expr {
						case TCall(_, [source]): source;
						case TBlock(values) if (values.length > 0): switch values[0].expr {
								case TVar(_, source) if (source != null): source;
								case _: null;
							}
						case _: null;
					};
					if (converted != null) {
						check(converted, nonNull);
					}
					false;
				case TParenthesis(inner) | TMeta(_, inner):
					check(inner, nonNull);
					true;
				case TCast(inner, null):
					// Where Haxe inlines a function such as `Std.parseFloat`, it converts the body's value to the result
					// type at the same position; that value is the function's, not written in the call.
					if (!samePosition(inner.pos, stored.pos)) {
						check(inner, nonNull);
					}
					false;
				case TArrayDecl(items) if (itemType != null):
					checkItems(items, itemType);
					true;
				case TBlock(values) if (values.length > 0
					&& TypeTools.toString(values[values.length - 1].t) != TypeTools.toString(stored.t)):
					// A written block has the type of its last value. Where Haxe inlines a function such as `Std.parseFloat`,
					// the block has the function's result type instead, and its last value is the function's.
					false;
				case TBlock(values) if (values.length > 0):
					final comprehension = comprehensionItems(values);
					if (comprehension != null && itemType != null) {
						checkItems(comprehension, itemType);
					} else {
						switch values {
							// `left ?? right`: Haxe keeps `left` in a local and takes `right` where the local is null.
							case [{expr: TVar(local, left)}, {expr: TIf(condition, then, right)}]
								if (left != null && right != null && readsTested(condition, then, false) && readsLocal(then, local.id)):
								check(left, true);
								check(right, nonNull);
							case _:
								check(values[values.length - 1], nonNull);
						}
					}
					true;
				case TIf(condition, then, otherwise):
					check(then, nonNull || readsTested(condition, then, false));
					if (otherwise != null) {
						check(otherwise, nonNull || readsTested(condition, otherwise, true));
					}
					otherwise != null;
				case TSwitch(_, cases, otherwise):
					for (entry in cases) {
						check(entry.expr, nonNull);
					}
					if (otherwise != null) {
						check(otherwise, nonNull);
					}
					otherwise != null;
				case TTry(body, catches):
					check(body, nonNull);
					for (entry in catches) {
						check(entry.expr, nonNull);
					}
					true;
				case _: false;
			};
			if (complete && followed) {
				return;
			}
		}
		final found:Null<String> = switch stored.expr {
			// `(null : String)` types the null as a String.
			case TConst(TNull): nonNull || isNullable(expected) ? null : "null";
			case TMeta({name: ":implicitCast"}, _) if (writtenHere): "a conversion through `@:to`";
			// A value whose type is not known yet takes whatever type the call expects. A local declared outside the value
			// is the exception, as the parameter of `tone -> EditAttributes.set(props, {tone: tone})` gets its type from
			// this call.
			case _ if (!readsOuterLocal(stored, written.declared) && isUnknown(stored.t)): "a value of unknown type";
			case _
				if ((isNullable(stored.t) && !nonNull && !isNullable(expected))
					|| !Context.unify(stored.t, expected)
					|| !sameAttributeType(stored.t, expected)): TypeTools.toString(stored.t);
			case _: null;
		};
		if (found != null) {
			final subject = item ? 'an item of attribute ${field.name}' : 'attribute ${field.name}';
			final fix = EnumAttributeValues.choiceFix(expected);
			Context.error('WPX6103: ${subject} expects ${TypeTools.toString(expected)}, found ${found}.${fix == null ? "" : ' Fix: Write ${fix}.'}', position);
		}
	}

	/**
		Whether `condition` compares a local with `null` and `branch` reads
		that local where it is not null: `value != null ? value : other`, or,
		with `whenNull`, `value == null ? other : value`.
	**/
	static function readsTested(condition:TypedExpr, branch:TypedExpr, whenNull:Bool):Bool {
		return switch condition.expr {
			case TParenthesis(inner): readsTested(inner, branch, whenNull);
			case TBinop(comparison = OpEq | OpNotEq, {expr: TLocal(local)}, {expr: TConst(TNull)}) |
				TBinop(comparison = OpEq | OpNotEq, {expr: TConst(TNull)}, {expr: TLocal(local)}):
				(comparison == OpEq) == whenNull && readsLocal(branch, local.id);
			case _: false;
		};
	}

	/** Whether `value` is the local `id`, also inside parentheses or a block of one value. */
	static function readsLocal(value:TypedExpr, id:Int):Bool {
		return switch value.expr {
			case TLocal(local): local.id == id;
			case TParenthesis(inner) | TBlock([inner]): readsLocal(inner, id);
			case _: false;
		};
	}

	/** Whether `value` is a local that the written value does not declare, or a field read from one. */
	static function readsOuterLocal(value:TypedExpr, declared:Array<Int>):Bool {
		return switch value.expr {
			case TLocal(local): declared.indexOf(local.id) < 0;
			case TField(owner, _) | TParenthesis(owner): readsOuterLocal(owner, declared);
			case _: false;
		};
	}

	/** The locals that `value` declares: its variables, loop variables, caught exceptions and function parameters. */
	static function declaredLocals(value:TypedExpr):Array<Int> {
		final declared:Array<Int> = [];
		function collect(expression:TypedExpr):Void {
			switch expression.expr {
				case TVar(local, _) | TFor(local, _, _):
					declared.push(local.id);
				case TTry(_, catches):
					for (entry in catches) {
						declared.push(entry.v.id);
					}
				case TFunction(body):
					for (argument in body.args) {
						declared.push(argument.v.id);
					}
				case _:
			}
			TypedExprTools.iter(expression, collect);
		}
		collect(value);
		return declared;
	}

	/** A monomorph that nothing has bound yet, also as the item type of an array. */
	static function isUnknown(type:Type):Bool {
		return switch Context.follow(type) {
			case TMono(reference): reference.get() == null;
			case _: final itemType = arrayItemType(type); itemType != null && isUnknown(itemType);
		};
	}

	static function samePosition(left:Position, right:Position):Bool {
		final first = Context.getPosInfos(left);
		final second = Context.getPosInfos(right);
		return first.file == second.file && first.min == second.min && first.max == second.max;
	}

	/**
		The values that an array comprehension, `[for (...) value]`, adds:
		Haxe types it as a block that declares an empty array, pushes each
		value to it, and ends with it. Null for another block, also for one
		that uses the array in another way, such as `unshift` or an alias.
	**/
	static function comprehensionItems(values:Array<TypedExpr>):Null<Array<TypedExpr>> {
		final array = switch [values[0].expr, values[values.length - 1].expr] {
			case [TVar(declared, {expr: TArrayDecl([])}), TLocal(result)] if (values.length > 1 && declared.id == result.id): declared;
			case _: return null;
		};
		final items:Array<TypedExpr> = [];
		var otherUse = false;
		function collect(expression:TypedExpr):Void {
			switch expression.expr {
				case TCall({expr: TField({expr: TLocal(target)}, FInstance(_, _, method))}, [item]) if (target.id == array.id && method.get().name == "push"):
					items.push(item);
					collect(item);
				case TLocal(local) if (local.id == array.id):
					otherUse = true;
				case _:
					TypedExprTools.iter(expression, collect);
			}
		}
		for (index in 1...values.length - 1) {
			collect(values[index]);
		}
		return otherUse ? null : items;
	}

	/** Whether `position` lies in the written value `written`, rather than in code that Haxe inlined from elsewhere. */
	static function isWrittenIn(position:Position, written:WrittenValue):Bool {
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
		dynamically typed value and no `Null<T>` item type (also as an array
		item), and no abstract that converts with `@:to`. An `Int` is accepted
		for a `Float` attribute; both are JSON numbers.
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
				&& (isNullable(wantedParameters[index]) || !isNullable(actualParameters[index]))].indexOf(false) < 0;
			case [TEnum(actual, _), TEnum(wanted, _)]: actual.toString() == wanted.toString();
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

	/** Whether the attribute holds a value of an enum or an enum abstract, or an array of them. */
	static function containsEnum(type:Type):Bool {
		return EnumAttributeValues.choiceOf(type) != null;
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
