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
	`is-style-<name>` to the block's `className` attribute
	(`replaceActiveStyle` in packages/block-editor/src/components/block-styles/utils.js),
	and the default style is the one shown as chosen while the block has no
	`is-style-` class. A name is checked against how WordPress uses the
	class:

	- it is ASCII letters, digits, `-` and `_`: a space splits the class in
	  two (`WP_Block_Styles_Registry::register` refuses it only at run time),
	  and WordPress writes `.is-style-<name>` into theme.json selectors
	  without escaping it;
	- it does not end with `-`, and does not start with `default` unless it is
	  `default`: WordPress finds the style of a theme's theme.json styles with
	  `/\bis-style-(?!default)(\S+)\b/`
	  (`wp_get_block_style_variation_name_from_class`), which reads
	  `is-style-framed-` as `framed` and `is-style-default-dark` as no style;
	- it has no `--` before a digit: WordPress finds the class it adds for
	  those styles with `/\bis-style-(\S+?--\d+)\b/`
	  (`wp_render_block_style_variation_class_name`), which takes
	  `is-style-framed--2` for it;
	- `default` is the default style only: with no default style the panel
	  adds its own `default` entry (`getRenderedStyles`), and the editor and
	  WordPress take `is-style-default` for no style.
**/
class BlockStyles {
	static final NAME = ~/^[A-Za-z0-9_-]+$/;
	static final NUMBERED = ~/--[0-9]/;

	/** Keys an author may write for a style's CSS, as `register_block_style` and other tools take it. */
	static final CSS_KEYS = ["inlineStyle", "inline_style", "styleHandle", "style_handle", "style", "css"];

	/** The theme.json entry that a misread class keeps from applying. */
	static final THEME_STYLES = "so a theme's styles for it in theme.json (`styles.blocks.<block>.variations.<name>`) would not apply";

	/** `styles` of the block `blockName`, whose `supports` are `supports` (null without any). */
	public static function parse(expression:Expr, supports:Null<JsonValue>, blockName:String):JsonValue {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case EConst(CString(value,
				_)): fail("WPX6035",
					"`styles` is `"
					+ ExprTools.toString(expression)
					+
					"`, not an array literal. Fix: Write `styles: [{name: \"plain\", label: \"Plain\", isDefault: true}, ...]`. For the block's stylesheet, write `style: \""
					+ value
					+ "\"`.",
					expression.pos);
			case _: fail("WPX6035",
					"`styles` is `" + ExprTools.toString(expression) +
					"`, not an array literal. Fix: Write `styles: [{name: \"plain\", label: \"Plain\", isDefault: true}, ...]`.",
					expression.pos);
		};
		if (entries.length == 0) {
			fail("WPX6035", "`styles` is empty, so the block has no style to choose. Fix: Name the styles, or remove `styles`.", expression.pos);
		}
		if (removesClassName(supports)) {
			fail("WPX6035",
				"`styles` needs the block's `className` attribute, which `supports: {customClassName: false}` removes, so a chosen style is not saved. Fix: Remove `customClassName: false`, or remove `styles`.",
				expression.pos);
		}
		final blockClass = "wp-block-" + StringTools.replace(blockName, "/", "-");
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
						name = styleName(field.expr);
					case "label":
						label = literal(field.expr, "label");
						if (StringTools.trim(label).length == 0 || hasControlCharacter(label)) {
							fail("WPX6035",
								"A block style's `label` is `" + ExprTools.toString(field.expr) +
								"`: the Styles panel shows it, so it needs a word and no control character. Fix: Write the label, as in `label: \"Framed\"`.",
								field.expr.pos);
						}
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
					case key if (CSS_KEYS.contains(key)):
						fail("WPX6035",
							"A block style has no `"
							+ key
							+ "`: block.json's styles take only `name`, `label` and `isDefault`. Fix: Remove `"
							+ key
							+ "`, and put the style's CSS in the block's `style` stylesheet under `."
							+ blockClass
							+ ".is-style-"
							+ (name ?? "<name>")
							+ "`.",
							field.expr.pos);
					case key:
						fail("WPX6035",
							"A block style has no `"
							+ key
							+ "`: block.json's styles take only `name`, `label` and `isDefault`. Fix: Remove `"
							+ key
							+ "`, or rename it to `name`, `label` or `isDefault`.",
							field.expr.pos);
				}
			}
			if (name == null || label == null) {
				fail("WPX6035", "A block style needs a `name` and a `label`. Fix: Write `{name: \"framed\", label: \"Framed\"}`.", entry.pos);
			}
			if (names.contains(name)) {
				fail("WPX6035", "`styles` names the style `" + name + "` twice. Fix: Remove one of them, or rename one.", entry.pos);
			}
			names.push(name);
			if (name == "default" && !isDefault) {
				fail("WPX6035",
					"`styles` names a style `default` that is not the default style: the editor and WordPress take `is-style-default` for no style. Fix: Write `isDefault: true` on it, or name it another word.",
					entry.pos);
			}
			if (isDefault) {
				if (defaultName != null) {
					fail("WPX6035",
						"`styles` makes both `"
						+ defaultName
						+ "` and `"
						+ name
						+ "` the default style, but a block has only one. Fix: Keep `isDefault: true` on one of them.",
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

	/** A style's `name`, checked against how WordPress uses `is-style-<name>`. */
	static function styleName(expression:Expr):String {
		final name = literal(expression, "name");
		if (!whole(NAME, name)) {
			fail("WPX6035",
				"`styles` names a style `"
				+ name
				+
				"`, which is not a plain class name: WordPress adds `is-style-<name>` to the block's class and to CSS selectors as it is. Fix: Write ASCII letters, digits, `-` and `_` only, as in `"
				+ suggestion(name)
				+ "`.",
				expression.pos);
		}
		if (StringTools.endsWith(name, "-")) {
			final trimmed = ~/-+$/.replace(name, "");
			fail("WPX6035",
				"`styles` names a style `"
				+ name
				+ "`, which ends with `-`: WordPress reads `is-style-"
				+ name
				+ "` as the style `"
				+ name.substr(0, name.length - 1)
				+ "`, "
				+ THEME_STYLES
				+ ". Fix: Remove the last `-`, as in `"
				+ (trimmed.length == 0 ? "framed" : trimmed)
				+ "`.",
				expression.pos);
		}
		if (NUMBERED.match(name)) {
			fail("WPX6035",
				"`styles` names a style `"
				+ name
				+ "`, which has `--` before a digit: WordPress writes its own theme.json classes in that form and would mistake this one for one of them, "
				+ THEME_STYLES
				+ ". Fix: Write one `-`, as in `"
				+ ~/-{2,}([0-9])/g.replace(name, "-$1")
				+ "`.",
				expression.pos);
		}
		if (StringTools.startsWith(name, "default") && name != "default") {
			final rest = ~/^default[-_]+([A-Za-z0-9].*)$/;
			fail("WPX6035",
				"`styles` names a style `"
				+ name
				+ "`: WordPress reads a class that starts with `is-style-default` as no style, "
				+ THEME_STYLES
				+ ". Fix: Start the name with another word, as in `"
				+ (rest.match(name) ? rest.matched(1) : "standard")
				+ "`.",
				expression.pos);
		}
		return name;
	}

	/** A non-empty string literal, single-quoted only without `$`: the style's `name` or `label`. */
	static function literal(expression:Expr, key:String):String {
		return switch expression.expr {
			case EConst(CString(value, DoubleQuotes)) if (value.length > 0): value;
			case EConst(CString(value,
				SingleQuotes)) if (value.indexOf("$") >= 0): fail("WPX6035",
					"A block style's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, a single-quoted string with `$`, which Haxe reads as interpolation. Fix: Write it in double quotes.",
					expression.pos);
			case EConst(CString(value, SingleQuotes)) if (value.length > 0): value;
			case _ if (key == "label"): fail("WPX6035",
					"A block style's `label` is `" + ExprTools.toString(expression) +
					"`, not a non-empty string literal. Fix: Write the text in double quotes, as in `label: \"Framed\"`. WordPress translates block.json labels itself, so `tr` is not needed.",
					expression.pos);
			case _: fail("WPX6035",
					"A block style's `"
					+ key
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, not a non-empty string literal. Fix: Write it in the declaration, as in `"
					+ key
					+ ": \"framed\"`.",
					expression.pos);
		};
	}

	/** Whether `supports` turns off the `className` attribute that a chosen style is stored in. */
	static function removesClassName(supports:Null<JsonValue>):Bool {
		return switch supports {
			case ObjectValue(fields): Lambda.exists(fields, field -> field.name == "customClassName" && field.value.match(BoolValue(false)));
			case _: false;
		};
	}

	static function hasControlCharacter(value:String):Bool {
		for (index in 0...value.length) {
			final character = value.charCodeAt(index);
			if (character < 0x20 || character == 0x7f) {
				return true;
			}
		}
		return false;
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
