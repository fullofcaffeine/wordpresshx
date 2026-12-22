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

	static function reader(comment:Expr, attribute:BlockAttribute, position:Position):Expr {
		final name = macro @:pos(position) $v{attribute.name};
		final fallback = attribute.defaultValue.value;
		return switch Context.follow(attribute.fieldType) {
			case TInst(_.get() => {pack: [], name: "Array"}, [item]):
				final items = switch fallback {
					case ArrayValue(values): values;
					case _: [];
				};
				switch Context.follow(item) {
					case TEnum(_, _):
						// Unreachable while an array of enum values cannot have a default (WPX6019, WPX6105), which requireExplicitDefaults checks first.
						fail("WPX6124", 'cannot read `${attribute.name}`, an array of enum values, from the block comment.', position);
					case other:
						final kind = scalar(other);
						call(kind + "s", [
							comment,
							name,
							array([for (value in items) literal(kind, value, position)], position)
						], position);
				}
			case TEnum(reference, _):
				call("choice", [
					comment,
					name,
					wires(attribute, position),
					constructors(reference.get(), attribute, position),
					constructor(reference.get(), attribute, fallback, position)
				], position);
			case other:
				final kind = scalar(other);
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

	static function array(values:Array<Expr>, position:Position):Expr {
		return {expr: EArrayDecl(values), pos: position};
	}

	/** The `@:wpValue` strings of the enum, in the order of `constructors`. */
	static function wires(attribute:BlockAttribute, position:Position):Expr {
		return array([for (value in attribute.enumValues) macro @:pos(position) $v{value}], position);
	}

	static function constructors(owner:EnumType, attribute:BlockAttribute, position:Position):Expr {
		final names = [
			for (wire in attribute.enumValues)
				for (constructorName => value in attribute.enumNames)
					if (value == wire)
						constructorName
		];
		return array([for (constructorName in names) enumValue(owner, constructorName, position)], position);
	}

	/** The enum constructor whose `@:wpValue` string is the default `value`. */
	static function constructor(owner:EnumType, attribute:BlockAttribute, value:JsonValue, position:Position):Expr {
		switch value {
			case StringValue(wire):
				for (constructorName => candidate in attribute.enumNames) {
					if (candidate == wire) {
						return enumValue(owner, constructorName, position);
					}
				}
			case _:
		}
		return fail("WPX6124", 'the default of attribute `${attribute.name}` is not one of its enum values.', position);
	}

	static function enumValue(owner:EnumType, constructorName:String, position:Position):Expr {
		return macro @:pos(position) $p{owner.module.split(".").concat([owner.name, constructorName])};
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
