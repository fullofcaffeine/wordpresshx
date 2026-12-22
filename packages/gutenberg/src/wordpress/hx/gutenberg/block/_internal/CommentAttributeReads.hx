package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;

using Lambda;

/**
	Compiles `comment.name`, where `comment` is a
	`CommentAttributes<Old>`, to the `CommentValues` read for the type of
	`Old`'s attribute `name`, with the attribute's default as the fallback.

	WordPress saves in the block comment only the attributes that have no
	`@:wpSource` and are not local (`@:wpRole`), so a read of another
	attribute, or of a name that `Old` does not declare, is `WPX6124`,
	reported at the read.
**/
class CommentAttributeReads {
	static final VALUES = ["wordpress", "hx", "gutenberg", "block", "_internal", "CommentValues"];

	/** Why `isEligible` cannot use an `Old` whose attributes the block comment never holds, and what to do. */
	static function leaveOut(owner:ClassType):String {
		return
			'Leave `isEligible` out: no attribute of `${owner.name}` is in the block comment, and WordPress already tries this deprecation when the stored HTML is not what the current save view writes.';
	}

	/**
		The fix for an `isEligible` that does not take `CommentAttributes<Old>`
		or return `Bool`, where `attributes` are those of `Old`, the class `owner`.
	**/
	public static function signatureFix(owner:ClassType, attributes:Array<BlockAttribute>):String {
		return
			attributes.exists(held) ? 'Declare it as `isEligible(comment:CommentAttributes<${owner.name}>):Bool`, with `CommentAttributes` from `wordpress.hx.gutenberg.block`.' : leaveOut(owner);
	}

	public static function read(comment:Expr, name:String):Expr {
		final position = Context.currentPos();
		final owner = oldClass(Context.typeof(comment), position);
		final attributes = BlockAttributeDeriver.deriveClass(owner, position);
		StaticBlockBuilder.requireExplicitDefaults(owner, attributes, "deprecated static block");
		final found = attributes.find(attribute -> attribute.name == name);
		if (found != null && held(found)) {
			return reader(comment, found, position);
		}
		final problem = if (found == null) {
			'`${owner.name}` has no attribute `${name}`.';
		} else if (found.source != null) {
			'`${name}` is read from the block\'s HTML (`@:wpSource`), so WordPress does not save it in the block comment, which `isEligible` gets.';
		} else {
			'`${name}` is a local attribute (`@:wpRole`), so WordPress does not save it in the block comment, which `isEligible` gets.';
		}
		final names = [for (attribute in attributes) if (held(attribute)) '`${attribute.name}`'];
		final fix = names.length == 0 ? leaveOut(owner) : 'Read an attribute that the block comment holds: ${names.join(", ")}.';
		return fail("WPX6124", '${problem} Fix: ${fix}', position);
	}

	/** Whether WordPress saves the attribute in the block comment (`getCommentAttributes` in `@wordpress/blocks` 15.13.0). */
	static function held(attribute:BlockAttribute):Bool {
		return attribute.source == null && attribute.role != "local";
	}

	/** The `Old` of `CommentAttributes<Old>`: a class, whose attributes the comment holds. */
	static function oldClass(type:Type, position:Position):ClassType {
		return switch Context.follow(type) {
			case TAbstract(_, [old]):
				switch Context.follow(old) {
					case TInst(_.get() => owner, []) if (!owner.kind.match(KTypeParameter(_))): owner;
					case other:
						fail("WPX6124",
							'cannot tell which attributes `CommentAttributes<${TypeTools.toString(other)}>` has. Fix: Name the attribute class of the deprecation, as in `CommentAttributes<OldNote>`.',
							position);
				}
			case other: fail("WPX6124", 'expected `CommentAttributes`, found `${TypeTools.toString(other)}`.', position);
		};
	}

	/** The read of `attribute` from `comment`, with the attribute's default where the comment has no value of its type. */
	public static function reader(comment:Expr, attribute:BlockAttribute, position:Position):Expr {
		final name = macro @:pos(position) $v{attribute.name};
		final reference = EnumAttributeValues.enumOf(attribute.fieldType);
		if (reference != null) {
			final sides = EnumAttributeValues.mapping(reference, attribute.enumNames, position);
			return call(EnumAttributeValues.isArray(attribute.fieldType) ? "choices" : "choice", [
				comment,
				name,
				sides.wires,
				sides.constructors,
				EnumAttributeValues.defaultValue(attribute, reference, position)
			], position);
		}
		final fallback = attribute.defaultValue.value;
		return switch [Context.follow(attribute.fieldType), fallback] {
			case [TInst(_, [item]), ArrayValue(items)]:
				final kind = scalar(Context.follow(item));
				call(kind + "s", [
					comment,
					name,
					{expr: EArrayDecl([for (value in items) literal(kind, value, position)]), pos: position}
				], position);
			case [type, _]:
				final kind = scalar(type);
				call(kind, [comment, name, literal(kind, fallback, position)], position);
		};
	}

	/** The `CommentValues` read for a String, Int, Float or Bool, the scalar types an attribute can have. */
	static function scalar(type:Type):String {
		return switch type {
			case TInst(_.get() => {pack: [], name: "String"}, []): "string";
			case TAbstract(_.get() => {pack: [], name: "Int"}, []): "int";
			case TAbstract(_.get() => {pack: [], name: "Float"}, []): "float";
			case _: "bool";
		};
	}

	static function call(read:String, arguments:Array<Expr>, position:Position):Expr {
		final callee = macro @:pos(position) $p{VALUES.concat([read])};
		return {expr: ECall(callee, arguments), pos: position};
	}

	/** The default `value` as a Haxe literal of the attribute's type. */
	static function literal(kind:String, value:JsonValue, position:Position):Expr {
		return switch value {
			case StringValue(text): macro @:pos(position) $v{text};
			case BoolValue(flag): macro @:pos(position) $v{flag};
			case NumberValue(source):
				// The sign stays in the literal: `-2147483648` is an Int, and `-(2147483648)` a Float.
				{expr: EConst(kind == "float" ? CFloat(source) : CInt(source)), pos: position};
			case _: fail("WPX6124", "an attribute default must be a string, number or Bool.", position);
		};
	}
}
#end
