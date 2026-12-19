package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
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
	- for the block and transform scopes, a block that no variation matches
	  shows the first default without `isActive` as active, while a
	  variation picker takes the last default (`getDefaultBlockVariation`);
	  of two variations with one name the first counts (`getUniqueItemsByName`).

	Each attribute value is checked against the block's attributes class, as
	`EditAttributes.set` checks a value, and must be a literal: `block.json`
	holds it as written.
**/
class BlockVariations {
	static final ICON = ~/^[a-z][a-z0-9-]*$/;

	/** The keys of a variation in the pinned schema that WordPressHx does not type yet. */
	static final UNTYPED_KEYS = ["category", "keywords", "example"];

	/**
		Attributes that WordPress 7.0 gives a block for a support (`className`,
		`anchor`, `align`, `style`, the color, font and layout ones,
		`allowedBlocks`, `ariaLabel`, `fitText`, `settings`) or gives every
		block (`lock`, `metadata`), which an attributes class does not declare.
	**/
	static final SUPPORT_ATTRIBUTES = [
		"align",
		"allowedBlocks",
		"anchor",
		"ariaLabel",
		"backgroundColor",
		"borderColor",
		"className",
		"fitText",
		"fontFamily",
		"fontSize",
		"gradient",
		"layout",
		"lock",
		"metadata",
		"settings",
		"style",
		"textColor"
	];

	/** The `VariationScope` value of each scope string, as an author writes it. */
	static final SCOPE_NAMES = ["inserter" => "Inserter", "block" => "Block", "transform" => "Transform"];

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
		// The default variations, with the scopes where the editor offers each.
		final defaults:Array<{
			final variation:String;
			final scopes:Array<String>;
			final active:Bool;
			final unscoped:Bool;
		}> = [];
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
			// The editor reads `scope` as written, and a variation without it as `inserter` and `block` (getBlockVariations).
			final scopes = scopeExpr == null ? ["inserter", "block"] : scope(scopeExpr, name);
			if (isDefault) {
				// The inserter lists every default and leaves out the block (getInserterItems). For the block and
				// transform scopes, a block that no variation matches shows the first default without isActive as
				// active (getActiveBlockVariation), and a variation picker takes the last default
				// (getDefaultBlockVariation): two such defaults that share one of those scopes disagree there.
				final active = isActiveExpr != null;
				final unscoped = scopeExpr == null;
				for (other in defaults) {
					final shared = scopes.filter(scope -> scope != "inserter" && other.scopes.contains(scope));
					if (shared.length > 0 && !active && !other.active) {
						final implicit = unscoped || other.unscoped;
						fail("WPX6036",
							"`variations` makes both `"
							+ other.variation
							+ "` and `"
							+ name
							+ "` defaults without `isActive`, and both have the "
							+ listed([for (scope in shared) SCOPE_NAMES.get(scope) ?? scope], "and")
							+ (shared.length == 1 ? " scope" : " scopes")
							+ (implicit ? " (a variation without `scope` has `Inserter` and `Block`)" : "")
							+ ": when no variation matches, the editor shows the first as active, and a variation picker takes the last. Fix: "
							+ (implicit ? "Write `scope: [Inserter]` on both, or keep" : "Keep")
							+ " `isDefault: true` on one, or give one an `isActive`.",
							defaultPosition);
					}
				}
				defaults.push({
					variation: name,
					scopes: scopes,
					active: active,
					unscoped: unscoped
				});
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
				// Inserting a variation creates its inner blocks (getItemFromVariation); the toolbar's switcher and the
				// inspector set only its attributes (onBlockVariationTransform), and the placeholder's picker of the
				// block scope is not wrapped.
				if (!scopes.contains("inserter")) {
					final reasons:Array<String> = [];
					if (scopes.contains("transform")) {
						reasons.push("the switcher sets only attributes");
					}
					if (scopes.contains("block")) {
						reasons.push("a WordPressHx block shows no variation picker");
					}
					fail("WPX6036",
						"The variation `"
						+ name
						+ "` gives inner blocks, but its `scope` is `"
						+ scopeCode(scopes)
						+ "`: "
						+ reasons.join(", and ")
						+ ", so nothing creates the blocks. Fix: Write `scope: "
						+ scopeCode(["inserter"].concat(scopes))
						+ "`, or remove `innerBlocks`.",
						innerBlocksExpr.pos);
				}
				final template = InnerBlocksBuilder.variationTemplate(innerBlocksExpr);
				values.push({name: "innerBlocks", value: template.json});
				templates.push({variation: name, entries: template.entries, position: innerBlocksExpr.pos});
			}
			if (scopeExpr != null) {
				values.push({name: "scope", value: ArrayValue([for (scope in scopes) StringValue(scope)])});
			}
			if (isActiveExpr != null) {
				final active = isActive(isActiveExpr, attributes, blockName, name, set);
				values.push({name: "isActive", value: ArrayValue([for (attribute in active) StringValue(attribute)])});
				// The block toolbar shows as active the variation whose isActive attributes match the most, the first of
				// those that match as many, of every scope (getActiveBlockVariation, useBlockDisplayTitle): a later
				// variation with the same attributes and values never shows there.
				final sorted = active.copy();
				sorted.sort(compareText);
				final key = [
					for (attribute in sorted)
						attribute + "=" + BlockJson.encode(setValues.get(attribute))
				].join("\n");
				final earlier = Lambda.find(activeValues, other -> other.values == key);
				if (earlier != null) {
					final extra = Lambda.find(set, attribute -> !active.contains(attribute) && activeCandidate(attributes, attribute));
					fail("WPX6036", "The variations `"
						+ earlier.variation
						+ "` and `"
						+ name
						+ "` both set "
						+ [
							for (attribute in active)
								"`" + attribute + "` to `" + BlockJson.encode(setValues.get(attribute)) + "`"
						].join(" and ")
							+ (active.length == 1 ? ", the attribute" : ", the attributes")
							+ " of their `isActive`, so the block toolbar never shows `"
							+ name
							+ "` as active: it shows the first that matches. Fix: Set another "
							+ (active.length == 1 ? "`" + active[0] + "`" : "value for " + listed(active))
							+ " in `"
							+ name
							+ "`, or add another attribute that `"
							+ name
							+ "` sets to its `isActive`"
							+ (extra == null ? "" : ", such as `" + extra + "`")
							+ ".", isActiveExpr.pos);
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
		if (attribute == null && SUPPORT_ATTRIBUTES.contains(field.field)) {
			return fail("WPX6036",
				subject
				+ "'s `attributes` set `"
				+ field.field
				+
				"`, an attribute that WordPress adds to a block for a support or to every block: WordPressHx does not type those in a variation yet. Fix: Remove `"
				+ field.field
				+ "`.",
				field.expr.pos);
		}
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
		final unsafe = unsafeExpr(value);
		if (unsafe != null) {
			return fail("WPX6036",
				subject
				+ " sets `"
				+ field.field
				+ "` to `"
				+ written(value)
				+ "`, where `"
				+ unsafe
				+ "` skips the type check, so `block.json` could hold a value that is not "
				+ article(expected)
				+ " `"
				+ expected
				+ "`. Fix: Write "
				+ article(expected)
				+ " `"
				+ expected
				+ "` literal.",
				value.pos);
		}
		switch value.expr {
			case EConst(CIdent("null")):
				// The parser drops a stored null as of the wrong type (getBlockAttributes), so the block has its default.
				return fail("WPX6036",
					subject
					+ " sets `"
					+ field.field
					+ "` to `null`, which the editor reads back as the attribute's default after a reload. Fix: Leave `"
					+ field.field
					+ "` out, and the block starts with its default.",
					value.pos);
			case _:
		}
		final complexType = TypeTools.toComplexType(attribute.fieldType);
		final typed = if (EditAttributesBuilder.containsEnum(attribute.fieldType)) {
			// An enum constructor resolves against the attribute's type, so the value is typed with it.
			try {
				Context.typeExpr({expr: ECheckType(value, complexType), pos: value.pos});
			} catch (_:Error) {
				wrongType(subject, field, blockName, expected, null, constructorsFix(attribute));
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
				+ written(value)
				+ "`, which is not a literal: `block.json` holds the value as written. Fix: Write a literal or an inline constant.",
				value.pos);
		}
		// What the value comes out as, checked against the attribute's own type: a value checked against a weak type, or an
		// inline constant made with a conversion, passes the checks above with a value of another type.
		if (!fitsType(json, attribute.fieldType, [for (name in attribute.enumNames) name])) {
			return fail("WPX6036",
				subject
				+ " sets `"
				+ field.field
				+ "` to `"
				+ written(value)
				+ "`, which comes out as `"
				+ BlockJson.encode(json)
				+ "` in `block.json`, not "
				+ article(expected)
				+ " `"
				+ expected
				+ "`: something in it skipped the type check. Fix: Write "
				+ (constructorsFix(attribute) ?? article(expected) + " `" + expected + "` literal")
				+ ".",
				value.pos);
		}
		return json;
	}

	/**
		Whether `json` is a value of the attribute type `type`: an integer for
		an `Int`, a number for a `Float`, a boolean, a string, one of
		`enumValues` for an enum, and an array of those for an `Array`.
	**/
	static function fitsType(json:JsonValue, type:Type, enumValues:Array<String>):Bool {
		return switch [Context.follow(type), json] {
			case [TAbstract(_.get().name => "Int", _), NumberValue(source)]: ~/^-?[0-9]+$/.match(source);
			case [TAbstract(_.get().name => "Float", _), NumberValue(_)]: true;
			case [TAbstract(_.get().name => "Bool", _), BoolValue(_)]: true;
			case [TInst(_.get().name => "String", _), StringValue(_)]: true;
			case [TEnum(_, _), StringValue(value)]: enumValues.contains(value);
			case [TInst(_.get().name => "Array", [item]), ArrayValue(items)]: Lambda.foreach(items, value -> fitsType(value, item, enumValues));
			case _: false;
		};
	}

	/** For an enum attribute, a fix that names its constructors; null for another attribute. */
	static function constructorsFix(attribute:BlockAttribute):Null<String> {
		return switch Context.follow(attribute.fieldType) {
			case TEnum(reference, _): "one of its constructors, " + listed(reference.get().names);
			case _: null;
		};
	}

	/**
		The first type conversion (an `ECast` node) or unchecked block (an
		`EUntyped` node) in `expression`, as written, which would let a value of
		another type through the type check; null without one.
	**/
	static function unsafeExpr(expression:Expr):Null<String> {
		return switch expression.expr {
			case ECast(_, _) | EUntyped(_): written(expression);
			case _:
				var found:Null<String> = null;
				ExprTools.iter(expression, inner -> found = found ?? unsafeExpr(inner));
				found;
		};
	}

	static function wrongType<T>(subject:String, field:ObjectField, blockName:String, expected:String, found:Null<String>, ?fix:String):T {
		return fail("WPX6036",
			subject
			+ " sets `"
			+ field.field
			+ "` to `"
			+ written(field.expr)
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
			+ (fix ?? article(expected) + " `" + expected + "`")
			+ ".",
			field.expr.pos);
	}

	/** `expression` as written: Haxe prints a parenthesized type check, `("x" : T)`, with its parentheses twice. */
	static function written(expression:Expr):String {
		return switch expression.expr {
			case EParenthesis(inner = {expr: ECheckType(_, _)}): ExprTools.toString(inner);
			case _: ExprTools.toString(expression);
		};
	}

	/** `scope`: an array literal of `VariationScope` names, each once, as the strings that `block.json` holds. */
	static function scope(expression:Expr, variation:String):Array<String> {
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
		final scopes:Array<String> = [];
		for (value in written) {
			final scope = BlockSupports.enumValue(value, "VariationScope", "A variation's `scope` names", "", "WPX6036");
			if (scopes.contains(scope)) {
				fail("WPX6036", "A variation's `scope` names `" + ExprTools.toString(value) + "` twice. Fix: Remove one of them.", value.pos);
			}
			scopes.push(scope);
		}
		// The block scope is that of the variation picker of a block's placeholder (BlockVariationPicker), which no
		// WordPressHx view shows.
		if (scopes.length == 1 && scopes[0] == "block") {
			fail("WPX6036",
				"A variation's `scope` is `[Block]`, the variation picker of a block's placeholder, which a WordPressHx block does not show, so the editor offers `" +
				variation + "` nowhere. Fix: Write `scope: [Inserter]` or `scope: [Transform]`, or add one of them to `[Block]`.",
				expression.pos);
		}
		return scopes;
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
			final attribute = Lambda.find(attributes, attribute -> attribute.name == name);
			if (attribute == null) {
				return fail("WPX6036",
					"`isActive` names `"
					+ name
					+ "`, which is not an attribute of `"
					+ blockName
					+ "`. Fix: Name "
					+ listed([for (attribute in attributes) attribute.name])
					+ ".",
					value.pos);
			}
			// The editor matches an array only while it is the same object (matchesAttributes), so a reloaded block's array
			// never matches; and the serializer leaves out an attribute of the local role (getCommentAttributes), so a
			// reload gives its default.
			final reloaded = attribute.typeName == "array" ? "an array, which the editor matches only while it is the same object" : attribute.role == "local" ? "whose role is `Local`: WordPress does not save it" : null;
			if (reloaded != null) {
				final other = Lambda.find(set, attribute -> attribute != name && activeCandidate(attributes, attribute));
				fail("WPX6036",
					"`isActive` names `"
					+ name
					+ "`, "
					+ reloaded
					+ ", so after a reload `"
					+ variation
					+ "` no longer shows as active. Fix: Remove `"
					+ name
					+ "` from `isActive`"
					+ (other == null ? ", and name an attribute that `" + variation + "` sets and the block saves." : ", and name one that `"
						+ variation
						+ "` sets, such as `"
						+ other
						+ "`."),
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

	/** Whether `isActive` may name the attribute `name`: one that the block saves, of a type that the editor matches by value. */
	static function activeCandidate(attributes:Array<BlockAttribute>, name:String):Bool {
		final attribute = Lambda.find(attributes, attribute -> attribute.name == name);
		return attribute != null && attribute.typeName != "array" && attribute.role != "local";
	}

	/** Scope strings as an author writes them: `[Inserter, Transform]`. */
	static function scopeCode(scopes:Array<String>):String {
		return "[" + [for (scope in scopes) SCOPE_NAMES.get(scope) ?? scope].join(", ") + "]";
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	/**
		A non-empty string literal, single-quoted only without `$`. For text
		that WordPress translates (`translated`), the fix says that `tr` is not
		needed, with the call's own text as its example.
	**/
	static function literal(expression:Expr, key:String, example:String, translated = false):String {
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
			case _ if (translated):
				final text = switch expression.expr {
					case ECall(_, [{expr: EConst(CString(written, _))}]) if (written.length > 0 && written.indexOf("$") < 0): written;
					case _: example;
				};
				fail("WPX6036",
					"A block variation's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, not a non-empty string literal. Fix: Write the "
					+ key
					+ " in double quotes, as in `"
					+ key
					+ ": \""
					+ text
					+ "\"`. WordPress translates block.json "
					+ key
					+ "s itself, so `tr` is not needed.",
					expression.pos);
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
		final value = literal(expression, key, "Wide", true);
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

	/** `names` quoted, as "`a`, `b` or `c`", or with `conjunction` in place of "or". */
	static function listed(names:Array<String>, conjunction = "or"):String {
		final quoted = [for (name in names) "`" + name + "`"];
		return quoted.length <= 1 ? quoted.join("") : quoted.slice(0, quoted.length - 1).join(", ")
			+ " "
			+ conjunction
			+ " "
			+ quoted[quoted.length - 1];
	}
}
#end
