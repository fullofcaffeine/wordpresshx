package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;

/** One field of an object literal, in the order it is written. */
private typedef WrittenField = {
	final name:String;
	final value:Expr;
}

/**
	The typed `layout` and `spacing` of a block's `supports`, as WordPress
	7.0's `block.json` schema (schemas/json/block.json at the pinned
	Gutenberg commit) and Gutenberg's layouts (packages/block-editor/src/
	layouts) read them.

	`layout` is `true`, `false`, or an object literal: `type` and the
	properties of that layout type, which `block.json` writes under
	`default`, and the `allow` settings beside it. A property or setting that
	the layout type does not read, or a value that its controls do not
	offer, is an error. `spacing`'s `margin` and `padding` are `true`,
	`false`, or the sides or axes an author may set.

	The values are names of the enum abstracts `LayoutType`, `Justification`,
	`Orientation`, `FlexWrap`, `VerticalAlignment` and `SpacingSide`, written
	alone or with the abstract's name or path, and need no import. They are
	read by name against the abstract's values rather than typed: a bare
	`Grid` or `Center` typed without an expected type would resolve to a class
	of the plugin with that name first, or to nothing.
**/
@:allow(wordpress.hx.gutenberg.block._internal.BlockVariations)
class BlockSupports {
	static inline final PACKAGE = "wordpress.hx.gutenberg.block.";

	/** The layout types that read each property of `default`; flow, the layout without `type`, reads none. */
	static final LAYOUT_PROPERTIES = [
		{name: "justifyContent", types: ["flex", "constrained"]},
		{name: "orientation", types: ["flex"]},
		{name: "flexWrap", types: ["flex"]},
		{name: "verticalAlignment", types: ["flex"]},
		{name: "contentSize", types: ["constrained"]},
		{name: "wideSize", types: ["constrained"]},
		{name: "minimumColumnWidth", types: ["grid"]},
		{name: "columnCount", types: ["grid"]}
	];

	/** The layout types that read each `allow` setting; an empty list means every type. */
	static final LAYOUT_SETTINGS = [
		{name: "allowSwitching", types: []},
		{name: "allowEditing", types: []},
		{name: "allowInheriting", types: ["flow", "constrained"]},
		{name: "allowSizingOnChildren", types: ["flex", "grid"]},
		{name: "allowVerticalAlignment", types: ["flex"]},
		{name: "allowJustification", types: ["flex", "constrained"]},
		{name: "allowOrientation", types: ["flex"]},
		{name: "allowWrap", types: ["flex"]},
		{name: "allowCustomContentAndWideSize", types: ["constrained"]}
	];

	/** A CSS length, as a layout's sizes take it: a number with a unit, or a custom property. */
	static final CSS_LENGTH = ~/^(?:(?:[0-9]+(?:\.[0-9]+)?|\.[0-9]+)(?:px|em|rem|%|vw|vh|vmin|vmax|ch|ex|svw|svh|lvw|lvh|dvw|dvh)|0)$/;

	/** The shape of a CSS function length, whose parentheses `isCssLength` then balances. */
	static final CSS_FUNCTION = ~/^(?:var|calc|clamp|min|max)\([^;{}<>"'\\]+\)$/;

	static final SIDES = ["top", "right", "bottom", "left"];
	static final AXES = ["vertical", "horizontal"];

	public static function layout(expression:Expr):JsonValue {
		switch expression.expr {
			case EConst(CIdent("true")):
				return BoolValue(true);
			case EConst(CIdent("false")):
				return BoolValue(false);
			// `{}` parses as an empty block.
			case EBlock([]):
				return fail("WPX6029", "`supports.layout` is `{}`, which says no more than `true`. Fix: Write `layout: true`, or give the layout a `type`.",
					expression.pos);
			case EObjectDecl(_):
			case _:
				return fail("WPX6029",
					"`supports.layout` is `" + ExprTools.toString(expression) +
					"`, not `true`, `false` or an object literal. Fix: Write `layout: true`, or `layout: {type: Flex}`.",
					expression.pos);
		}
		final fields = writtenFields(expression, "`supports.layout`");
		final typeField = Lambda.find(fields, field -> field.name == "type");
		final type = typeField == null ? null : enumValue(typeField.value, "LayoutType", "`supports.layout` sets `type` to",
			"or leave `type` out for the flow layout");
		final used = type ?? "flow";
		final switching = Lambda.exists(fields, field -> field.name == "allowSwitching" && isTrue(field.value));
		// The flow layout's "Inner blocks use content width" toggle turns it into the constrained layout, unless
		// `allowInheriting: false` hides the toggle (hooks/layout.js).
		final inheriting = !Lambda.exists(fields, field -> field.name == "allowInheriting" && isFalse(field.value));
		final reachable = used == "flow" && inheriting ? ["flow", "constrained"] : [used];
		final defaults:Array<JsonField> = type == null ? [] : [{name: "type", value: StringValue(type)}];
		final settings:Array<JsonField> = [];
		var orientation = "horizontal";
		for (field in fields) {
			if (field.name == "type") {
				continue;
			}
			final property = Lambda.find(LAYOUT_PROPERTIES, property -> property.name == field.name);
			final setting = Lambda.find(LAYOUT_SETTINGS, setting -> setting.name == field.name);
			if (property != null) {
				if (type == null) {
					fail("WPX6029",
						"`supports.layout` sets `"
						+ field.name
						+ "` but no `type`, so WordPress lays the blocks out in the flow layout, which does not read it. Fix: Write "
						+ [for (name in property.types) "`type: " + typeName(name) + "`"].join(" or ")
							+ (property.types.length == 1 ? ", the layout that reads `" : ", the layouts that read `")
							+ field.name
							+ "`, or remove it.",
						field.value.pos);
				}
				if (!property.types.contains(type)) {
					fail("WPX6029",
						"`supports.layout` sets `"
						+ field.name
						+ "`, which the "
						+ type
						+ " layout does not read. Fix: Write "
						+ [for (name in property.types) "`type: " + typeName(name) + "`"].join(" or ")
							+ (property.types.length == 1 ? ", the layout that reads `" : ", the layouts that read `")
							+ field.name
							+ "`, or remove it.",
						field.value.pos);
				}
				final value = layoutProperty(field);
				if (field.name == "orientation") {
					orientation = switch value {
						case StringValue(text): text;
						case _: orientation;
					};
				}
				defaults.push({name: field.name, value: value});
			} else if (setting != null) {
				final enabled = literalBoolean(field.value, "`supports.layout`'s `" + field.name + "`");
				if (setting.types.length > 0 && !Lambda.exists(setting.types, name -> reachable.contains(name)) && !switching) {
					final readers = [for (name in setting.types) name].join(" and ") + (setting.types.length == 1 ? " layout reads" : " layouts read");
					final reason = used == "flow"
						&& setting.types.contains("constrained") ? ", and the flow layout " +
							(setting.types.length == 1 ? "does not reach it" : "reaches none of them") +
							": `allowInheriting: false` hides its content width toggle, and `allowSwitching` is not true" : ", and the "
							+ used
							+ " layout cannot switch to "
							+ (setting.types.length == 1 ? "it" : "them")
							+ " without `allowSwitching: true`";
					fail("WPX6029",
						"`supports.layout` sets `"
						+ field.name
						+ "`, which only the "
						+ readers
						+ reason
						+ ". Fix: Remove `"
						+ field.name
						+ "`, or "
						+ (used == "flow" && setting.types.contains("constrained") ? "remove `allowInheriting: false`" : "write " + [
							for (name in setting.types)
								name == "flow" ? "no `type`" : "`type: " + typeName(name) + "`"
						].join(" or ") + " or `allowSwitching: true`")
						+ ".", field.value.pos);
				}
				settings.push({name: field.name, value: BoolValue(enabled)});
			} else if (field.name == "default") {
				// `block.json`'s shape, copied into Haxe: there the default layout sits under `default`.
				fail("WPX6029",
					"`supports.layout` has no `default`: write the default layout's `type` and properties in `layout` itself. Fix: Move them up, as in `layout: {type: Flex, flexWrap: NoWrap}`.",
					field.value.pos);
			} else {
				fail("WPX6029",
					"`supports.layout` has no `"
					+ field.name
					+ "`. Fix: Write `type`, a property of the layout type ("
					+ [for (property in LAYOUT_PROPERTIES) "`" + property.name + "`"].join(", ") + "), or an `allow` setting.",
					field.value.pos);
			}
		}
		for (field in fields) {
			switch field.name {
				case "justifyContent":
					final offered = type == "constrained" ? ["left", "center", "right"] : orientation == "vertical" ? ["left", "center", "right", "stretch"] : ["left", "center", "right", "space-between"];
					offers(field, "Justification", offered, type == "constrained" ? "constrained" : orientation + " flex");
				case "verticalAlignment":
					final offered = orientation == "vertical" ? ["top", "center", "bottom", "space-between"] : ["top", "center", "bottom", "stretch"];
					offers(field, "VerticalAlignment", offered, orientation + " flex");
				case _:
			}
		}
		final result:Array<JsonField> = defaults.length == 0 ? [] : [{name: "default", value: ObjectValue(defaults)}];
		return ObjectValue(result.concat(settings));
	}

	public static function spacing(expression:Expr):JsonValue {
		final fields = switch expression.expr {
			case EObjectDecl(_): writtenFields(expression, "`supports.spacing`");
			// `{}` parses as an empty block.
			case EBlock([]): fail("WPX6029",
					"`supports.spacing` is `{}`, which turns on nothing. Fix: Name `padding`, `margin` or `blockGap`, or remove `spacing`.", expression.pos);
			case _: fail("WPX6029",
					"`supports.spacing` is `" + ExprTools.toString(expression) + "`, not an object literal. Fix: Write `spacing: {padding: true}`.",
					expression.pos);
		};
		final values:Array<JsonField> = [];
		for (field in fields) {
			final value = switch field.name {
				case "margin" | "padding": sides(field);
				case "blockGap": BoolValue(literalBoolean(field.value, "`supports.spacing.blockGap`"));
				case _: fail("WPX6029", "`supports.spacing` has no `" + field.name + "`. Fix: Write `margin`, `padding` or `blockGap`.", field.value.pos);
			};
			values.push({name: field.name, value: value});
		}
		return ObjectValue(values);
	}

	/** `margin` or `padding`: a boolean, or the sides or the axes an author may set. */
	static function sides(field:WrittenField):JsonValue {
		final label = "`supports.spacing." + field.name + "`";
		final entries = switch field.value.expr {
			case EConst(CIdent("true")): return BoolValue(true);
			case EConst(CIdent("false")): return BoolValue(false);
			case EArrayDecl(values): values;
			case _: return fail("WPX6029",
					label
					+ " is `"
					+ ExprTools.toString(field.value)
					+ "`, not `true`, `false` or a list of sides. Fix: Write `"
					+ field.name
					+ ": [Top, Bottom]`.",
					field.value.pos);
		};
		if (entries.length == 0) {
			fail("WPX6029",
				label
				+ " is empty, so an author may set no side. Fix: Name the sides, write `true` for all of them, or remove `"
				+ field.name
				+ "`.",
				field.value.pos);
		}
		final names:Array<String> = [];
		for (entry in entries) {
			final side = enumValue(entry, "SpacingSide", label + " lists", "");
			if (names.contains(side)) {
				fail("WPX6029", label + " names `" + ExprTools.toString(entry) + "` twice. Fix: Remove one of them.", entry.pos);
			}
			names.push(side);
		}
		if (Lambda.exists(names, name -> SIDES.contains(name)) && Lambda.exists(names, name -> AXES.contains(name))) {
			fail("WPX6029",
				label +
				" mixes sides and axes, which the block.json schema does not allow. Fix: Write sides (`Top`, `Right`, `Bottom`, `Left`) or axes (`Vertical`, `Horizontal`), not both.",
				field.value.pos);
		}
		return ArrayValue([for (name in names) StringValue(name)]);
	}

	/** A property of a layout type, as `default` writes it. */
	static function layoutProperty(field:WrittenField):JsonValue {
		return switch field.name {
			case "justifyContent": StringValue(enumValue(field.value, "Justification", "`supports.layout` sets `justifyContent` to", ""));
			case "orientation": StringValue(enumValue(field.value, "Orientation", "`supports.layout` sets `orientation` to", ""));
			case "flexWrap": StringValue(enumValue(field.value, "FlexWrap", "`supports.layout` sets `flexWrap` to", ""));
			case "verticalAlignment": StringValue(enumValue(field.value, "VerticalAlignment", "`supports.layout` sets `verticalAlignment` to", ""));
			case "columnCount":
				switch field.value.expr {
					case EConst(CInt(digits,
						null)) if (Std.parseInt(digits) != null && Std.parseInt(digits) > 0): NumberValue(Std.string(Std.parseInt(digits)));
					case _: fail("WPX6029",
							"`supports.layout` sets `columnCount` to `" + ExprTools.toString(field.value) +
							"`, which is not a whole number of columns. Fix: Write a whole number from 1, such as `3`.",
							field.value.pos);
				}
			case _:
				switch field.value.expr {
					case EConst(CString(value, _)) if (isCssLength(value)): StringValue(value);
					case _: fail("WPX6029",
							"`supports.layout` sets `"
							+ field.name
							+ "` to `"
							+ ExprTools.toString(field.value)
							+
							"`, which is not a CSS length. Fix: Write a number with a unit, such as `\"12rem\"`, or a custom property, such as `\"var(--wp--style--global--content-size)\"`.",
							field.value.pos);
				}
		};
	}

	/** A justification or alignment that the layout's controls do not offer is an error. */
	static function offers(field:WrittenField, abstractName:String, offered:Array<String>, layoutLabel:String):Void {
		final value = enumValue(field.value, abstractName, "", "");
		if (!offered.contains(value)) {
			final names = values(abstractName);
			final shown = [for (name in names.keys()) if (offered.contains(names.get(name))) name];
			shown.sort((left, right) -> offered.indexOf(names.get(left)) - offered.indexOf(names.get(right)));
			fail("WPX6029",
				"`supports.layout` sets `"
				+ field.name
				+ ": "
				+ ExprTools.toString(field.value)
				+ "`, which the "
				+ layoutLabel
				+ " layout does not offer. Fix: Write "
				+ listed(shown)
				+ ".",
				field.value.pos);
		}
	}

	/**
		The value that the name `expression` stands for among the values of
		the enum abstract `abstractName`: `Flex`, `LayoutType.Flex` or the
		abstract's full path. Another expression, or a name that the
		abstract does not have, is the error `code` that starts with `subject`.
	**/
	static function enumValue(expression:Expr, abstractName:String, subject:String, alternative:String, code:String = "WPX6029"):String {
		final names = values(abstractName);
		final name = switch expression.expr {
			case EConst(CIdent(name)): name;
			case EField(owner, name) if (ExprTools.toString(owner) == abstractName
				|| ExprTools.toString(owner) == PACKAGE + abstractName): name;
			case _: null;
		};
		final value = name == null ? null : names.get(name);
		if (value == null) {
			final ordered = [for (name in names.keys()) name];
			ordered.sort((left, right) -> order(abstractName).indexOf(left) - order(abstractName).indexOf(right));
			return fail(code,
				(subject.length == 0 ? "`" + ExprTools.toString(expression) + "`" : subject + " `" + ExprTools.toString(expression) + "`")
				+ ", which is not a `"
				+ abstractName
				+ "`. Fix: Write "
				+ listed(ordered)
				+ (alternative.length == 0 ? "" : ", " + alternative)
				+ ".",
				expression.pos);
		}
		return value;
	}

	static final ORDERS:Map<String, Array<String>> = [];

	/** The value names of `abstractName` in declaration order, for a fix. */
	static function order(abstractName:String):Array<String> {
		values(abstractName);
		return ORDERS.get(abstractName) ?? [];
	}

	static final VALUES:Map<String, Map<String, String>> = [];

	/** The names and string values of the enum abstract `abstractName` of this package. */
	static function values(abstractName:String):Map<String, String> {
		final cached = VALUES.get(abstractName);
		if (cached != null) {
			return cached;
		}
		final result = new Map<String, String>();
		final names:Array<String> = [];
		switch Context.getType(PACKAGE + abstractName) {
			case TAbstract(reference, _):
				final implementation = reference.get().impl;
				if (implementation != null) {
					for (field in implementation.get().statics.get()) {
						// An enum abstract's value is an inline static whose expression is its constant.
						final value = constant(field.expr());
						if (value != null) {
							result.set(field.name, value);
							names.push(field.name);
						}
					}
				}
			case _:
		}
		if (names.length == 0) {
			fail("WPX6143",
				"WordPressHx internal error: `"
				+ PACKAGE
				+ abstractName
				+ "` has no enum abstract values. Fix: Report it at https://github.com/fullofcaffeine/wordpresshx/issues.",
				Context.currentPos());
		}
		VALUES.set(abstractName, result);
		ORDERS.set(abstractName, names);
		return result;
	}

	static function constant(expression:Null<TypedExpr>):Null<String> {
		return expression == null ? null : switch expression.expr {
			case TConst(TString(value)): value;
			case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): constant(inner);
			case _: null;
		};
	}

	static function typeName(type:String):String {
		return type.charAt(0).toUpperCase() + type.substr(1);
	}

	static function listed(names:Array<String>):String {
		final quoted = [for (name in names) "`" + name + "`"];
		return quoted.length <= 1 ? quoted.join("") : quoted.slice(0, quoted.length - 1).join(", ") + " or " + quoted[quoted.length - 1];
	}

	static function isTrue(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("true")): true;
			case _: false;
		};
	}

	static function literalBoolean(expression:Expr, label:String):Bool {
		return switch expression.expr {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: fail("WPX6029", label + " is `" + ExprTools.toString(expression) + "`, not `true` or `false`. Fix: Write `true` or `false`.",
					expression.pos);
		};
	}

	/**
		The fields of an object literal, in the order they are written. A
		macro's argument is not typed, so Haxe does not refuse a repeated
		field here; this does.
	**/
	static function writtenFields(expression:Expr, label:String):Array<WrittenField> {
		final fields:Array<WrittenField> = switch expression.expr {
			case EObjectDecl(fields): [for (field in fields) {name: field.field, value: field.expr}];
			case _: [];
		};
		final seen:Array<String> = [];
		for (field in fields) {
			if (seen.contains(field.name)) {
				fail("WPX6029", label + " sets `" + field.name + "` twice. Fix: Remove one of them.", field.value.pos);
			}
			seen.push(field.name);
		}
		return fields;
	}

	static function isFalse(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("false")): true;
			case _: false;
		};
	}

	/**
		A CSS length: a number with a unit, `0`, or one call of `var`, `calc`,
		`clamp`, `min` or `max` whose parentheses balance and close at its
		end, without a comment or a character that ends a declaration.
	**/
	static function isCssLength(value:String):Bool {
		if (whole(CSS_LENGTH, value)) {
			return true;
		}
		if (!whole(CSS_FUNCTION, value) || value.indexOf("/*") >= 0) {
			return false;
		}
		var depth = 0;
		for (index in 0...value.length) {
			switch value.charAt(index) {
				case "(":
					depth++;
				case ")":
					depth--;
					// The first call closes only at the end.
					if (depth == 0 && index != value.length - 1) {
						return false;
					}
				case _:
			}
		}
		return depth == 0;
	}

	static function whole(pattern:EReg, value:String):Bool {
		return pattern.match(value) && pattern.matchedPos().pos == 0 && pattern.matchedPos().len == value.length;
	}
}
#end
