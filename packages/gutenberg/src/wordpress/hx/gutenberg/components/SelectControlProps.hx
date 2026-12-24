package wordpress.hx.gutenberg.components;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/** One choice of a SelectControl: the text that people read, and the value that `onChange` receives. */
typedef SelectOption = {
	final label:String;
	final value:String;
}

/**
 * Curated stable subset of the exact WordPress SelectControl props, for one
 * choice of a list. `__next40pxDefaultSize` is required, as for a
 * TextControl: without it, WordPress 7.0 logs a deprecation of the 36px size.
 */
@:ts.type("import('react').ComponentProps<typeof import('@wordpress/components').SelectControl>")
typedef SelectControlProps = {
	final __next40pxDefaultSize:Bool;
	@:optional final className:String;
	@:optional final disabled:Bool;
	@:optional final help:ReactNode;
	@:optional final hideLabelFromVision:Bool;
	final label:ReactNode;
	final onChange:String->Void;
	final options:Array<SelectOption>;
	final value:String;
}
