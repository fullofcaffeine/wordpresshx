package wordpress.hx.hxx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxChildren;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxName;
import wordpress.hx.hxx._internal.HxxSyntax.HxxSyntaxNode;
import wordpress.hx.output._internal.OutputBrand;

/** The controls that a part of a form has: `always` on every branch, `maybe` on at least one. **/
private typedef FormControls = {
	final always:Map<String, Bool>;
	final maybe:Map<String, Bool>;
}

/**
	The compile-time check of a `<form action={...}>` whose action is a
	`FormAction<T>`: the browser sends exactly the fields of `T`, each once,
	from a control that can send a value of the field's type.

	- a `String` field takes an `<input>` whose `type` sends text;
	- an `Int` field takes a `hidden` input, or a `number` input with
	  `required`, because an empty one sends no number;
	- a field whose type is an abstract over `Int`, such as the ID of a post,
	  takes the same inputs;
	- a `Bool` field takes a checkbox with `value="1"`, which sends nothing
	  when it is not ticked.

	The check reads the markup between the form's own tags. Markup that a
	function returns into the form is not read, so a control there does not
	count, and its field is reported as missing.
**/
class TypedForm {
	/** The input types that send the text the user sees or the markup sets. **/
	static final TEXT_TYPES = [
		"text",
		"hidden",
		"search",
		"email",
		"url",
		"tel",
		"password",
		"number",
		"color",
		"date",
		"datetime-local",
		"month",
		"time",
		"week"
	];

	final formName:String;
	final names:Array<String> = [];
	final types:Map<String, String> = [];

	/** The fields whose type is an abstract over `Int`, which stands for a record's ID. **/
	final ids:Map<String, Bool> = [];

	function new(form:Type, position:Position) {
		formName = OutputBrand.describe(form);
		final fields = switch Context.follow(form) {
			// A type parameter is a class without fields here, which would leave nothing to check.
			case TInst(_.get() => {kind: KTypeParameter(_)}, _):
				fail('WPXHXX2061 a typed form needs the form class itself, found the type parameter $formName; write the class in the FormAction type',
					position);
			case TInst(reference, _): reference.get().fields.get().copy();
			case _: fail('WPXHXX2061 a typed form needs a form class, found $formName', position);
		};
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		for (field in fields) {
			names.push(field.name);
			final type = OutputBrand.identity(field.type);
			if (type != "Int" && OutputBrand.identity(Context.followWithAbstracts(field.type)) == "Int") {
				ids.set(field.name, true);
				types.set(field.name, "a record's ID");
			} else {
				types.set(field.name, type);
			}
		}
	}

	/** Whether a control for the field sends a whole number. **/
	function sendsNumber(field:String):Bool {
		return types.get(field) == "Int" || ids.exists(field);
	}

	/** Checks the form `node`, whose action takes the form class `form`; throws a positioned `Error` at the first problem. **/
	public static function check(node:HxxSyntaxNode, form:Type):Void {
		final typed = new TypedForm(form, node.name.pos);
		for (attribute in node.attributes) {
			switch attribute {
				case Regular(name, _) | Empty(name) if (name.value == "method"):
					fail("WPXHXX2060 a form with a typed action always uses method=\"post\", which server HXX writes; remove method", name.pos);
				case _:
			}
		}
		final found = typed.scan(node.children, false);
		for (name in typed.names) {
			if (!found.always.exists(name)) {
				final often = found.maybe.exists(name) ? "only on some branches of an <if>" : "nowhere between its tags";
				fail('WPXHXX2064 the form sends ${typed.formName}, but has a control for its field $name $often; add ${typed.example(name)}', node.name.pos);
			}
		}
	}

	function scan(children:Null<HxxSyntaxChildren>, repeated:Bool):FormControls {
		final found:FormControls = {always: [], maybe: []};
		if (children == null) {
			return found;
		}
		for (child in children.items) {
			switch child.kind {
				case Node(node):
					add(found, element(node, repeated), node.name.pos);
				case If(_, consequent, alternative):
					final left = scan(consequent, repeated);
					final right = scan(alternative, repeated);
					add(found, {
						always: [for (name in left.always.keys()) if (right.always.exists(name)) name => true],
						maybe: [
							for (name in [for (name in left.maybe.keys()) name].concat([for (name in right.maybe.keys()) name]))
								name => true
						]
					}, child.pos);
				case For(_, body):
					scan(body, true);
				case Text(_) | Expression(_) | Switch(_, _) | Let(_, _) | ChildSpread(_):
			}
		}
		return found;
	}

	function add(found:FormControls, more:FormControls, position:Position):Void {
		for (name in more.maybe.keys()) {
			if (found.maybe.exists(name)) {
				twice(name, position);
			}
			found.maybe.set(name, true);
		}
		for (name in more.always.keys()) {
			found.always.set(name, true);
		}
	}

	function element(node:HxxSyntaxNode, repeated:Bool):FormControls {
		final tag = node.name.value;
		var named:Null<{name:HxxSyntaxName, value:Expr}> = null;
		var type:Null<{literal:Null<String>, pos:Position}> = null;
		var value:Null<Expr> = null;
		var required = false;
		for (attribute in node.attributes) {
			switch attribute {
				case Regular(name, written):
					switch name.value {
						case "formaction":
							fail("WPXHXX2060 formaction would send the form and its nonce to another URL; use a second form", name.pos);
						case "name":
							named = {name: name, value: written};
						case "type":
							type = {literal: literal(written), pos: written.pos};
						case "value":
							value = written;
						case "required":
							required = !isFalse(written);
						case "disabled" if (!isFalse(written)):
							disabled(node, name);
						case _:
					}
				case Empty(name):
					switch name.value {
						case "required":
							required = true;
						case "disabled":
							disabled(node, name);
						case _:
					}
				case Spread(_):
			}
		}
		if (named == null) {
			return scan(node.children, repeated);
		}
		final field = literal(named.value);
		if (field == null) {
			fail('WPXHXX2061 the name of a control in a form that sends $formName is a quoted field name, such as name="${names[0]}"', named.value.pos);
		}
		if (!types.exists(field)) {
			fail('WPXHXX2061 $formName has no field $field; its fields are ${names.join(", ")}', named.value.pos);
		}
		if (repeated) {
			twice(field, named.value.pos);
		}
		final written = type == null ? "text" : type.literal;
		final fits = tag == "input" && written != null && if (sendsNumber(field)) {
			written == "hidden"
			|| (written == "number" && required);
		} else if (types.get(field) == "Bool") {
			written == "checkbox"
			&& value != null
			&& literal(value) == "1";
		} else {
			TEXT_TYPES.contains(written);
		};
		if (!fits) {
			fail('WPXHXX2062 the field $field of $formName is ${types.get(field)}, which this <$tag> cannot send; write ${example(field)}', node.name.pos);
		}
		if (written == "hidden" && sendsNumber(field)) {
			hiddenInt(field, value, node);
		}
		return {always: [field => true], maybe: [field => true]};
	}

	/** Nobody can correct a hidden input, so the value of an `Int` field must be a number when it is written. **/
	function hiddenInt(field:String, value:Null<Expr>, node:HxxSyntaxNode):Void {
		final text = value == null ? null : literal(value);
		final found = if (value == null) {
			"no value";
		} else if (text != null) {
			final number = Std.parseInt(text);
			number != null
			&& Std.string(number) == text ? null : 'the text "$text"';
		} else {
			final type = Context.typeExpr(value).t;
			OutputBrand.identity(type) == "Int" ? null : OutputBrand.describe(type);
		};
		if (found != null) {
			fail('WPXHXX2062 the field $field of $formName is ${types.get(field)}, and this hidden input sends $found; give it '
				+ (ids.exists(field) ? "that ID" : "an Int")
				+ ", such as value={task.id}",
				value == null ? node.name.pos : value.pos);
		}
	}

	/**
		HTML has no form inside a form: a browser drops the inner form's tag,
		and its button sends the inner fields, also a nonce, to the outer URL.
		Markup that a function returns is not read.
	**/
	public static function refuseInnerForm(children:Null<HxxSyntaxChildren>):Void {
		if (children == null) {
			return;
		}
		for (child in children.items) {
			switch child.kind {
				case Node(node):
					if (node.name.value == "form") {
						fail("WPXHXX2060 HTML has no form inside a form; close the outer form first", node.name.pos);
					}
					refuseInnerForm(node.children);
				case If(_, consequent, alternative):
					refuseInnerForm(consequent);
					refuseInnerForm(alternative);
				case For(_, body):
					refuseInnerForm(body);
				case Text(_) | Expression(_) | Switch(_, _) | Let(_, _) | ChildSpread(_):
			}
		}
	}

	/** A control for the field `name`, to show in a fix. **/
	function example(name:String):String {
		if (ids.exists(name)) {
			return '<input type="hidden" name="$name" value={...}/> with the ID as its value';
		}
		return switch types.get(name) {
			case "Bool": '<input type="checkbox" name="$name" value="1" aria-label="..."/>';
			case "Int": '<input type="number" name="$name" required aria-label="..."/> or <input type="hidden" name="$name" value={...}/>';
			case _: '<input type="text" name="$name" aria-label="..."/>';
		};
	}

	function twice(name:String, position:Position):Void {
		fail('WPXHXX2063 the form has more than one control for the field $name of $formName, and WordPress reads only the last; keep one', position);
	}

	static function disabled(node:HxxSyntaxNode, name:HxxSyntaxName):Void {
		if (node.name.value == "input") {
			fail("WPXHXX2062 a browser does not send a disabled control; use readonly, or a hidden input", name.pos);
		}
	}

	static function literal(value:Expr):Null<String> {
		return switch value.expr {
			case EConst(CString(text, _)): text;
			case EParenthesis(inner): literal(inner);
			case _: null;
		};
	}

	static function isFalse(value:Expr):Bool {
		return switch value.expr {
			case EConst(CIdent("false")): true;
			case EParenthesis(inner): isFalse(inner);
			case _: false;
		};
	}

	static function fail<T>(message:String, position:Position):T {
		throw new Error(message, position);
	}
}
#end
