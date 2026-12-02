package wordpress.hx.hxx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import wordpress.hx.hxx._internal.HtmlGrammar.HtmlAttributeKind;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxAttribute;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxChildren;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxName;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxNode;
import wordpress.hx.output.Url;
import wordpress.hx.output._internal.OutputBrand;

using StringTools;

private enum MarkupSegment {
	/** HTML known at compile time, already escaped for its position. **/
	StaticMarkup(html:String);

	/** A typed `String` expression whose value is already escaped for its position. **/
	EscapedValue(value:Expr);
}

private class ServerHxxFailure extends haxe.Exception {
	public final position:Position;

	public function new(message:String, position:Position) {
		super(message);
		this.position = position;
	}
}

/**
	Lowers one inline markup expression to `ServerMarkup`.

	The result is a single string concatenation: static HTML, with one
	WordPress escaping call for each interpolated value, chosen by the value's
	position (ADR-012):

	- element text: `String` through `esc_html`, `ServerMarkup` as is, and
	  `KsesHtml<PostContentPolicy>` through `wp_kses_post`;
	- an ordinary attribute: `String` through `esc_attr`;
	- a URL attribute: `ValidatedUrl` through `esc_url`, or a literal checked
	  at compile time.

	Elements and attributes come from `HtmlGrammar`. Text and quoted attribute
	values written in the markup are escaped here at compile time. A value in
	`{...}` always goes through its WordPress function at run time, even when
	Haxe knows it is a constant, so it renders the same as the same value in
	a variable. Anything the table
	rejects or this slice does not lower yet is a compile error at its source
	position, so no markup is emitted for it.
**/
class ServerHxxLowerer {
	static inline final FRAGMENT = "__fragment__";

	final segments:Array<MarkupSegment> = [];

	/** The file that contains the markup expression. **/
	final sourceFile:String;

	function new(sourceFile:String) {
		this.sourceFile = sourceFile;
	}

	public static function lower(markup:Expr):Expr {
		final markupType = Context.getType("wordpress.hx.hxx.ServerMarkup");
		final lowerer = new ServerHxxLowerer(Context.getPosInfos(markup.pos).file);
		try {
			lowerer.children(HxxParserAdapter.parseSyntax(markup));
		} catch (failure:ServerHxxFailure) {
			// Only the first problem in one markup expression is reported.
			return OutputBrand.reject(failure.message, failure.position, markupType);
		} catch (failure:haxe.macro.Expr.Error) {
			// A type error in an interpolated expression, or a problem an
			// inner macro such as Url.literal reported, rethrown by typeExpr.
			return OutputBrand.reject(failure.message, failure.pos, markupType);
		}
		final typed = Context.typeExpr(lowerer.concatenation(markup.pos));
		return OutputBrand.relabel(typed, markupType, markup.pos);
	}

	static function fail(message:String, position:Position):Void {
		throw new ServerHxxFailure(message, position);
	}

	function children(source:Null<HxxSyntaxChildren>):Void {
		if (source == null) {
			return;
		}
		for (child in source.items) {
			// tink_hxx's `{import "file"}` splices markup read from another file,
			// from any path. Server HXX admits only markup written in place.
			if (Context.getPosInfos(child.pos).file != sourceFile) {
				fail("WPXHXX2042 server HXX does not admit imported markup; call a function that returns ServerMarkup instead", source.pos);
			}
			switch child.kind {
				case Text(value):
					final text = collapseWhitespace(value.value);
					if (text.length > 0) {
						emit(StaticMarkup(escapeText(text)));
					}
				case Expression(value):
					childExpression(value);
				case Node(node):
					this.node(node);
				case If(_, _, _) | For(_, _) | Switch(_, _) | Let(_, _):
					fail("WPXHXX2041 server HXX does not lower if, for, switch, or let blocks yet; "
						+ "compute the value in Haxe and interpolate it, or call a function that returns ServerMarkup",
						child.pos);
				case ChildSpread(value):
					fail("WPXHXX2041 server HXX does not lower child spreads yet", value.pos);
			}
		}
	}

	function childExpression(value:Expr):Void {
		final typed = Context.typeExpr(value);
		switch OutputBrand.identity(typed.t) {
			case "String":
				emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.text($e{Context.storeTypedExpr(typed)})));
			case "wordpress.hx.hxx.ServerMarkup":
				emit(EscapedValue(OutputBrand.asString(typed, value.pos)));
			case "wordpress.hx.output.KsesHtml":
				requirePostContentPolicy(typed.t, value.pos);
				emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.postContent($e{Context.storeTypedExpr(typed)})));
			default:
				fail('WPXHXX2040 element text accepts String, ServerMarkup, or KsesHtml<PostContentPolicy>, found ${OutputBrand.describe(typed.t)}', value.pos);
		}
	}

	function node(source:HxxSyntaxNode):Void {
		final name = source.name.value;
		if (name == FRAGMENT) {
			if (source.attributes.length > 0) {
				fail("WPXHXX2013 fragments cannot have attributes", source.name.pos);
			}
			children(source.children);
			return;
		}
		if (name.length > 0 && name.charAt(0) != name.charAt(0).toLowerCase()) {
			fail('WPXHXX2003 server HXX does not admit components yet; interpolate a function that returns ServerMarkup instead of <$name>', source.name.pos);
		}
		switch HtmlGrammar.element(name) {
			case ContainerElement:
				emit(StaticMarkup("<" + name));
				attributes(name, source.attributes);
				emit(StaticMarkup(">"));
				children(source.children);
				emit(StaticMarkup("</" + name + ">"));
			case VoidElement:
				if (hasContent(source.children)) {
					fail('WPXHXX2002 <$name> is a void element and cannot have children', source.name.pos);
				}
				emit(StaticMarkup("<" + name));
				attributes(name, source.attributes);
				emit(StaticMarkup(">"));
			case RejectedElement(reason):
				fail('WPXHXX2001 <$name> is not admitted: $reason', source.name.pos);
			case UnknownElement:
				fail('WPXHXX2000 unknown element <$name>', source.name.pos);
		}
	}

	function attributes(element:String, source:Array<HxxSyntaxAttribute>):Void {
		final seen = new Map<String, Bool>();
		for (attribute in source) {
			switch attribute {
				case Spread(value):
					fail("WPXHXX2013 server HXX does not admit attribute spreads yet", value.pos);
				case Empty(name):
					switch kind(element, name, seen) {
						case BooleanValue:
							emit(StaticMarkup(" " + name.value));
						case TextValue | UrlValue:
							fail('WPXHXX2030 attribute ${name.value} on <$element> needs a value', name.pos);
					}
				case Regular(name, value):
					switch kind(element, name, seen) {
						case TextValue:
							textAttribute(name, value);
						case UrlValue:
							urlAttribute(element, name, value);
						case BooleanValue:
							booleanAttribute(element, name, value);
					}
			}
		}
	}

	function kind(element:String, name:HxxSyntaxName, seen:Map<String, Bool>):HtmlAttributeKind {
		final rule = HtmlGrammar.attribute(element, name.value);
		final admitted = switch rule {
			case AdmittedAttribute(kind): kind;
			case RejectedAttribute(reason):
				fail('WPXHXX2011 attribute ${name.value} on <$element> is not admitted: $reason', name.pos);
				TextValue;
			case UnknownAttribute:
				fail('WPXHXX2010 unknown attribute ${name.value} on <$element>', name.pos);
				TextValue;
		}
		if (seen.exists(name.value)) {
			fail('WPXHXX2012 duplicate attribute ${name.value} on <$element>', name.pos);
		}
		seen[name.value] = true;
		return admitted;
	}

	function textAttribute(name:HxxSyntaxName, value:Expr):Void {
		final literal = literalString(name, value);
		if (literal != null) {
			emit(StaticMarkup(' ${name.value}="${escapeAttribute(literal)}"'));
			return;
		}
		final typed = Context.typeExpr(value);
		if (OutputBrand.identity(typed.t) != "String") {
			fail('WPXHXX2030 attribute ${name.value} accepts String, found ${OutputBrand.describe(typed.t)}', value.pos);
		}
		emit(StaticMarkup(' ${name.value}="'));
		emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.attribute($e{Context.storeTypedExpr(typed)})));
		emit(StaticMarkup('"'));
	}

	function urlAttribute(element:String, name:HxxSyntaxName, value:Expr):Void {
		final literal = literalString(name, value);
		if (literal != null) {
			final rejection = Url.literalRejection(literal);
			if (rejection != null) {
				fail('WPXHXX2021 URL literal "$literal" for ${name.value} on <$element> $rejection', value.pos);
			}
			emit(StaticMarkup(' ${name.value}="${escapeAttribute(literal)}"'));
			return;
		}
		final typed = Context.typeExpr(value);
		if (OutputBrand.identity(typed.t) != "wordpress.hx.output.ValidatedUrl") {
			fail('WPXHXX2020 ${name.value} on <$element> is a URL position and accepts ValidatedUrl, found ${OutputBrand.describe(typed.t)}; '
				+ "use Url.literal for a fixed URL",
				value.pos);
		}
		emit(StaticMarkup(' ${name.value}="'));
		emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.url($e{Context.storeTypedExpr(typed)})));
		emit(StaticMarkup('"'));
	}

	function booleanAttribute(element:String, name:HxxSyntaxName, value:Expr):Void {
		switch unparenthesized(value).expr {
			case EConst(CIdent("true")):
				emit(StaticMarkup(" " + name.value));
			case EConst(CIdent("false")):
			default:
				fail('WPXHXX2031 boolean attribute ${name.value} on <$element> accepts only true or false literals in server HXX', value.pos);
		}
	}

	function requirePostContentPolicy(type:Type, position:Position):Void {
		final parameters = OutputBrand.parameters(type);
		if (parameters.length != 1 || OutputBrand.identity(parameters[0]) != "wordpress.hx.output.PostContentPolicy") {
			fail('WPXHXX2050 server HXX writes only KsesHtml<PostContentPolicy>, found ${OutputBrand.describe(type)}', position);
		}
	}

	function emit(segment:MarkupSegment):Void {
		switch [segment, segments.length > 0 ? segments[segments.length - 1] : null] {
			case [StaticMarkup(next), StaticMarkup(previous)]:
				segments[segments.length - 1] = StaticMarkup(previous + next);
			default:
				segments.push(segment);
		}
	}

	function concatenation(position:Position):Expr {
		var result:Null<Expr> = null;
		for (segment in segments) {
			final part = switch segment {
				case StaticMarkup(html): macro @:pos(position) $v{html};
				case EscapedValue(value): value;
			}
			result = result == null ? part : macro @:pos(position) $result + $part;
		}
		return result == null ? macro @:pos(position) "" : result;
	}

	/**
		The text of a quoted attribute value, or null for a `{...}` value.

		HXX does not interpolate `$name` in a quoted attribute value, so
		`href='/todos/$id'` would be written with a literal `$id`. That is
		rejected, and the author writes `{...}` instead.
	**/
	static function literalString(name:HxxSyntaxName, value:Expr):Null<String> {
		return switch value.expr {
			case EConst(CString(text, _)):
				if (text.indexOf("$") >= 0) {
					fail('WPXHXX2023 attribute ${name.value} has a quoted value with $$, which HXX does not interpolate; write the value in {...}', value.pos);
				}
				text;
			default: null;
		}
	}

	/** The expression inside the parentheses tink_hxx puts around an attribute's `{...}` value. **/
	static function unparenthesized(value:Expr):Expr {
		return switch value.expr {
			case EParenthesis(inner): unparenthesized(inner);
			default: value;
		}
	}

	static function hasContent(source:Null<HxxSyntaxChildren>):Bool {
		if (source == null) {
			return false;
		}
		for (child in source.items) {
			switch child.kind {
				case Text(value) if (collapseWhitespace(value.value).length == 0):
				default:
					return true;
			}
		}
		return false;
	}

	/**
		JSX whitespace rule, so indentation in source does not reach the HTML:
		text on one line is kept as written; text that spans lines loses the
		whitespace around each line break, blank lines are dropped, and the
		remaining lines are joined with one space.
	**/
	static function collapseWhitespace(text:String):String {
		if (text.indexOf("\n") < 0 && text.indexOf("\r") < 0) {
			return text;
		}
		final lines = ~/\r\n|\n|\r/g.split(text);
		final kept:Array<String> = [];
		for (index in 0...lines.length) {
			var line = lines[index];
			if (index > 0) {
				line = line.ltrim();
			}
			if (index < lines.length - 1) {
				line = line.rtrim();
			}
			if (line.length > 0) {
				kept.push(line);
			}
		}
		return kept.join(" ");
	}

	/** Element text: `&`, `<`, and `>` become character references. **/
	static function escapeText(text:String):String {
		return text.htmlEscape(false);
	}

	/** A double-quoted attribute value: `&`, `<`, `>`, `"`, and `'` become character references. **/
	static function escapeAttribute(text:String):String {
		return text.htmlEscape(true);
	}
}
#end
