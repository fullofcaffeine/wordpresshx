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
import wordpress.hx.output._internal.UrlRule;

using StringTools;

private enum MarkupSegment {
	/** HTML known at compile time, already escaped for its position. **/
	StaticMarkup(html:String);

	/** A typed `String` expression whose value is already escaped for its position. **/
	EscapedValue(value:Expr);
}

/** The body of a `<for>` block that `loop` is typing, and the first problem lowering it found. **/
private class PendingLoopBody {
	public final children:HxxSyntaxChildren;
	public final sourceFile:String;
	public var failure:Null<ServerHxxFailure> = null;

	public function new(children:HxxSyntaxChildren, sourceFile:String) {
		this.children = children;
		this.sourceFile = sourceFile;
	}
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

	- element text: `String` through `esc_html`, `Int` as its decimal text
	  through `esc_html`, `ServerMarkup`, a block's inner content
	  (`BlockContent`), a post's content (`PostContent`) and the HTML of a
	  theme's template tag (`TemplateTagHtml`), all of which WordPress
	  rendered, as they are, also a post's content from a plugin's loader
	  (`wordpresshx.api.RenderedContent`), which the plugin's generated
	  adapter proved to be such HTML or filtered, and
	  `KsesHtml<PostContentPolicy>` through `wp_kses_post`;
	- an ordinary attribute: `String` through `esc_attr`, and `Int` as its
	  decimal text through `esc_attr`;
	- a URL attribute: `ValidatedUrl` through `esc_url`, or a literal checked
	  at compile time, but a `mailto:`, `tel:` or `sms:` URL only in `href`;
	- the `action` of a `<form>` may also be a `FormAction`: the form then
	  posts to `admin-post.php` with the action's name and nonce, which are
	  written here, and `TypedForm` checks its controls.

	Elements and attributes come from `HtmlGrammar`. Text and quoted attribute
	values written in the markup are escaped here at compile time. A value in
	`{...}` always goes through its WordPress function at run time, even when
	Haxe knows it is a constant, so it renders the same as the same value in
	a variable. Anything the table
	rejects or this slice does not lower yet is a compile error at its source
	position, so no markup is emitted for it.

	Two control blocks become Haxe expressions inside the concatenation:

	- `<if {condition}>...<else>...</if>` (and `<elseif {...}>`): a
	  conditional expression `(condition ? then : else)` whose branches are
	  lowered like any other markup; a missing else writes nothing.
	- `<for {name in list}>...</for>` over an `Array<String>` or an array of
	  records: the array comprehension `[for (name in list) body].join("")`.
	  The body's values are typed where `name` is declared, so the body is
	  lowered there, by `lowerLoopBody`, while `loop` types the
	  comprehension.

	Neither adds a way to write unescaped text: every branch and loop body
	is built from the same segments as the rest of the markup.
**/
class ServerHxxLowerer {
	static inline final FRAGMENT = "__fragment__";

	/**
		The body of each `<for>` block that `loop` is typing, by the number
		its `lowerLoopBody` call carries. `loop` removes it when typing ends.
	**/
	static final pendingLoopBodies:Map<Int, PendingLoopBody> = [];

	static var nextLoopBody = 0;

	/**
		The lowered code refers to the SDK by its package (`wordpress.hx...`)
		and to Haxe's Std as `std.Std`. A local named `wordpress` or `std` would hide it, so markup
		is rejected where one is in scope, and neither may name a loop
		variable.
	**/
	static final HIDDEN_NAMES = ["wordpress", "std"];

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
			for (name in HIDDEN_NAMES) {
				if (Context.getLocalTVars().exists(name)) {
					fail('WPXHXX2046 server HXX cannot be used where a local named $name is in scope, because it hides a name the generated code uses; rename the local',
						markup.pos);
				}
			}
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

	/**
		Lowers the body of one `<for>` block to a `String` expression. Haxe
		calls this while `loop` types the comprehension, inside its body, so
		the loop variable is in scope for the body's values.

		A problem is not reported here: Haxe would add a note about the
		comprehension's internal call to it. It is kept for `loop`, which
		throws it once typing ends, and an empty `String` stands in for the
		body until then.
	**/
	public static function lowerLoopBody(id:Int):Expr {
		final pending = pendingLoopBodies.get(id);
		if (pending == null) {
			return Context.error("internal error: server HXX has no <for> body numbered " + id, Context.currentPos());
		}
		final lowerer = new ServerHxxLowerer(pending.sourceFile);
		try {
			lowerer.children(pending.children);
		} catch (failure:ServerHxxFailure) {
			pending.failure = failure;
		} catch (failure:haxe.macro.Expr.Error) {
			pending.failure = new ServerHxxFailure(failure.message, failure.pos);
		}
		return pending.failure == null ? lowerer.concatenation(pending.children.pos) : macro @:pos(pending.children.pos) "";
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
				case If(condition, consequent, alternative):
					conditional(condition, consequent, alternative, child.pos);
				case For(head, body):
					loop(head, body, child.pos);
				case Switch(_, _) | Let(_, _):
					fail("WPXHXX2041 server HXX does not lower switch or let blocks yet; "
						+ "use <if>, compute the value in Haxe and interpolate it, or call a function that returns ServerMarkup",
						child.pos);
				case ChildSpread(value):
					fail("WPXHXX2041 server HXX does not lower child spreads yet", value.pos);
			}
		}
	}

	/**
		`<if {condition}>` with its branches: `(condition ? then : else)`.
		The condition is typed here and must be `Bool`; each branch is lowered
		by its own lowerer into one concatenation.
	**/
	function conditional(condition:Expr, consequent:HxxSyntaxChildren, alternative:Null<HxxSyntaxChildren>, position:Position):Void {
		final typed = Context.typeExpr(condition);
		if (OutputBrand.identity(typed.t) != "Bool") {
			fail('WPXHXX2043 <if> condition must be Bool, found ${OutputBrand.describe(typed.t)}', condition.pos);
		}
		final whenTrue = branch(consequent);
		final whenFalse = alternative == null ? macro @:pos(position) "" : branch(alternative);
		emit(EscapedValue(macro @:pos(position) ($e{Context.storeTypedExpr(typed)} ?$whenTrue:$whenFalse)));
	}

	function branch(source:HxxSyntaxChildren):Expr {
		final lowerer = new ServerHxxLowerer(sourceFile);
		lowerer.children(source);
		return lowerer.concatenation(source.pos);
	}

	/**
		`<for {name in list}>` with its body:
		`[for (name in list) body].join("")`. The list is typed here and must
		be an `Array<String>`, an `Array<Int>`, or an array of records
		(anonymous structures or `@:structInit` class instances). Which records it can hold is
		reflaxe.php's rule, checked where it lowers the loop. The comprehension
		is typed here too; its body is a call to `lowerLoopBody`, which lowers
		the stored body where `name` is declared.
	**/
	function loop(head:Expr, body:HxxSyntaxChildren, position:Position):Void {
		final iteration = switch unparenthesized(head).expr {
			case EBinop(OpIn, {expr: EConst(CIdent(name)), pos: namePosition}, list): {name: name, namePosition: namePosition, list: list};
			default:
				fail("WPXHXX2044 <for> needs {name in list}, for example <for {item in items}>", head.pos);
				null;
		}
		if (HIDDEN_NAMES.contains(iteration.name)) {
			fail('WPXHXX2046 a <for> variable cannot be named ${iteration.name}, because it hides a name the generated code uses; rename it',
				iteration.namePosition);
		}
		final typed = Context.typeExpr(iteration.list);
		final parameters = OutputBrand.parameters(typed.t);
		if (OutputBrand.identity(typed.t) != "Array"
			|| parameters.length != 1
			|| (!["String", "Int"].contains(OutputBrand.identity(parameters[0])) && !isRecordItem(parameters[0]))) {
			fail('WPXHXX2045 server HXX <for> iterates an Array<String>, an Array<Int> or an Array of records, found ${OutputBrand.describe(typed.t)}',
				iteration.list.pos);
		}
		final id = nextLoopBody++;
		final bodyCall = macro @:pos(body.pos) @:privateAccess wordpress.hx.hxx.ServerHxx.lowerLoopBody($v{id});
		final variable:Expr = {expr: EConst(CIdent(iteration.name)), pos: iteration.namePosition};
		final list = Context.storeTypedExpr(typed);
		final comprehension:Expr = {
			expr: EArrayDecl([
				{expr: EFor({expr: EBinop(OpIn, variable, list), pos: head.pos}, bodyCall), pos: position}
			]),
			pos: position
		};
		final pending = new PendingLoopBody(body, sourceFile);
		pendingLoopBodies.set(id, pending);
		final joined = try {
			Context.typeExpr(macro @:pos(position) $comprehension.join(""));
		} catch (failure:haxe.macro.Expr.Error) {
			pendingLoopBodies.remove(id);
			throw failure;
		}
		pendingLoopBodies.remove(id);
		final failure = pending.failure;
		if (failure != null) {
			throw failure;
		}
		emit(EscapedValue(Context.storeTypedExpr(joined)));
	}

	/** An anonymous structure or an instance of a `@:structInit` class: an item reflaxe.php may read as a record. **/
	static function isRecordItem(type:Type):Bool {
		return switch Context.follow(type) {
			case TAnonymous(_): true;
			case TInst(reference, _): reference.get().meta.has(":structInit");
			default: false;
		}
	}

	function childExpression(value:Expr):Void {
		final typed = Context.typeExpr(value);
		switch OutputBrand.identity(typed.t) {
			case "String":
				emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.text($e{Context.storeTypedExpr(typed)})));
			case "Int":
				// std.Std.string writes the decimal text of an Int; esc_html then
				// escapes it like any other text. The full path keeps a project
				// class named Std from taking over.
				emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.text(std.Std.string($e{Context.storeTypedExpr(typed)}))));
			case "wordpress.hx.hxx.ServerMarkup" | "wordpress.hx.hxx.BlockContent" | "wordpress.hx.hxx.PostContent" | "wordpress.hx.hxx.TemplateTagHtml" |
				"wordpresshx.api.RenderedContent":
				// A RenderedContent reaches markup only through the adapter of the plugin's loader (PluginLoaderAdapter.renderedMethod).
				emit(EscapedValue(OutputBrand.asString(typed, value.pos)));
			case "wordpress.hx.output.KsesHtml":
				requirePostContentPolicy(typed.t, value.pos);
				emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.postContent($e{OutputBrand.child(typed, typed.t, value.pos)})));
			default:
				fail('WPXHXX2040 element text accepts String, Int, ServerMarkup, BlockContent, PostContent, TemplateTagHtml, RenderedContent, or KsesHtml<PostContentPolicy>, found ${OutputBrand.describe(typed.t)}',
					value.pos);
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
				if (name == "form") {
					TypedForm.refuseInnerForm(source.children);
				}
				emit(StaticMarkup("<" + name));
				final action = attributes(name, source.attributes);
				emit(StaticMarkup(">"));
				if (action != null) {
					TypedForm.check(source, OutputBrand.parameters(action.t)[0]);
					actionFields(action);
				}
				if (name == "form") {
					AccessibleNames.requireLabels(source.children);
				}
				children(source.children);
				emit(StaticMarkup("</" + name + ">"));
			case VoidElement:
				if (hasContent(source.children)) {
					fail('WPXHXX2002 <$name> is a void element and cannot have children', source.name.pos);
				}
				if (name == "img") {
					AccessibleNames.requireAlt(source);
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

	/** Writes the attributes of `element`; returns the typed `FormAction` of a `<form>` that has one, else null. **/
	function attributes(element:String, source:Array<HxxSyntaxAttribute>):Null<TypedExpr> {
		final seen = new Map<String, Bool>();
		var action:Null<TypedExpr> = null;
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
							action = urlAttribute(element, name, value) ?? action;
						case BooleanValue:
							booleanAttribute(element, name, value);
					}
			}
		}
		return action;
	}

	/** The hidden fields of a typed form: the action's name, which picks the plugin's handler, and the nonce that the handler checks. **/
	function actionFields(action:TypedExpr):Void {
		final position = action.pos;
		emit(StaticMarkup('<input type="hidden" name="action" value="'));
		emit(EscapedValue(macro @:pos(position) wordpress.hx.hxx._internal.ServerSinks.attribute($e{OutputBrand.asString(action, position)})));
		emit(StaticMarkup('"><input type="hidden" name="_wpnonce" value="'));
		emit(EscapedValue(macro @:pos(position) wordpress.hx.hxx._internal.ServerSinks.attribute(wordpress.hx.hxx._internal.ServerSinks.nonce($e{
			OutputBrand.asString(action, position)
		}))));
		emit(StaticMarkup('">'));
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
		final typed = Context.typeExpr(unparenthesized(value));
		final text = switch OutputBrand.identity(typed.t) {
			case "String":
				Context.storeTypedExpr(typed);
			case "Int":
				// As for Int text (childExpression).
				macro @:pos(value.pos) std.Std.string($e{Context.storeTypedExpr(typed)});
			case _:
				fail('WPXHXX2030 attribute ${name.value} accepts String or Int, found ${OutputBrand.describe(typed.t)}', value.pos);
				value;
		};
		emit(StaticMarkup(' ${name.value}="'));
		emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.attribute($text)));
		emit(StaticMarkup('"'));
	}

	/**
		Writes a URL attribute; returns the value when it is the `FormAction`
		of a `<form>`, else null. Only `href` takes a `mailto:`, `tel:` or
		`sms:` URL. A browser loads `src` and sends a form to `action` and
		`formaction`, so there the PHP writes `""` for such a URL, and one
		that is known here is an error.
	**/
	function urlAttribute(element:String, name:HxxSyntaxName, value:Expr):Null<TypedExpr> {
		final literal = literalString(name, value);
		if (literal != null) {
			final rejection = Url.literalRejection(literal);
			if (rejection != null) {
				fail('WPXHXX2021 URL literal "${Url.printable(literal)}" for ${name.value} on <$element> $rejection', value.pos);
			}
			rejectContact(element, name, literal, value.pos);
			// A space as `esc_url` writes it.
			emit(StaticMarkup(' ${name.value}="${escapeAttribute(literal.replace(" ", "%20"))}"'));
			return null;
		}
		final typed = Context.typeExpr(value);
		if (element == "form" && OutputBrand.identity(typed.t) == "wordpress.hx.hxx.FormAction") {
			emit(StaticMarkup(' method="post" action="'));
			final target = Context.typeExpr(macro @:pos(value.pos) wordpress.hx.output._internal.CheckedUrl.of(wordpress.hx.hxx._internal.ServerSinks.adminUrl("admin-post.php")));
			emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.url($e{withoutContact(target, value.pos)})));
			emit(StaticMarkup('"'));
			return typed;
		}
		if (OutputBrand.identity(typed.t) != "wordpress.hx.output.ValidatedUrl") {
			fail('WPXHXX2020 ${name.value} on <$element> is a URL position and accepts ValidatedUrl, found ${OutputBrand.describe(typed.t)}; '
				+ "use Url.literal for a fixed URL",
				value.pos);
		}
		final fixed = fixedString(typed);
		final url = if (fixed != null) {
			rejectContact(element, name, fixed, value.pos);
			OutputBrand.child(typed, typed.t, value.pos);
		} else if (name.value == "href") {
			OutputBrand.child(typed, typed.t, value.pos);
		} else {
			withoutContact(typed, value.pos);
		}
		emit(StaticMarkup(' ${name.value}="'));
		emit(EscapedValue(macro @:pos(value.pos) wordpress.hx.hxx._internal.ServerSinks.url($url)));
		emit(StaticMarkup('"'));
		return null;
	}

	/** A `ValidatedUrl` known only at run time, or `""` when it is a `mailto:`, `tel:` or `sms:` URL. **/
	static function withoutContact(url:TypedExpr, position:Position):Expr {
		final text = OutputBrand.asString(url, position);
		final web = macro @:pos(position) wordpress.hx.output._internal.UrlCheck.replace($v{UrlRule.CONTACT_PATTERN}, "", $text);
		return OutputBrand.relabel(Context.typeExpr(web), url.t, position);
	}

	static function rejectContact(element:String, name:HxxSyntaxName, url:String, position:Position):Void {
		if (name.value != "href" && Url.isContact(url)) {
			fail('WPXHXX2024 URL literal "${Url.printable(url)}" opens a mail, phone or message program, so ${name.value} on <$element> cannot use it; '
				+ "only the href of an <a> can",
				position);
		}
	}

	/** The text of a `Url.literal` that stands in the attribute itself, or null for a value known only at run time. **/
	static function fixedString(typed:TypedExpr):Null<String> {
		return switch typed.expr {
			case TParenthesis(inner) | TMeta(_, inner): fixedString(inner);
			case TConst(TString(text)): text;
			default: null;
		}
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
