package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/** Typed attribute updates for native Gutenberg edit props. */
class EditAttributes {
	/**
	 * Updates block attributes with WordPress' native
	 * `props.setAttributes({...})` call, in one of two forms:
	 *
	 * - `EditAttributes.set(props, {minutes: props.attributes.minutes + 5})`
	 *   sets every field of the object literal. Each field must be a public
	 *   field of the attribute class.
	 * - `EditAttributes.set(props, attributes -> attributes.message, next)`
	 *   sets the one field that a direct selector names.
	 *
	 * Each value must already have its field's type: `null`, a dynamically
	 * typed value, an abstract that converts only through `@:to`, and a value
	 * with a type conversion or an unchecked block in it are compile errors.
	 * An enum attribute takes a constructor, and WordPress stores its
	 * `@:wpValue` string.
	 */
	public static macro function set(props:Expr, update:Expr, ...value:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.EditAttributesBuilder.build(props, update, value.toArray());
	}
}
