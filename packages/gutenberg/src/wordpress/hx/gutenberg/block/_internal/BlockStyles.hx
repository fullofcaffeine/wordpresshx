package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;

/**
	A block's `styles`, as `block.json` writes them (schemas/json/block.json
	at the pinned Gutenberg commit): an array literal of objects with a
	`name`, a `label` and, on at most one, `isDefault: true`.

	The editor's Styles panel lists them by label; choosing one adds
	`is-style-<name>` to the block's class (`replaceActiveStyle` in
	packages/block-editor/src/components/block-styles/utils.js), and the
	default style is the one shown as chosen while the block has no
	`is-style-` class. So a name must be a fragment of a class: WordPress
	refuses a name with a space (`WP_Block_Styles_Registry::register`), and
	this takes letters, digits, `-` and `_`, which a class holds without
	escaping.
**/
class BlockStyles {
	static final NAME = ~/^[A-Za-z0-9_-]+$/;

	public static function parse(expression:Expr):JsonValue {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: fail("WPX6035",
					"`styles` is `" + ExprTools.toString(expression) +
					"`, not an array literal. Fix: Write `styles: [{name: \"plain\", label: \"Plain\", isDefault: true}, ...]`.",
					expression.pos);
		};
		if (entries.length == 0) {
			fail("WPX6035", "`styles` is empty, so the block has no style to choose. Fix: Name the styles, or remove `styles`.", expression.pos);
		}
		final styles:Array<JsonValue> = [];
		final names:Array<String> = [];
		var defaultName:Null<String> = null;
		for (entry in entries) {
			final fields = switch entry.expr {
				case EObjectDecl(fields): fields;
				case _: fail("WPX6035",
						"A block style is `" + ExprTools.toString(entry) + "`, not an object literal. Fix: Write `{name: \"framed\", label: \"Framed\"}`.",
						entry.pos);
			};
			var name:Null<String> = null;
			var label:Null<String> = null;
			var isDefault = false;
			var defaultPosition = entry.pos;
			final seen:Array<String> = [];
			for (field in fields) {
				if (seen.contains(field.field)) {
					fail("WPX6035", "A block style sets `" + field.field + "` twice. Fix: Remove one of them.", field.expr.pos);
				}
				seen.push(field.field);
				switch field.field {
					case "name":
						name = literal(field.expr, "name");
						if (!whole(NAME, name)) {
							fail("WPX6035",
								"`styles` names a style `"
								+ name
								+
								"`, which is not a CSS class fragment: WordPress adds `is-style-<name>` to the block's class. Fix: Write letters, digits, `-` and `_` only, as in `"
								+ suggestion(name)
								+ "`.",
								field.expr.pos);
						}
					case "label":
						label = literal(field.expr, "label");
					case "isDefault":
						isDefault = switch field.expr.expr {
							case EConst(CIdent("true")): true;
							case EConst(CIdent("false")): false;
							case _: fail("WPX6035",
									"A block style's `isDefault` is `" + ExprTools.toString(field.expr) +
									"`, not `true` or `false`. Fix: Write `isDefault: true`, or leave it out.",
									field.expr.pos);
						};
						defaultPosition = field.expr.pos;
					case _:
						fail("WPX6035",
							"A block style has no `"
							+ field.field
							+ "`: block.json's styles take only `name`, `label` and `isDefault`. Fix: Remove `"
							+ field.field
							+ "`, and put the style's CSS in the block's stylesheet under `.is-style-"
							+ (name ?? "<name>")
							+ "`.",
							field.expr.pos);
				}
			}
			if (name == null || label == null) {
				fail("WPX6035", "A block style needs a `name` and a `label`. Fix: Write `{name: \"framed\", label: \"Framed\"}`.", entry.pos);
			}
			if (names.contains(name)) {
				fail("WPX6035", "`styles` names the style `" + name + "` twice. Fix: Remove one of them.", entry.pos);
			}
			names.push(name);
			if (isDefault) {
				if (defaultName != null) {
					fail("WPX6035",
						"`styles` makes both `"
						+ defaultName
						+ "` and `"
						+ name
						+ "` the default style, and a block has one. Fix: Keep `isDefault: true` on one of them.",
						defaultPosition);
				}
				defaultName = name;
			}
			final values:Array<JsonField> = [
				{name: "name", value: StringValue(name)},
				{name: "label", value: StringValue(label)}
			];
			if (isDefault) {
				values.push({name: "isDefault", value: BoolValue(true)});
			}
			styles.push(ObjectValue(values));
		}
		return ArrayValue(styles);
	}

	/** A non-empty string literal: the style's `name` or `label`. */
	static function literal(expression:Expr, key:String):String {
		return switch expression.expr {
			case EConst(CString(value, DoubleQuotes)) if (value.length > 0): value;
			case _: fail("WPX6035",
					"A block style's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, not a non-empty string literal. Fix: Write it in the declaration, as in `"
					+ key
					+ ": \"Framed\"`.",
					expression.pos);
		};
	}

	/** A name made of the allowed characters, for a fix: other characters become `-`, in lowercase. */
	static function suggestion(name:String):String {
		final parts = ~/[^A-Za-z0-9_-]+/g.split(name.toLowerCase()).filter(part -> part.length > 0);
		return parts.length == 0 ? "framed" : parts.join("-");
	}

	static function whole(pattern:EReg, value:String):Bool {
		return pattern.match(value) && pattern.matchedPos().pos == 0 && pattern.matchedPos().len == value.length;
	}
}
#end
