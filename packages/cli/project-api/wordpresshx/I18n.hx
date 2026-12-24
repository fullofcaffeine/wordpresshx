package wordpresshx;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
#end

/**
	Translatable text, with the project's slug, a plugin's or a theme's, as the
	text domain.

	```haxe
	import wordpresshx.I18n.tr;
	import wordpresshx.I18n.trn;

	tr("Vegetarian")                                   // __( 'Vegetarian', 'recipe-cards' )
	tr("Open", {context: "verb"})                      // _x( 'Open', 'verb', 'recipe-cards' )
	tr('$dish (recipe)')                               // sprintf( __( '%1$s (recipe)', ... ), $dish )
	trn(minutes, 'Ready in $minutes minute', 'Ready in $minutes minutes')
													   // sprintf( _n( 'Ready in %1$d minute', 'Ready in %1$d minutes', $minutes, ... ), $minutes )
	```

	`tr` writes a call of WordPress's `__` (or `_x` with a `context`), and
	`trn` one of `_n` (or `_nx`), with the literal English text and the
	slug, so `wp i18n make-pot` and WordPress.org's translation
	import find every string in the generated PHP. The result is a `String`,
	escaped where it is printed only if that place escapes: server HXX
	escapes every value, but WordPress prints what a filter such as
	`the_title` returns as it is, so a translation's HTML there is HTML,
	as with core's own "Private: %s". They work
	in plugin code that stock Haxe compiles, in the markup package, which
	reflaxe.php compiles, and in the editor package, which Genes compiles to
	JavaScript: there they write `@wordpress/i18n`'s `__`, `_x`, `_n` or `_nx`
	and its `sprintf`, `make-pot` finds the strings in the built editor
	script, and WordPress gives the script its translations from the plugin's
	JSON files (block.json's `textdomain`, which wphx always sets to the slug,
	for a block's script, and
	`wp_set_script_translations` for the editor entries' script). React
	prints the result as text. Where no WordPress runs, as in `wphx test`, on
	each of its targets, they give the English text.

	The text is a string literal. In a single-quoted string, `$name` and
	`${a.b}` (a name or a chain of field reads) are values. Each becomes a
	numbered placeholder in the order of its first appearance (`%1$s` for a
	`String`, `%1$d` for an `Int`), a value named twice keeps its number, and
	`$$` is a `$`. The result goes through `sprintf`, so a `%` in the text is
	written `%%` there and stays a `%` for the reader; a text without values
	is passed as it is. For `trn`, the placeholders are numbered across both
	forms, so a value has the same number in the singular and the plural;
	the singular may leave the count out, and the count need not appear in
	either form.

	Options: `context`, a literal that tells translators which meaning a
	short text has (`_x`, `_nx`); and `comment`, a literal for translators.
	In the markup package, a PHP block comment that starts with
	`translators:` is printed on its own line, with the gettext call on the
	next, where `wp i18n make-pot` reads it and gives it to no other call:
	the `comment`, or for a text with values, as WordPress's coding
	standards require, each placeholder and the name of its value
	(`%1$d: minutes` for `$minutes` or `${recipe.minutes}`). Stock Haxe cannot print a comment in the private
	runtime, so there the `comment` is not in the PHP, and `make-pot` warns
	about each text with values (`wordpresshx-khj.1.54`). The editor package
	prints no comment yet either: that needs Genes' typed leading comment,
	which is under review upstream (`wordpresshx-khj.1.70`); until then
	`make-pot` warns about each editor text with values whose message has no
	comment elsewhere.

	A translation that names a placeholder the text does not have, such as
	`%2$s` where the text has one value, makes PHP 8's `sprintf` throw.

	Compile errors at the call: a text that is not a literal, is empty, holds
	only values, or contains a control character; a `printf` conversion such
	as `%s`, `%1$d` or `%.2f` written by hand (write a value instead); a `${...}` that
	is not a name or a chain of field reads; a value that is not a `String`
	or an `Int`, such as a `Float` (format it as a `String` first, choosing
	its digits), or that may be null (`Null<T>`); a value that is HTML or a
	URL, such as a theme template's `content`, `pagination` or `link`, which
	goes in the markup outside the text; more than four values; an
	option that is not a literal, or a `comment` that would end the PHP comment; a `trn`
	count that is not an `Int`, or may be null; and, in PHP, a call in a
	static or instance field initializer or in `__init__`, which can run when
	its class loads, before WordPress may load translations (WordPress 7.0
	then reports that loading the domain's translations "was triggered too
	early"). The editor compile refuses a translation in a static block's
	save view (the saved HTML would hold the editor's language). In the
	editor package an initializer may call `tr`: WordPress
	prints the script's translations (`setLocaleData`) before the script, so
	they are there when it runs. A PHP call reachable from a hook that fires
	before `after_setup_theme`, such as `plugins_loaded`, is not refused
	(`wordpresshx-khj.1.61`).
**/
final class I18n {
	/** Translatable text: `__( text, slug )`, or `_x( text, context, slug )` with `{context: "..."}`. **/
	public static macro function tr(text:ExprOf<String>, ?options:Expr):ExprOf<String> {
		return translate(null, [text], options);
	}

	/**
		Translatable text with a singular and a plural form, chosen by `count`
		for the site's language: `_n( single, plural, count, slug )`, or
		`_nx` with `{context: "..."}`.
	**/
	public static macro function trn(count:ExprOf<Int>, single:ExprOf<String>, plural:ExprOf<String>, ?options:Expr):ExprOf<String> {
		return translate(count, [single, plural], options);
	}

	#if macro
	/** The most values one text may hold; the markup package's `sprintf` externs take up to four. */
	static inline final MOST_VALUES = 4;

	/**
		A conversion an author might write by hand, such as `%s`, `%1$d`,
		`%5s`, `%-3d` or `%.2f`: an argument number, flags, a width and a
		precision before a conversion letter. A `%` before a space or other
		text stays text, so "100% of" is not one.
	**/
	static final CONVERSION = ~/%([0-9]+\$)?([-+0]|'.)*[0-9]*(\.[0-9]+)?[bcdeEfFgGosuxX]/;

	static final FIELD_CHAIN = ~/^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)*$/;

	/**
		The types of HTML that server HXX prints as HTML, not as text
		(`markupKind`): the raw HTML cases of `ServerHxxLowerer.childExpression`
		in packages/hxx, which a new HTML type must join here too.
	**/
	static final MARKUP_TYPES = [
		"wordpress.hx.hxx.ServerMarkup",
		"wordpress.hx.hxx.BlockContent",
		"wordpress.hx.hxx.PostContent",
		"wordpress.hx.hxx.TemplateTagHtml",
		"wordpress.hx.output.KsesHtml",
		"wordpresshx.api.RenderedContent"
	];

	static function translate(count:Null<Expr>, texts:Array<Expr>, options:Null<Expr>):Expr {
		final label = count == null ? "tr" : "trn";
		final position = Context.currentPos();
		// In JavaScript, WordPress prints the script's translations (setLocaleData) before the
		// bundle runs, so a field initializer there already sees them.
		if (!Context.defined("js") && inInitializer()) {
			PluginErrors.TranslationInInitializer.fail("`"
				+ label
				+ "` runs in "
				+ initializerName()
				+ ", which can run when the class loads, before WordPress loads translations", label, position);
		}
		final parsedOptions = readOptions(options, label);
		final context = parsedOptions.context;
		final values:Array<{key:String, expr:Expr, kind:String}> = [];
		final parsed = [for (text in texts) parse(text, values, label)];
		if (values.length > MOST_VALUES) {
			PluginErrors.TooManyTranslationValues.fail("`" + label + "` text holds " + values.length + " values, and `" + label + "` takes at most "
				+ MOST_VALUES, texts[0].pos);
		}
		final formatted = values.length > 0;
		final messages = [for (segments in parsed) message(segments, values, formatted)];
		var countExpr:Null<Expr> = null;
		if (count != null) {
			final countType = Context.typeof(count);
			if (!isExactly(countType, "Int")) {
				PluginErrors.PluralCountType.fail("`trn` count `" + PluginError.quote(ExprTools.toString(count)) + "` is a `"
					+ wordpresshx._internal.PluginError.typeText(countType) + "`, not an `Int`",
					count.pos);
			}
			if (isNullable(countType)) {
				PluginErrors.NullablePluralCount.fail("`trn` count `" + PluginError.quote(ExprTools.toString(count)) + "` has type `"
					+ wordpresshx._internal.PluginError.typeText(countType) + "`, so it may be null",
					PluginError.quote(ExprTools.toString(count)), count.pos);
			}
			countExpr = count;
		}
		final arguments = [
			for (value in values)
				value.kind == "d" ? macro Std.string(${value.expr}) : value.expr
		];
		if (Context.defined("reflaxe_php_profile")) {
			final comment = parsedOptions.comment != null ? parsedOptions.comment : formatted ? translatorsComment(values) : null;
			return markupCall(messages, countExpr, context, arguments, domain(label, position), comment == null ? null : "translators: " + comment);
		}
		// `wphx test` runs without WordPress on each of its targets.
		final testing = Context.defined("wordpress-hx-test-classes");
		if (!testing && Context.defined("php")) {
			return privateCall(messages, countExpr, context, arguments, domain(label, position));
		}
		if (!testing && Context.defined("js")) {
			return editorCall(messages, countExpr, context, [for (value in values) value.expr], domain(label, position), position);
		}
		// No WordPress: the English text, as English plurals choose it.
		final english = countExpr == null ? macro $v{messages[0]} : macro wordpresshx._internal.TextFormat.plural($countExpr, $v{messages[0]}, $v{messages[1]});
		final list = {expr: EArrayDecl(arguments), pos: position};
		return formatted ? macro wordpresshx._internal.TextFormat.format($english, $list) : english;
	}

	/**
		The editor package's call, which Genes compiles to JavaScript:
		`@wordpress/i18n`'s `__`, `_x`, `_n` or `_nx`, and its `sprintf` for a
		text with values, which takes an `Int` value as a number.
	**/
	static function editorCall(messages:Array<String>, count:Null<Expr>, context:Null<String>, values:Array<Expr>, domain:String, position:Position):Expr {
		// At the tr call's position, so a check of the typed call (a static block's save view) names the author's line.
		final call = if (count == null) {
			context == null ? macro @:pos(position) wordpress.hx.gutenberg.i18n.I18n.__($v{messages[0]},
				$v{domain}) : macro @:pos(position) wordpress.hx.gutenberg.i18n.I18n._x($v{messages[0]}, $v{context}, $v{domain});
		} else {
			context == null ? macro @:pos(position) wordpress.hx.gutenberg.i18n.I18n._n($v{messages[0]}, $v{messages[1]}, $count,
				$v{domain}) : macro @:pos(position) wordpress.hx.gutenberg.i18n.I18n._nx($v{messages[0]}, $v{messages[1]}, $count, $v{context}, $v{domain});
		};
		final all = [call].concat(values);
		return values.length == 0 ? call : macro @:pos(position) wordpress.hx.gutenberg.i18n.I18n.sprintfValues($a{all});
	}

	static function privateCall(messages:Array<String>, count:Null<Expr>, context:Null<String>, arguments:Array<Expr>, domain:String):Expr {
		final call = if (count == null) {
			context == null ? macro wordpresshx._internal.PhpGettext.text($v{messages[0]},
				$v{domain}) : macro wordpresshx._internal.PhpGettext.context($v{messages[0]}, $v{context}, $v{domain});
		} else {
			context == null ? macro wordpresshx._internal.PhpGettext.plural($v{messages[0]}, $v{messages[1]}, $count,
				$v{domain}) : macro wordpresshx._internal.PhpGettext.pluralContext($v{messages[0]}, $v{messages[1]}, $count, $v{context}, $v{domain});
		};
		final all = [call].concat(arguments);
		return arguments.length == 0 ? call : macro wordpresshx._internal.PhpGettext.sprintf($a{all});
	}

	static function markupCall(messages:Array<String>, count:Null<Expr>, context:Null<String>, arguments:Array<Expr>, domain:String,
			comment:Null<String>):Expr {
		final call = if (count == null) {
			context == null ? macro wordpress.hx.hxx._internal.Gettext.text($v{messages[0]},
				$v{domain}) : macro wordpress.hx.hxx._internal.Gettext.context($v{messages[0]}, $v{context}, $v{domain});
		} else {
			context == null ? macro wordpress.hx.hxx._internal.Gettext.plural($v{messages[0]}, $v{messages[1]}, $count,
				$v{domain}) : macro wordpress.hx.hxx._internal.Gettext.pluralContext($v{messages[0]}, $v{messages[1]}, $count, $v{context}, $v{domain});
		};
		// WordPress's coding standards require the translators: comment just before a gettext call whose text has placeholders.
		final commented = comment == null ? call : macro wordpress.hx.hxx._internal.Gettext.translators($v{comment}, $call);
		if (arguments.length == 0) {
			return commented;
		}
		final format = "format" + arguments.length;
		final all = [commented].concat(arguments);
		return macro wordpress.hx.hxx._internal.Gettext.$format($a{all});
	}

	/** The text domain: the plugin's slug, which the plugin header names as its `Text Domain`. */
	static function domain(label:String, position:Position):String {
		final slug = Context.definedValue("wordpress-hx-project-id");
		if (slug == null || slug.length == 0) {
			PluginErrors.NotBuiltByWphx.fail("Haxe was started without the plugin's slug, which `" + label + "` needs as its text domain", position);
		}
		return slug;
	}

	/**
		The `translators:` comment of a text with values: each placeholder and
		the name of the value it holds, the last field of `${a.b}`, such as
		`%1$d: minutes` or `1: dish, 2: minutes`.
	**/
	static function translatorsComment(values:Array<{key:String, expr:Expr, kind:String}>):String {
		final name = (key:String) -> key.substr(key.lastIndexOf(".") + 1);
		if (values.length == 1) {
			return "%1$" + values[0].kind + ": " + name(values[0].key);
		}
		return [for (index => value in values) (index + 1) + ": " + name(value.key)].join(", ");
	}

	static function readOptions(options:Null<Expr>, label:String):{context:Null<String>, comment:Null<String>} {
		var context:Null<String> = null;
		var comment:Null<String> = null;
		if (options == null) {
			return {context: context, comment: comment};
		}
		switch options.expr {
			case EConst(CIdent("null")):
			case EObjectDecl(fields):
				for (field in fields) {
					final example = field.field + ": \"" + (field.field == "comment" ? "The name of a dish" : "verb") + "\"";
					final text = switch field.expr.expr {
						case EConst(CString(value, _)) if (value.length > 0 && !hasControl(value)): value;
						case EConst(CString(value,
							_)): PluginErrors.TranslationOptionText.fail("`"
								+ label
								+ "` `"
								+ field.field
								+ "` "
								+ (value.length == 0 ? "is empty" : "has a line break or another control character"),
								example, field.expr.pos);
						case _: PluginErrors.NotStringLiteral.fail("`" + label + "` `" + field.field + "` is `"
								+ PluginError.quote(ExprTools.toString(field.expr)) + "`, not a string literal",
								example, field.expr.pos);
					};
					if (field.field == "comment" && text.indexOf("*/") >= 0) {
						PluginErrors.TranslatorCommentEndsComment.fail("`"
							+ label
							+ "` `comment` contains `*/`, which would end the PHP comment it is printed in", field.expr.pos);
					}
					switch field.field {
						case "context": context = text;
						case "comment": comment = text;
						case _: PluginErrors.UnknownOption.fail("`" + label + "` has no option `" + field.field + "`", field.field,
								PluginError.optionChoice(field.field, ["context", "comment"], label), field.expr.pos);
					}
				}
			case _:
				PluginErrors.OptionsNotObject.fail("`" + label + "` options are `" + PluginError.quote(ExprTools.toString(options))
					+ "`, not an object literal", "{context: \"verb\"}",
					options.pos);
		}
		return {context: context, comment: comment};
	}

	/** The parts of one text: literal text, and the numbers of its values, which `values` collects across the call's texts. */
	static function parse(text:Expr, values:Array<{key:String, expr:Expr, kind:String}>, label:String):Array<TextPart> {
		final source = switch text.expr {
			case EConst(CString(value, kind)): {value: value, interpolated: kind == SingleQuotes};
			case _: PluginErrors.NotStringLiteral.fail("`"
					+ label
					+ "` text is `"
					+ PluginError.quote(ExprTools.toString(text))
					+ "`, not a string literal, so translators and WordPress's extractors cannot read it",
					label == "tr" ? "tr('Open $title')" : "trn(count, '$count dish', '$count dishes')", text.pos);
		};
		final parts:Array<TextPart> = [];
		var literal = new StringBuf();
		final value = source.value;
		var index = 0;
		function flush() {
			final pending = literal.toString();
			if (pending.length > 0) {
				parts.push(Literal(pending));
			}
			literal = new StringBuf();
		}
		while (index < value.length) {
			final character = value.charAt(index);
			if (!source.interpolated || character != "$") {
				literal.add(character);
				index++;
				continue;
			}
			final next = value.charAt(index + 1);
			if (next == "$") {
				literal.add("$");
				index += 2;
				continue;
			}
			var key:Null<String> = null;
			if (next == "{") {
				final close = value.indexOf("}", index + 2);
				final inner = close < 0 ? "" : value.substring(index + 2, close);
				if (close < 0 || !FIELD_CHAIN.match(inner)) {
					final written = close < 0 ? value.substr(index) : "${" + inner + "}";
					PluginErrors.TranslationComputedValue.fail("`" + label + "` text holds `" + PluginError.quote(written)
						+ "`, which is not a name or a field read",
						PluginError.quote(close < 0 ? value.substr(index + 2) : inner), text.pos);
				}
				key = inner;
				index = close + 1;
			} else if (~/^[A-Za-z_]/.match(next)) {
				var end = index + 1;
				while (end < value.length && ~/^[A-Za-z0-9_]/.match(value.charAt(end))) {
					end++;
				}
				key = value.substring(index + 1, end);
				index = end;
			} else {
				literal.add("$");
				index++;
				continue;
			}
			flush();
			parts.push(Value(valueNumber(key, values, text.pos, label)));
		}
		flush();
		var hasText = false;
		for (part in parts) {
			switch part {
				case Literal(segment):
					if (hasControl(segment)) {
						final control = firstControl(segment);
						PluginErrors.TranslationControlCharacter.fail("`" + label + "` text contains the control character `" + control + "`", control,
							text.pos);
					}
					if (CONVERSION.match(segment)) {
						PluginErrors.HandWrittenConversion.fail("`" + label + "` text contains the `printf` conversion `" + CONVERSION.matched(0) + "`",
							CONVERSION.matched(0), text.pos);
					}
					if (StringTools.trim(segment).length > 0) {
						hasText = true;
					}
				case Value(_):
			}
		}
		if (!hasText) {
			PluginErrors.TranslationWithoutWords.fail("`" + label + "` text `" + PluginError.quote(source.value)
				+ "` holds only values and no words to translate", label, text.pos);
		}
		return parts;
	}

	static function valueNumber(key:String, values:Array<{key:String, expr:Expr, kind:String}>, position:Position, label:String):Int {
		for (index => value in values) {
			if (value.key == key) {
				return index + 1;
			}
		}
		final expr = Context.parseInlineString(key, position);
		final type = Context.typeof(expr);
		// First, so that a `Null<ValidatedUrl>` gets this fix and not a default of the wrong type.
		final markup = markupKind(type);
		if (markup != null) {
			final example = markup.url ? "<a href={" + key + "}>{" + label + "(\"...\")}</a>" : "{" + label + "(\"...\")} {" + key + "}";
			PluginErrors.TranslatedMarkupValue.fail("`" + label + "` value `$" + key + "` is a `" + markup.name + "`, "
				+ (markup.url ? "a URL for a link" : "which is HTML") + ", and a translated text is plain text",
				"{" + key + "}", example, position);
		}
		if (isNullable(type)) {
			final local = key.substr(key.lastIndexOf(".") + 1);
			PluginErrors.NullableTranslationValue.fail("`" + label + "` value `$" + key + "` has type `" + wordpresshx._internal.PluginError.typeText(type)
				+ "`, so it may be null",
				"final " + local + " = " + key + " ?? " + (isExactly(type, "Int") ? "0" : "\"\"") + ";", position);
		}
		final kind = if (isExactly(type, "String")) {
			"s";
		} else if (isExactly(type, "Int")) {
			"d";
		} else if (isExactly(type, "Float")) {
			PluginErrors.FloatTranslationValue.fail("`" + label + "` value `$" + key + "` is a `Float`, whose digits translators cannot see", key, position);
		} else {
			PluginErrors.TranslationValueType.fail("`" + label + "` value `$" + key + "` has type `" + wordpresshx._internal.PluginError.typeText(type)
				+ "`, not `String` or `Int`", key,
				position);
		};
		values.push({key: key, expr: expr, kind: kind});
		return values.length;
	}

	/**
		The HTML and the URL that server HXX prints as they are or in a link,
		such as a theme template's `content`, `pagination` or `link`: the
		name of the type, and whether it is the URL; null for any other type.
		A translated text is plain text, which server HXX escapes, so such a
		value goes next to the text in the markup, not inside it.
	**/
	static function markupKind(type:Type):Null<{name:String, url:Bool}> {
		return switch Context.follow(type) {
			case TAbstract(reference, _):
				final path = reference.get().pack.concat([reference.get().name]).join(".");
				if (path == "wordpress.hx.output.ValidatedUrl") {
					{name: reference.get().name, url: true};
				} else if (MARKUP_TYPES.indexOf(path) >= 0) {
					{name: reference.get().name, url: false};
				} else {
					null;
				}
			case _: null;
		};
	}

	/** The gettext message of one text: `%` doubled when the text goes through `sprintf`, and each value as its numbered placeholder. */
	static function message(parts:Array<TextPart>, values:Array<{key:String, expr:Expr, kind:String}>, formatted:Bool):String {
		final result = new StringBuf();
		for (part in parts) {
			switch part {
				case Literal(segment):
					result.add(formatted ? StringTools.replace(segment, "%", "%%") : segment);
				case Value(number):
					result.add("%" + number + "$" + values[number - 1].kind);
			}
		}
		return result.toString();
	}

	/**
		Whether the call is in a static or instance field's initializer
		(including a function written there) or in `__init__`, which Haxe runs
		when the class loads, rather than in a method.
	**/
	static function inInitializer():Bool {
		final name = Context.getLocalMethod();
		if (name == "__init__") {
			return true;
		}
		final local = Context.getLocalClass();
		if (name == null || local == null) {
			return name == null;
		}
		final owner = local.get();
		for (field in owner.statics.get().concat(owner.fields.get())) {
			if (field.name == name) {
				return switch field.kind {
					case FVar(_, _): true;
					case FMethod(_): false;
				};
			}
		}
		return false;
	}

	/**
		Where a call that `inInitializer` found runs, for a report: `__init__`
		of its class, or the initializer of the field.
	**/
	static function initializerName():String {
		final name = Context.getLocalMethod();
		final local = Context.getLocalClass();
		final owner = local == null ? "its class" : "`" + local.get().name + "`";
		return name == "__init__" ? "`__init__` of " + owner : name == null ? "a field initializer of " + owner : "the initializer of "
			+ (local == null ? "`" + name + "`" : "`" + local.get().name + "." + name + "`");
	}

	/** The first control character of `value`, written as an escape such as `\n`. */
	static function firstControl(value:String):String {
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code == 0x7f) {
				return switch code {
					case 0x0a: "\\n";
					case 0x0d: "\\r";
					case 0x09: "\\t";
					case _: "\\u" + StringTools.hex(code, 4);
				};
			}
		}
		return "";
	}

	static function hasControl(value:String):Bool {
		for (index in 0...value.length) {
			final code = value.charCodeAt(index);
			if (code < 0x20 || code == 0x7f) {
				return true;
			}
		}
		return false;
	}

	/**
		Whether the type is `Null<T>`, through typedefs. `Context.follow`
		removes `Null`, so `isExactly` alone would accept it.
	**/
	static function isNullable(type:Type):Bool {
		return switch type {
			case TAbstract(reference, [_]) if (reference.get().pack.length == 0 && reference.get().name == "Null"): true;
			case TType(reference, parameters): isNullable(haxe.macro.TypeTools.applyTypeParameters(reference.get()
					.type, reference.get().params, parameters));
			case TLazy(resolve): isNullable(resolve());
			case TMono(reference): reference.get() != null && isNullable(reference.get());
			case _: false;
		};
	}

	/** Whether the type is exactly the core type `name` after typedefs; check `isNullable` first, because following removes `Null`. */
	static function isExactly(type:Type, name:String):Bool {
		return switch Context.follow(type) {
			case TInst(reference, []): reference.get().pack.length == 0 && reference.get().name == name;
			case TAbstract(reference, []): reference.get().pack.length == 0 && reference.get().name == name;
			case _: false;
		};
	}
	#end
}

#if macro
/** One part of a translatable text. */
private enum TextPart {
	Literal(text:String);
	Value(number:Int);
}
#end
