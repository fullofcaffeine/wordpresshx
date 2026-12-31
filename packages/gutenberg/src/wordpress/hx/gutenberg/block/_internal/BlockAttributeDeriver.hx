package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.build._internal.ClosedSet;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.AttributeDefault;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;

private typedef AttributeType = {
	final typeName:String;
	final enumValues:Array<String>;

	/** For an enum, or an array of enum values, the stored word of each constructor or constant, by name. */
	final enumNames:Map<String, String>;
}

/**
	Derives native Gutenberg attributes from one closed Haxe class: each
	public field is an attribute, and its initializer, such as
	`public final dish = "Untitled dish";`, gives the attribute's type and
	default.
**/
class BlockAttributeDeriver {
	static final ATTRIBUTE_NAME = ~/^[A-Za-z][A-Za-z0-9]*$/;
	static final SELECTOR = ~/^[^\x00\r\n]+$/;
	static final HTML_ATTRIBUTE = ~/^[a-zA-Z_:][a-zA-Z0-9_.:-]*$/;

	public static function derive(shape:Expr):Array<BlockAttribute> {
		final typed = Context.typeExpr(shape);
		final owner = switch typed.expr {
			case TTypeExpr(TClassDecl(reference)): reference.get();
			case _: fail("WPX6010", "Block.define expects an attribute class as its first argument", shape.pos);
		};
		return deriveClass(owner, shape.pos);
	}

	/** The attributes of the class `owner`; errors about the class as a whole are reported at `position`. */
	public static function deriveClass(owner:ClassType, position:Position):Array<BlockAttribute> {
		if (owner.isInterface || owner.params.length > 0) {
			fail("WPX6010", "block attribute shapes must be concrete, non-generic Haxe classes", position);
		}

		final attributes:Array<BlockAttribute> = [];
		for (field in owner.fields.get()) {
			if (!field.isPublic) {
				continue;
			}
			switch field.kind {
				case FVar(_, _):
				case FMethod(_):
					fail("WPX6011", "public block attribute shapes may contain fields only: " + field.name, field.pos);
			}
			if (!ATTRIBUTE_NAME.match(field.name)) {
				fail("WPX6011", "invalid block attribute name " + field.name, field.pos);
			}
			validateMetadata(field);
			final initializer = field.expr();
			final attributeType = deriveType(field);
			final source = metadataChoice(field, ":wpSource", ["attribute", "text", "rich-text", "html", "raw"], "WPX6012");
			final selector = metadataString(field, ":wpSelector", "WPX6013");
			final htmlAttribute = metadataString(field, ":wpAttribute", "WPX6013");
			final role = metadataChoice(field, ":wpRole", ["content", "local"], "WPX6014");
			validateSource(field.name, source, selector, htmlAttribute, field.pos);
			if (selector != null && !SELECTOR.match(selector)) {
				fail("WPX6013", "attribute " + field.name + " has an invalid selector", field.pos);
			}
			if (htmlAttribute != null && !HTML_ATTRIBUTE.match(htmlAttribute)) {
				fail("WPX6013", "attribute " + field.name + " has an invalid HTML attribute name", field.pos);
			}
			final typeName = source == "rich-text" ? "rich-text" : attributeType.typeName;
			if (source == "rich-text" && attributeType.typeName != "string") {
				fail("WPX6012", "rich-text attribute " + field.name + " must use the Haxe String type", field.pos);
			}
			attributes.push({
				name: field.name,
				typeName: typeName,
				enumValues: attributeType.enumValues,
				source: source,
				selector: selector,
				htmlAttribute: htmlAttribute,
				role: role,
				defaultValue: deriveDefault(field, initializer, attributeType),
				fieldType: field.type,
				enumNames: attributeType.enumNames
			});
		}
		if (attributes.length == 0) {
			fail("WPX6010", "block attribute shape " + owner.name + " has no public fields", position);
		}
		attributes.sort((left, right) -> compareText(left.name, right.name));
		return attributes;
	}

	static function deriveType(field:ClassField):AttributeType {
		final type = field.type;
		final position = field.pos;
		return switch Context.follow(type) {
			case TAbstract(_, _) if (ClosedSet.of(type) != null): setType(ClosedSet.of(type), position);
			case TAbstract(reference, _):
				switch reference.get().name {
					case "Bool": basic("boolean");
					case "Int": basic("integer");
					case "Float": basic("number");
					case _: unsupported(field);
				};
			case TInst(reference, parameters):
				final instance = reference.get();
				switch instance.name {
					case "String" if (parameters.length == 0): basic("string");
					case "Array" if (parameters.length == 1):
						{typeName: "array", enumValues: [], enumNames: arrayItemNames(parameters[0], field)};
					case _: unsupported(field);
				};
			case TEnum(reference, _): enumType(reference.get(), position);
			case _: unsupported(field);
		};
	}

	/** Checks the type of an array attribute's items; for enum items, gives the stored word of each constructor or constant, by name. */
	static function arrayItemNames(type:Type, field:ClassField):Map<String, String> {
		final position = field.pos;
		return switch Context.follow(type) {
			case TAbstract(reference, _) if (["Bool", "Int", "Float"].contains(reference.get().name)): [];
			case TInst(reference, _) if (reference.get().name == "String"): [];
			case TEnum(reference, _): enumType(reference.get(), position).enumNames;
			case TAbstract(_, _) if (ClosedSet.of(type) != null): setType(ClosedSet.of(type), position).enumNames;
			case _: unsupported(field);
		};
	}

	/** Refuses the type of an attribute, or of the items of an array attribute, as the author wrote it. */
	static function unsupported<T>(field:ClassField):T {
		final array = switch Context.follow(field.type) {
			case TInst(_.get() => {pack: [], name: "Array"}, [item]): item;
			case _: null;
		};
		final fix = switch array ?? field.type {
			case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]):
				final plain = TypeTools.toString(inner);
				"Remove `Null`, as in `" + (array == null ? plain : "Array<" + plain + ">") + "`: an attribute that a post does not store has its default";
			case value:
				switch Context.follow(value) {
					case TAbstract(_.get() => type, []) if (type.meta.has(":enum")):
						final constants = [
							for (constant in ClosedSet.constantFields(type))
								"final " + constant.name + " = \"" + ClosedSet.wordOf(constant.name) + "\";"
						];
						"Declare `enum abstract "
						+ type.name
						+ "(String) {"
						+ constants.join(" ")
						+ "}`";
					case _: "Use `String`, `Int`, `Float`, `Bool`, an enum abstract over `String`, or an `Array` of one of them";
				}
		};
		return fail("WPX6015",
			"block attribute "
			+ field.name
			+ " has type `"
			+ TypeTools.toString(field.type)
			+ "`, which a block cannot store. Fix: "
			+ fix
			+ ".", field.pos);
	}

	static function enumType(type:EnumType, position:Position):AttributeType {
		final values:Array<String> = [];
		final names:Map<String, String> = [];
		for (name in type.names) {
			final constructor = type.constructs.get(name);
			if (constructor == null) {
				fail("WPX6016", "enum constructor disappeared while deriving " + type.name, position);
			}
			switch Context.follow(constructor.type) {
				case TFun(arguments, _) if (arguments.length > 0):
					fail("WPX6016", "block attribute enum constructors cannot carry values: " + type.name + "." + name, constructor.pos);
				case _:
			}
			final entries = constructor.meta.extract(":wpValue");
			if (entries.length != 1 || entries[0].params.length != 1) {
				fail("WPX6016", "block attribute enum constructor " + type.name + "." + name + " needs exactly one @:wpValue string", constructor.pos);
			}
			final value = literalString(entries[0].params[0], "WPX6016", "enum wire value");
			if (values.contains(value)) {
				fail("WPX6016", "duplicate block attribute enum wire value " + value, constructor.pos);
			}
			values.push(value);
			names.set(name, value);
		}
		return {typeName: "string", enumValues: values, enumNames: names};
	}

	/**
		An enum abstract over `String`, whose constants are the stored words.
		A value that is none of them must not have its type.
		`WordPress.plugin` checks more of a set before
		(`WordPress.closedSet`), such as that no word starts with a space.
	**/
	static function setType(set:Ref<AbstractType>, position:Position):AttributeType {
		final name = ClosedSet.path(set);
		if (Lambda.exists(set.get().from, conversion -> conversion.field == null)) {
			fail("WPX6016", "block attribute enum abstract " + name + " converts from another type, so it can hold a value that is none of its constants",
				position);
		}
		final values:Array<String> = [];
		final names:Map<String, String> = [];
		for (constant in ClosedSet.constants(set)) {
			final word = constant.word;
			if (word == null || constant.unwritten) {
				fail("WPX6016", "block attribute constant " + name + "." + constant.name + " needs a string literal as its value", constant.field.pos);
			}
			if (values.contains(word)) {
				fail("WPX6016", "duplicate block attribute enum wire value " + word, constant.field.pos);
			}
			values.push(word);
			names.set(constant.name, word);
		}
		if (values.length == 0) {
			fail("WPX6016", "block attribute enum abstract " + name + " has no constants", position);
		}
		return {typeName: "string", enumValues: values, enumNames: names};
	}

	/** The stored word of each constructor or constant of the enum attribute `field`, by name. */
	public static function enumNames(field:ClassField):Map<String, String> {
		return deriveType(field).enumNames;
	}

	static function basic(typeName:String):AttributeType {
		return {typeName: typeName, enumValues: [], enumNames: []};
	}

	/**
		The default is the field's initializer. Haxe has already typed it
		against the field, so only its form is checked: it must be a literal or
		an inline constant, which Haxe replaces with its literal value.
		`@:wpDefault(...)` gives the default where Haxe allows no initializer:
		in an extern class, or for a final field that a constructor sets.
	**/
	static function deriveDefault(field:ClassField, initializer:Null<TypedExpr>, attributeType:AttributeType):Null<AttributeDefault> {
		final entries = field.meta.extract(":wpDefault");
		if (initializer != null) {
			if (entries.length > 0) {
				return fail("WPX6017", "attribute " + field.name + " has an initializer and @:wpDefault; remove @:wpDefault, the initializer is the default",
					entries[0].pos);
			}
			return {value: initializerValue(field, initializer, attributeType), position: initializer.pos};
		}
		if (entries.length == 0) {
			return null;
		}
		if (entries.length != 1 || entries[0].params.length != 1) {
			return fail("WPX6017", "attribute " + field.name + " needs at most one single-value @:wpDefault", field.pos);
		}
		final expression = entries[0].params[0];
		final defaultType = Context.typeof(expression);
		if (!Context.unify(defaultType, field.type)) {
			return fail("WPX6018",
				"default for "
				+ field.name
				+ " must match "
				+ TypeTools.toString(field.type)
				+ ", found "
				+ TypeTools.toString(defaultType), expression.pos);
		}
		return {value: defaultValue(expression, attributeType), position: expression.pos};
	}

	static function initializerValue(field:ClassField, expression:TypedExpr, attributeType:AttributeType):JsonValue {
		return switch expression.expr {
			case TParenthesis(inner) | TMeta(_, inner): initializerValue(field, inner, attributeType);
			// Haxe inlines a constant of an enum abstract as its word converted to the type.
			case TCast({expr: TConst(TString(word))}, null) if (Lambda.has(attributeType.enumNames, word)): StringValue(word);
			case TConst(TString(value)): StringValue(value);
			case TConst(TInt(value)): NumberValue(Std.string(value));
			case TConst(TFloat(value)): floatValue(field.name, value, expression.pos);
			case TConst(TBool(value)): BoolValue(value);
			case TArrayDecl(values): ArrayValue([for (value in values) initializerValue(field, value, attributeType)]);
			case TField(_, FEnum(_, constructor)) if (attributeType.enumNames.exists(constructor.name)):
				StringValue(attributeType.enumNames.get(constructor.name));
			case _:
				fail("WPX6019",
					"the initializer of block attribute "
					+ field.name
					+ " must be "
					+
					(EnumAttributeValues.choiceFix(field.type) ?? "a literal or an inline constant: a string, number, Bool, enum constructor, or an array of these"),
					expression.pos);
		};
	}

	/**
		The JSON of a value typed against an attribute, such as one that a
		block variation sets: a literal or an inline constant, which Haxe
		replaces with its literal value, a negative number, an array of them,
		or an enum constructor, as its `@:wpValue` string (`enumNames`), or a
		constant of an enum abstract, which Haxe replaces with its word. Null
		for another expression, or a number that JSON cannot hold.
	**/
	public static function literalJson(expression:TypedExpr, enumNames:Map<String, String>):Null<JsonValue> {
		return switch expression.expr {
			case TParenthesis(inner) | TMeta(_, inner) | TCast(inner, null): literalJson(inner, enumNames);
			case TConst(TString(value)): StringValue(value);
			case TConst(TInt(value)): NumberValue(Std.string(value));
			case TConst(TFloat(value)): finiteNumber(value, "");
			case TConst(TBool(value)): BoolValue(value);
			case TUnop(OpNeg, false, {expr: TConst(TInt(value))}): NumberValue(Std.string(-value));
			case TUnop(OpNeg, false, {expr: TConst(TFloat(value))}): finiteNumber(value, "-");
			case TArrayDecl(values):
				final items:Array<JsonValue> = [];
				for (value in values) {
					final item = literalJson(value, enumNames);
					if (item == null) {
						return null;
					}
					items.push(item);
				}
				ArrayValue(items);
			case TField(_, FEnum(_, constructor)) if (enumNames.exists(constructor.name)): StringValue(enumNames.get(constructor.name));
			case _: null;
		};
	}

	static function finiteNumber(literal:String, sign:String):Null<JsonValue> {
		final value = Std.parseFloat(sign + literal.split("_").join(""));
		return Math.isFinite(value) ? NumberValue(Std.string(value)) : null;
	}

	/**
		Haxe keeps a float literal as written, such as `.5` or `1_000.5`, which
		JSON does not accept, so the value is written again. A literal too large
		for a double, such as `1e309`, is infinite and has no JSON form.
	**/
	static function floatValue(name:String, literal:String, position:Position):JsonValue {
		final value = Std.parseFloat(literal.split("_").join(""));
		if (!Math.isFinite(value)) {
			return fail("WPX6019", "the initializer of block attribute " + name + " is " + literal + ", which is not a finite number", position);
		}
		return NumberValue(Std.string(value));
	}

	static function defaultValue(expression:Expr, attributeType:AttributeType):JsonValue {
		return switch expression.expr {
			case EParenthesis(inner): defaultValue(inner, attributeType);
			case EConst(CString(value, _)): StringValue(value);
			case EConst(CInt(value, _)): NumberValue(value);
			case EConst(CFloat(value, _)): NumberValue(value);
			case EConst(CIdent("true")): BoolValue(true);
			case EConst(CIdent("false")): BoolValue(false);
			case EArrayDecl(values): ArrayValue([for (value in values) defaultValue(value, attributeType)]);
			case EField(_, name) if (attributeType.enumNames.exists(name)): StringValue(attributeType.enumNames.get(name));
			case _: fail("WPX6019", "block attribute defaults must be closed scalar, enum, or array literals", expression.pos);
		};
	}

	static function validateMetadata(field:ClassField):Void {
		// Haxe 4.3.7 applies the first one-argument @:native before Genes
		// generates field reads, even when more annotations follow it.
		final native = Lambda.find(field.meta.extract(":native"), entry -> entry.params.length == 1);
		if (native != null) {
			final name = literalString(native.params[0], "WPX6011", field.name + " @:native");
			if (name != field.name) {
				fail("WPX6011", 'WordPress stores attribute `${field.name}`, but JavaScript reads `${name}`. Fix: Remove @:native from this field.',
					native.pos);
			}
		}
		final allowed = [":wpSource", ":wpSelector", ":wpAttribute", ":wpRole", ":wpDefault"];
		for (entry in field.meta.get()) {
			if (StringTools.startsWith(entry.name, ":wp") && !allowed.contains(entry.name)) {
				fail("WPX6011", "unknown block attribute metadata @" + entry.name + " on " + field.name, entry.pos);
			}
		}
	}

	static function metadataString(field:ClassField, name:String, code:String):Null<String> {
		final entries = field.meta.extract(name);
		if (entries.length == 0) {
			return null;
		}
		if (entries.length != 1 || entries[0].params.length != 1) {
			return fail(code, "attribute " + field.name + " needs one " + name + " value", field.pos);
		}
		return literalString(entries[0].params[0], code, field.name + " " + name);
	}

	static function metadataChoice(field:ClassField, name:String, choices:Array<String>, code:String):Null<String> {
		final entries = field.meta.extract(name);
		if (entries.length == 0) {
			return null;
		}
		if (entries.length != 1 || entries[0].params.length != 1) {
			return fail(code, "attribute " + field.name + " needs one " + name + " value", field.pos);
		}
		final expression = entries[0].params[0];
		final expectedOwner = name == ":wpSource" ? "wordpress.hx.gutenberg.block.AttributeSource" : "wordpress.hx.gutenberg.block.AttributeRole";
		validateChoiceOwner(field.name, expression, expectedOwner, code);
		final terminal = terminalName(expression);
		final value = switch terminal {
			case "Attribute": "attribute";
			case "Text": "text";
			case "RichText": "rich-text";
			case "Html": "html";
			case "Raw": "raw";
			case "Content": "content";
			case "Local": "local";
			case _: fail(code, "attribute " + field.name + " uses an unknown typed " + name + " value", expression.pos);
		};
		if (!choices.contains(value)) {
			return fail(code, "attribute " + field.name + " uses unsupported " + name + " value " + value, expression.pos);
		}
		return value;
	}

	static function validateChoiceOwner(fieldName:String, expression:Expr, expectedOwner:String, code:String):Void {
		final actualType = Context.typeof(expression);
		final expectedName = expectedOwner.substr(expectedOwner.lastIndexOf(".") + 1);
		final ownerMatches = switch actualType {
			case TAbstract(reference, parameters) if (parameters.length == 0): final declaration = reference.get(); declaration.module == expectedOwner && declaration.name == expectedName;
			case _:
				false;
		};
		if (!ownerMatches) {
			fail(code, "attribute "
				+ fieldName
				+ " must use a typed "
				+ expectedOwner
				+ " value, found "
				+ TypeTools.toString(actualType), expression.pos);
		}
	}

	static function validateSource(name:String, source:Null<String>, selector:Null<String>, htmlAttribute:Null<String>, position:Position):Void {
		switch source {
			case "attribute":
				if (selector == null || htmlAttribute == null) {
					fail("WPX6013", "attribute source " + name + " requires @:wpSelector and @:wpAttribute", position);
				}
			case "text" | "rich-text" | "html":
				if (selector == null || htmlAttribute != null) {
					fail("WPX6013", "markup source " + name + " requires @:wpSelector and forbids @:wpAttribute", position);
				}
			case "raw":
				if (selector != null || htmlAttribute != null) {
					fail("WPX6013", "raw source " + name + " does not accept selector or HTML attribute metadata", position);
				}
			case null:
				if (selector != null || htmlAttribute != null) {
					fail("WPX6013", "stored attribute " + name + " cannot declare markup extraction fields without @:wpSource", position);
				}
			case _:
		}
	}

	static function literalString(expression:Expr, code:String, label:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)) if (value != ""): value;
			case _: fail(code, label + " must be a non-empty string literal", expression.pos);
		};
	}

	static function terminalName(expression:Expr):Null<String> {
		return switch expression.expr {
			case EConst(CIdent(name)): name;
			case EField(_, name): name;
			case _: null;
		};
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
#end
