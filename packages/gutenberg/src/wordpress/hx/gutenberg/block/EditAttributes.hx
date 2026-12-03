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
	 *   field of the attribute class, and each value must have its type.
	 * - `EditAttributes.set(props, attributes -> attributes.message, next)`
	 *   sets the one field that a direct selector names.
	 */
	public static macro function set(props:Expr, update:Expr, ...value:Expr):Expr {
		return wordpress.hx.gutenberg.block._internal.EditAttributesBuilder.build(props, update, value.toArray());
	}
}
