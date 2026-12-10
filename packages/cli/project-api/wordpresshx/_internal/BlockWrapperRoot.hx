package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpress.hx.hxx._internal.HxxParserAdapter;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxChild;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxChildren;

/**
	The WordPress block rule for a dynamic block's render function: each
	`return` gives one element at the top of its markup, or
	`Markup.empty()` to render nothing (an empty fragment, `<></>`, is
	the same nothing).

	The generated render adapter merges core's block wrapper attributes
	(`get_block_wrapper_attributes()`: the generated `wp-block-*` class, the
	additional CSS class, and the classes and styles of block supports) into
	the root element of what the render function returns, as a render.php
	does with its own wrapper element. So the root must be the element that
	WordPress treats as the block: text, several elements, `<if>` or
	`<for>` at the top, a non-empty fragment, or the result of another
	function there would put the attributes on something else, or nowhere.

	The rule reads the markup's syntax, so it runs where the HXX parser is on
	the class path: the compile of the markup package, which installs it on
	each planned render function (`WordPress.checkMarkupCallbacks`). The
	target-less typing compile replaces markup bodies with placeholders and
	has no HXX parser. The rule itself is about WordPress blocks and HXX
	syntax only, not about the code a backend emits.
**/
class BlockWrapperRoot {
	static inline final FRAGMENT = "__fragment__";

	/** The class whose `empty()` is the SDK's empty markup. */
	static inline final MARKUP = "wordpress.hx.hxx.Markup";

	/**
		A build macro on the class that declares the render function `method`
		of the block `block`. It changes no field; it reports the first return
		of `method` that breaks the rule, at that return.
	**/
	public static function check(method:String, block:String):Null<Array<Field>> {
		final owner = Context.getLocalClass();
		final className = owner == null ? method : owner.get().pack.concat([owner.get().name, method]).join(".");
		for (field in Context.getBuildFields()) {
			switch field.kind {
				case FFun(fn) if (field.name == method && fn.expr != null):
					final broken:Array<Expr> = [];
					returns(fn.expr, value -> if (!wrapperRoot(value)) broken.push(value));
					// Reported, not thrown: a thrown error would add a "Build failure" line at the rule's install site.
					if (broken.length > 0) {
						PluginErrors.BlockRootNotOneElement.report("`"
							+ className
							+ "` returns "
							+ returned(broken[0])
							+ " here, but the dynamic block `"
							+ block
							+ "` needs one element at the top to carry its wrapper attributes",
							broken[0].pos);
					}
				case _:
			}
		}
		return null;
	}

	/** Each returned value of a function body, outside the functions nested in it. */
	static function returns(expression:Expr, visit:Expr->Void):Void {
		switch expression.expr {
			case EReturn(value) if (value != null):
				visit(value);
			case EFunction(_, _):
			case _:
				ExprTools.iter(expression, inner -> returns(inner, visit));
		}
	}

	/** Whether a returned value is one root element, or the SDK's empty markup. */
	static function wrapperRoot(value:Expr):Bool {
		if (isEmpty(value)) {
			return true;
		}
		final markup = markupLiteral(value);
		return markup != null && oneRoot(HxxParserAdapter.parseSyntax(markup));
	}

	/** What a refused return gives, for the report: a call, `<if>` or text at the top of its markup, or how many elements or parts are there. */
	static function returned(value:Expr):String {
		final markup = markupLiteral(value);
		if (markup == null) {
			return "`" + PluginError.quote(ExprTools.toString(value)) + "`";
		}
		var items = significant(HxxParserAdapter.parseSyntax(markup));
		// A fragment at the top is not an element: what it holds is at the top.
		if (items.length == 1) {
			switch items[0].kind {
				case Node(node) if (node.name.value == FRAGMENT && node.children != null):
					items = significant(node.children);
				case _:
			}
		}
		if (items.length != 1) {
			final elements = Lambda.count(items, item -> item.kind.match(Node(_)));
			return items.length + (elements == items.length ? " elements" : " parts") + " at the top of its markup";
		}
		return switch items[0].kind {
			case If(_, _, _): "`<if>` at the top of its markup";
			case For(_, _): "`<for>` at the top of its markup";
			case Switch(_, _): "`<switch>` at the top of its markup";
			case Let(_, _): "`<let>` at the top of its markup";
			case Text(_): "text at the top of its markup";
			case Expression(_) | ChildSpread(_): "a value at the top of its markup";
			case Node(_): "markup without one element at the top";
		};
	}

	/**
		A call of `empty()` on the SDK's `wordpress.hx.hxx.Markup`, whatever
		name the code reaches it by: the class is resolved as Haxe resolves it
		at the call, so a project class named `Markup` imported after the
		SDK's is not mistaken for it.
	**/
	static function isEmpty(value:Expr):Bool {
		return switch value.expr {
			case EParenthesis(inner): isEmpty(inner);
			case ECall({expr: EField(owner, "empty")}, []): classPath(owner) == MARKUP;
			case _: false;
		};
	}

	/** The class that a type expression such as `Markup` names, or null for any other expression. */
	static function classPath(owner:Expr):Null<String> {
		final type = try Context.typeof(owner) catch (error:haxe.Exception) return null;
		return switch Context.follow(type) {
			case TAnonymous(anonymous):
				switch anonymous.get().status {
					case AClassStatics(reference): reference.get().pack.concat([reference.get().name]).join(".");
					case _: null;
				}
			case _: null;
		};
	}

	/**
		The inline markup that a return gives, or null for any other value.
		`ServerHxx.build` may already have wrapped it in a call of
		`ServerHxx.lower`, depending on the order in which Haxe runs the two
		build macros.
	**/
	static function markupLiteral(value:Expr):Null<Expr> {
		return switch value.expr {
			case EMeta({name: ":markup"}, _):
				value;
			case EParenthesis(inner) | EMeta(_, inner):
				markupLiteral(inner);
			case ECall(target, [argument]) if (ExprTools.toString(target) == "wordpress.hx.hxx.ServerHxx.lower"):
				markupLiteral(argument);
			case _:
				null;
		};
	}

	/** Exactly one element at the top, or an empty fragment. */
	static function oneRoot(children:HxxSyntaxChildren):Bool {
		final items = significant(children);
		return items.length == 1 && switch items[0].kind {
			case Node(node) if (node.name.value != FRAGMENT): true;
			case Node(node): node.children == null || significant(node.children).length == 0;
			case _: false;
		};
	}

	/**
		The children that render something. Whitespace that spans lines
		renders nothing in server HXX (it collapses as in JSX); other text
		does.
	**/
	static function significant(children:HxxSyntaxChildren):Array<HxxSyntaxChild> {
		return [for (child in children.items) if (!collapses(child)) child];
	}

	static function collapses(child:HxxSyntaxChild):Bool {
		return switch child.kind {
			case Text(text): StringTools.trim(text.value).length == 0 && (text.value.indexOf("\n") >= 0 || text.value.indexOf("\r") >= 0);
			case _:
				false;
		};
	}
}
#end
