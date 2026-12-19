package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.TypeTools;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;
import wordpress.hx.gutenberg.block._internal.BlockModel.VariationTemplate;

/**
	A block's `variations`, as `block.json` writes them (schemas/json/block.json
	at the pinned Gutenberg commit): an array literal of objects with a `name`
	and a `title`, and optionally a `description`, an `icon` (a Dashicon
	name, as the block's own `icon`), the `attributes` the variation sets,
	the `innerBlocks` it starts with, its `scope`, the attributes that tell
	it in `isActive`, and `isDefault`.

	The editor reads them as the pinned Gutenberg does:

	- the inserter lists a variation of the `inserter` scope, and leaves out
	  the block itself when one of them is the default (`getInserterItems`);
	  a variation without `scope` has `inserter` and `block`
	  (`getBlockVariations`);
	- inserting one gives the block its `attributes` and creates its
	  `innerBlocks` (`getItemFromVariation`, `createBlocksFromInnerBlocksTemplate`);
	- the active variation is the one whose `isActive` attributes all have
	  the values its `attributes` set, the most of them winning; an
	  attribute that the block does not have is skipped, and one that the
	  variation does not set never matches (`getActiveBlockVariation`);
	- of two defaults the last one counts (`getDefaultBlockVariation`), and
	  of two variations with one name the first (`getUniqueItemsByName`).

	Each attribute value is checked against the block's attributes class, as
	`EditAttributes.set` checks a value, and must be a literal: `block.json`
	holds it as written.
**/
class BlockVariations {
	static final ICON = ~/^[a-z][a-z0-9-]*$/;

	/** The keys of a variation in the pinned schema that WordPressHx does not type yet. */
	static final UNTYPED_KEYS = ["category", "keywords", "example"];

	/** `variations` of the block `blockName`, whose attributes are `attributes`. */
	public static function parse(expression:Expr, attributes:Array<BlockAttribute>,
			blockName:String):{final json:JsonValue; final templates:Array<VariationTemplate>;} {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case EConst(CString(_,
				_)): fail("WPX6036",
					"`variations` is `" + ExprTools.toString(expression) +
					"`, not an array literal: WordPressHx writes the variations into `block.json` and does not take a PHP file of them. Fix: Write `variations: [{name: \"wide\", title: \"Wide\"}, ...]`.",
					expression.pos);
			case _: fail("WPX6036",
					"`variations` is `" + ExprTools.toString(expression) +
					"`, not an array literal. Fix: Write `variations: [{name: \"wide\", title: \"Wide\"}, ...]`.",
					expression.pos);
		};
		if (entries.length == 0) {
			fail("WPX6036", "`variations` is empty. Fix: Declare the variations, or remove `variations`.", expression.pos);
		}
		final variations:Array<JsonValue> = [];
		final templates:Array<VariationTemplate> = [];
		final names:Array<String> = [];
		// What each variation's `isActive` attributes must hold for the editor to show it as active, by variation.
		final activeValues:Array<{final variation:String; final values:String;}> = [];
		var defaultName:Null<String> = null;
		for (entry in entries) {
			final fields = switch entry.expr {
				case EObjectDecl(fields): fields;
				case _: fail("WPX6036",
						"A block variation is `" + ExprTools.toString(entry) + "`, not an object literal. Fix: Write `{name: \"wide\", title: \"Wide\"}`.",
						entry.pos);
			};
			var name:Null<String> = null;
			var title:Null<String> = null;
			var description:Null<String> = null;
			var icon:Null<String> = null;
			var attributesExpr:Null<Expr> = null;
			var innerBlocksExpr:Null<Expr> = null;
			var scopeExpr:Null<Expr> = null;
			var isActiveExpr:Null<Expr> = null;
			var isDefault = false;
			var defaultPosition = entry.pos;
			final seen:Array<String> = [];
			for (field in fields) {
				if (seen.contains(field.field)) {
					fail("WPX6036", "A block variation sets `" + field.field + "` twice. Fix: Remove one of them.", field.expr.pos);
				}
				seen.push(field.field);
				switch field.field {
					case "name":
						name = literal(field.expr, "name", "wide");
					case "title":
						title = text(field.expr, "title", "the inserter shows it");
					case "description":
						description = text(field.expr, "description", "the inserter shows it");
					case "icon":
						icon = literal(field.expr, "icon", "index-card");
						if (!ICON.match(icon)) {
							fail("WPX6036",
								"A block variation's `icon` is `"
								+ ExprTools.toString(field.expr)
								+ "`, not a Dashicon name. Fix: Write the name in lowercase with `-`, as in `icon: \""
								+ iconSuggestion(icon)
								+ "\"`.",
								field.expr.pos);
						}
					case "attributes":
						attributesExpr = field.expr;
					case "innerBlocks":
						innerBlocksExpr = field.expr;
					case "scope":
						scopeExpr = field.expr;
					case "isActive":
						isActiveExpr = field.expr;
					case "isDefault":
						isDefault = switch field.expr.expr {
							case EConst(CIdent("true")): true;
							case EConst(CIdent("false")): false;
							case _: fail("WPX6036",
									"A block variation's `isDefault` is `" + ExprTools.toString(field.expr) +
									"`, not `true` or `false`. Fix: Write `isDefault: true`, or leave it out.",
									field.expr.pos);
						};
						defaultPosition = field.expr.pos;
					case key if (UNTYPED_KEYS.contains(key)):
						fail("WPX6036", "A block variation's `" + key + "` is not typed yet. Fix: Remove `" + key + "`.", field.expr.pos);
					case key:
						fail("WPX6036",
							"A block variation has no `"
							+ key
							+
							"`: WordPressHx takes `name`, `title`, `description`, `icon`, `attributes`, `innerBlocks`, `scope`, `isActive` and `isDefault`. Fix: Remove `"
							+ key
							+ "`, or rename it to one of them.",
							field.expr.pos);
				}
			}
			if (name == null || title == null) {
				fail("WPX6036", "A block variation needs a `name` and a `title`. Fix: Write `{name: \"wide\", title: \"Wide\"}`.", entry.pos);
			}
			if (names.contains(name)) {
				fail("WPX6036", "`variations` names the variation `" + name + "` twice. Fix: Remove one of them, or rename one.", entry.pos);
			}
			names.push(name);
			if (isDefault) {
				if (defaultName != null) {
					fail("WPX6036",
						"`variations` makes both `"
						+ defaultName
						+ "` and `"
						+ name
						+ "` the default variation, but a block has only one. Fix: Keep `isDefault: true` on one of them.",
						defaultPosition);
				}
				defaultName = name;
			}
			final values:Array<JsonField> = [
				{name: "name", value: StringValue(name)},
				{name: "title", value: StringValue(title)}
			];
			if (description != null) {
				values.push({name: "description", value: StringValue(description)});
			}
			if (icon != null) {
				values.push({name: "icon", value: StringValue(icon)});
			}
			final set:Array<String> = [];
			final setValues:Map<String, JsonValue> = [];
			if (attributesExpr != null) {
				final written = switch attributesExpr.expr {
					case EObjectDecl(written): written;
					// `{}` parses as an empty block.
					case EBlock([]): [];
					case _: fail("WPX6036",
							"A block variation's `attributes` are `"
							+ ExprTools.toString(attributesExpr)
							+ "`, not an object literal. Fix: Write them in the declaration, as in `attributes: "
							+ attributeExample(attributes)
							+ "`.",
							attributesExpr.pos);
				};
				final attributeValues:Array<JsonField> = [];
				for (field in written) {
					if (set.contains(field.field)) {
						fail("WPX6036", "A block variation's `attributes` set `" + field.field + "` twice. Fix: Remove one of them.", field.expr.pos);
					}
					set.push(field.field);
					final value = attributeValue(attributes, blockName, field, "A block variation");
					setValues.set(field.field, value);
					attributeValues.push({name: field.field, value: value});
				}
				values.push({name: "attributes", value: ObjectValue(attributeValues)});
			}
			if (innerBlocksExpr != null) {
				final template = InnerBlocksBuilder.variationTemplate(innerBlocksExpr);
				values.push({name: "innerBlocks", value: template.json});
				templates.push({variation: name, entries: template.entries, position: innerBlocksExpr.pos});
			}
			if (scopeExpr != null) {
				values.push({name: "scope", value: scope(scopeExpr, name)});
			}
			if (isActiveExpr != null) {
				final active = isActive(isActiveExpr, attributes, blockName, name, set);
				values.push({name: "isActive", value: ArrayValue([for (attribute in active) StringValue(attribute)])});
				// The editor shows as active the variation whose isActive attributes match the most, the first of those
				// that match as many (getActiveBlockVariation): a later variation with the same attributes and values
				// never shows.
				final sorted = active.copy();
				sorted.sort(compareText);
				final key = [
					for (attribute in sorted)
						attribute + "=" + BlockJson.encode(setValues.get(attribute))
				].join("\n");
				final earlier = Lambda.find(activeValues, other -> other.values == key);
				if (earlier != null) {
					fail("WPX6036",
						"The variations `"
						+ earlier.variation
						+ "` and `"
						+ name
						+ "` give their `isActive` attributes ("
						+ listed(sorted)
						+ ") the same values, so the editor never shows `"
						+ name
						+ "` as active: it shows the first that matches. Fix: Give `"
						+ name
						+ "` another value for one of them, or name another attribute that it sets in its `isActive`.",
						isActiveExpr.pos);
				}
				activeValues.push({variation: name, values: key});
			}
			if (isDefault) {
				values.push({name: "isDefault", value: BoolValue(true)});
			}
			variations.push(ObjectValue(values));
		}
		return {json: ArrayValue(variations), templates: templates};
	}

	/**
		The JSON of the value that `subject` writes for an attribute of the
		block `blockName`: the attribute must be one of `attributes`, the value
		of its type, as `EditAttributes.set` takes it, and a literal or an
		inline constant.
	**/
	public static function attributeValue(attributes:Array<BlockAttribute>, blockName:String, field:ObjectField, subject:String):JsonValue {
		final attribute = Lambda.find(attributes, attribute -> attribute.name == field.field);
		if (attribute == null) {
			return fail("WPX6036",
				subject
				+ "'s `attributes` set `"
				+ field.field
				+ "`, which is not an attribute of `"
				+ blockName
				+ "`. Fix: Name "
				+ listed([for (attribute in attributes) attribute.name])
				+ ".",
				field.expr.pos);
		}
		final value = field.expr;
		final expected = TypeTools.toString(attribute.fieldType);
		final complexType = TypeTools.toComplexType(attribute.fieldType);
		final typed = if (EditAttributesBuilder.containsEnum(attribute.fieldType)) {
			// An enum constructor resolves against the attribute's type, so the value is typed with it.
			try {
				Context.typeExpr({expr: ECheckType(value, complexType), pos: value.pos});
			} catch (_:Error) {
				wrongType(subject, field, blockName, expected, null);
			}
		} else {
			final valueType = try {
				Context.typeof(value);
			} catch (_:Error) {
				wrongType(subject, field, blockName, expected, null);
			};
			final nullValue = EditAttributesBuilder.isNullable(valueType) && !EditAttributesBuilder.isNullable(attribute.fieldType);
			if (nullValue
				|| !Context.unify(valueType, attribute.fieldType)
				|| !EditAttributesBuilder.sameAttributeType(valueType, attribute.fieldType)) {
				wrongType(subject, field, blockName, expected, TypeTools.toString(valueType));
			}
			Context.typeExpr({expr: ECheckType(value, complexType), pos: value.pos});
		};
		final json = BlockAttributeDeriver.literalJson(typed, attribute.enumNames);
		if (json == null) {
			return fail("WPX6036",
				subject
				+ " sets `"
				+ field.field
				+ "` to `"
				+ ExprTools.toString(value)
				+ "`, which is not a literal: `block.json` holds the value as written. Fix: Write a literal or an inline constant.",
				value.pos);
		}
		return json;
	}

	static function wrongType<T>(subject:String, field:ObjectField, blockName:String, expected:String, found:Null<String>):T {
		return fail("WPX6036",
			subject
			+ " sets `"
			+ field.field
			+ "` to `"
			+ ExprTools.toString(field.expr)
			+ "`"
			+ (found == null ? "" : ", " + article(found) + " `" + found + "`")
			+ ", but `"
			+ field.field
			+ "` of `"
			+ blockName
			+ "` is "
			+ article(expected)
			+ " `"
			+ expected
			+ "`. Fix: Write "
			+ article(expected)
			+ " `"
			+ expected
			+ "`.",
			field.expr.pos);
	}

	/** `scope`: an array literal of `VariationScope` names, each once. */
	static function scope(expression:Expr, variation:String):JsonValue {
		final written = switch expression.expr {
			case EArrayDecl(values): values;
			case _: fail("WPX6036",
					"A variation's `scope` is `" + ExprTools.toString(expression) + "`, not an array literal. Fix: Write `scope: [Inserter]`.", expression.pos);
		};
		if (written.length == 0) {
			fail("WPX6036",
				"A variation's `scope` is empty, so the editor offers `" + variation +
				"` nowhere. Fix: Name where, as in `scope: [Inserter]`, or remove `scope`.",
				expression.pos);
		}
		final scopes:Array<JsonValue> = [];
		final seen:Array<String> = [];
		for (value in written) {
			final scope = BlockSupports.enumValue(value, "VariationScope", "A variation's `scope` names", "", "WPX6036");
			if (seen.contains(scope)) {
				fail("WPX6036", "A variation's `scope` names `" + ExprTools.toString(value) + "` twice. Fix: Remove one of them.", value.pos);
			}
			seen.push(scope);
			scopes.push(StringValue(scope));
		}
		return ArrayValue(scopes);
	}

	/**
		`isActive`: the attributes whose values tell the variation, as string
		literals. Each must be an attribute of the block that the variation's
		`attributes` set: the editor skips an attribute the block lacks and
		never matches one the variation leaves unset.
	**/
	static function isActive(expression:Expr, attributes:Array<BlockAttribute>, blockName:String, variation:String, set:Array<String>):Array<String> {
		final example = "isActive: [\"" + (set.length > 0 ? set[0] : attributes[0].name) + "\"]";
		final written = switch expression.expr {
			case EArrayDecl(values): values;
			case _: fail("WPX6036", "`isActive` is `" + ExprTools.toString(expression) + "`, not an array of attribute names. Fix: Write `" + example + "`.",
					expression.pos);
		};
		if (written.length == 0) {
			fail("WPX6036",
				"`isActive` is empty, so the editor never shows `"
				+ variation
				+ "` as active. Fix: Name the attributes that tell it, as in `"
				+ example
				+ "`, or remove `isActive`.",
				expression.pos);
		}
		final names:Array<String> = [];
		for (value in written) {
			final name = switch value.expr {
				case EConst(CString(name, DoubleQuotes)): name;
				case EConst(CString(name, SingleQuotes)) if (name.indexOf("$") < 0): name;
				case _: fail("WPX6036",
						"`isActive` is `"
						+ ExprTools.toString(expression)
						+ "`, not an array of attribute names. Fix: Write `"
						+ example
						+ "`.", value.pos);
			};
			if (!Lambda.exists(attributes, attribute -> attribute.name == name)) {
				fail("WPX6036",
					"`isActive` names `"
					+ name
					+ "`, which is not an attribute of `"
					+ blockName
					+ "`. Fix: Name "
					+ listed([for (attribute in attributes) attribute.name])
					+ ".",
					value.pos);
			}
			if (!set.contains(name)) {
				fail("WPX6036",
					"`isActive` names `"
					+ name
					+ "`, which the variation's `attributes` do not set, so the editor never shows `"
					+ variation
					+ "` as active. Fix: Set `"
					+ name
					+ "` in `attributes`, or remove it from `isActive`.",
					value.pos);
			}
			if (names.contains(name)) {
				fail("WPX6036", "`isActive` names `" + name + "` twice. Fix: Remove one of them.", value.pos);
			}
			names.push(name);
		}
		return names;
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	/** A non-empty string literal, single-quoted only without `$`. */
	static function literal(expression:Expr, key:String, example:String):String {
		return switch expression.expr {
			case EConst(CString(value, DoubleQuotes)) if (value.length > 0): value;
			case EConst(CString(value,
				SingleQuotes)) if (value.indexOf("$") >= 0): fail("WPX6036",
					"A block variation's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, a single-quoted string with `$`, which Haxe reads as interpolation. Fix: Write it in double quotes.",
					expression.pos);
			case EConst(CString(value, SingleQuotes)) if (value.length > 0): value;
			case _: fail("WPX6036",
					"A block variation's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, not a non-empty string literal. Fix: Write it in the declaration, as in `"
					+ key
					+ ": \""
					+ example
					+ "\"`.",
					expression.pos);
		};
	}

	/** Text that the editor shows (`shown` says where): a word, and no control character. */
	static function text(expression:Expr, key:String, shown:String):String {
		final value = literal(expression, key, "Wide");
		var control = false;
		for (index in 0...value.length) {
			final character = value.charCodeAt(index);
			control = control || character < 0x20 || character == 0x7f;
		}
		if (StringTools.trim(value).length == 0 || control) {
			fail("WPX6036",
				"A block variation's `"
				+ key
				+ "` is `"
				+ ExprTools.toString(expression)
				+ "`: "
				+ shown
				+ ", so it needs a word and no control character. Fix: Write the "
				+ key
				+ ", as in `"
				+ key
				+ ": \"Wide\"`.",
				expression.pos);
		}
		return value;
	}

	/** An example of `attributes`: the block's first attribute and its default. */
	static function attributeExample(attributes:Array<BlockAttribute>):String {
		final first = attributes[0];
		final value = first.defaultValue == null ? "..." : BlockJson.encode(first.defaultValue.value);
		return "{" + first.name + ": " + value + "}";
	}

	static function iconSuggestion(icon:String):String {
		final parts = ~/[^a-z0-9]+/g.split(icon.toLowerCase()).filter(part -> part.length > 0);
		return parts.length == 0 ? "index-card" : parts.join("-");
	}

	static function article(typeName:String):String {
		return ~/^[AEIOUaeiou]/.match(typeName) ? "an" : "a";
	}

	static function listed(names:Array<String>):String {
		final quoted = [for (name in names) "`" + name + "`"];
		return quoted.length <= 1 ? quoted.join("") : quoted.slice(0, quoted.length - 1).join(", ") + " or " + quoted[quoted.length - 1];
	}
}
#end
