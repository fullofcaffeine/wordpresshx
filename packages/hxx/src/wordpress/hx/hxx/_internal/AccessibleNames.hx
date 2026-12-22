package wordpress.hx.hxx._internal;

#if macro
import haxe.macro.Expr;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxChildren;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxNode;

using StringTools;

/**
	Refuses markup that a screen reader cannot name, where the source alone
	shows it: an `<img>` without `alt`, and an `<input>` in a form that has no
	label.

	An input is refused only inside a `<form>` of the same markup. Outside
	one, the function's caller may put its result into a `<label>`; around a
	form it cannot. An input with an `id` is accepted, because a `<label for>`
	in any other markup may name it. A placeholder is no label: HTML says
	that it should not be used as one, and it disappears when the user types.
**/
class AccessibleNames {
	/** Requires `alt`, which may be empty: that says that the image only decorates. **/
	public static function requireAlt(image:HxxSyntaxNode):Void {
		if (!Lambda.exists(image.attributes, attribute -> attribute.match(Regular({value: "alt"}, _)))) {
			fail("WPXHXX2070 this <img> has no alt, so a screen reader cannot say what it shows; describe it, such as alt={photo.caption}, or write alt=\"\" when it only decorates",
				image.name.pos);
		}
	}

	/** Checks every input between the tags of a `<form>`; markup that a function returns is not read. **/
	public static function requireLabels(children:Null<HxxSyntaxChildren>, inLabel = false):Void {
		if (children == null) {
			return;
		}
		for (child in children.items) {
			switch child.kind {
				case Node(node):
					if (node.name.value == "input" && !inLabel && !isNamed(node)) {
						fail("WPXHXX2071 this <input> has no label that says what to enter; put it in a <label> with its text, or add aria-label",
							node.name.pos);
					}
					requireLabels(node.children, inLabel || node.name.value == "label");
				case If(_, consequent, alternative):
					requireLabels(consequent, inLabel);
					requireLabels(alternative, inLabel);
				case For(_, body):
					requireLabels(body, inLabel);
				case Text(_) | Expression(_) | Switch(_, _) | Let(_, _) | ChildSpread(_):
			}
		}
	}

	static function isNamed(input:HxxSyntaxNode):Bool {
		for (attribute in input.attributes) {
			switch attribute {
				case Regular({value: "type"}, value):
					switch text(value) {
						// Nobody sees a hidden input, and a browser names the two buttons itself.
						case "hidden" | "submit" | "reset":
							return true;
						// A type that is known only at run time may be one of those.
						case null:
							return true;
						case "button" if (hasText(input, "value")):
							return true;
						case _:
					}
				case Regular({value: "id"}, _):
					return true;
				case _:
			}
		}
		return hasText(input, "aria-label") || hasText(input, "aria-labelledby") || hasText(input, "title");
	}

	/** Whether the attribute is there and is not an empty text; a computed value may be any text. **/
	static function hasText(input:HxxSyntaxNode, name:String):Bool {
		return Lambda.exists(input.attributes, attribute -> switch attribute {
			case Regular(found, value): found.value == name && text(value)?.trim() != "";
			case _: false;
		});
	}

	/** The text of a quoted attribute value; null when Haxe computes it. **/
	static function text(value:Expr):Null<String> {
		return switch value.expr {
			case EConst(CString(literal, _)): literal;
			case EParenthesis(inner): text(inner);
			case _: null;
		};
	}

	static function fail(message:String, position:Position):Void {
		throw new Error(message, position);
	}
}
#end
