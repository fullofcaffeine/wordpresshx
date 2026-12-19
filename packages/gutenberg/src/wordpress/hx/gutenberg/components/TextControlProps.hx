package wordpress.hx.gutenberg.components;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** The input types of a TextControl that the SDK admits: text, and a number field. */
@:ts.type("'text' | 'number'")
enum abstract TextControlType(String) to String {
	var Text = "text";
	var Number = "number";
}

/**
 * Curated stable subset of the exact WordPress TextControl props. The
 * component passes `min`, `max`, `step` and `aria-invalid` on to its
 * `<input>`. `__next40pxDefaultSize` is required: without it, WordPress 7.0
 * logs a deprecation of the 36px size for every TextControl.
 */
@:ts.type("import('react').ComponentProps<typeof import('@wordpress/components').TextControl>")
typedef TextControlProps = {
	final __next40pxDefaultSize:Bool;
	@:native("aria-invalid")
	@:optional final ariaInvalid:Bool;
	@:optional final className:String;
	@:optional final disabled:Bool;
	@:optional final help:ReactNode;
	@:optional final hideLabelFromVision:Bool;
	final label:ReactNode;
	@:optional final max:Int;
	@:optional final min:Int;
	final onChange:String->Void;
	@:optional final step:Int;
	@:optional final type:TextControlType;
	final value:String;
}
