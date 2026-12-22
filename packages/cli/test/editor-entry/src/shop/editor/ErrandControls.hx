package shop.editor;

import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.TextControl;
import wordpress.hx.gutenberg.editor.MetaControl;

/** Controls of the errand panel's fields, each a component that receives its field's `MetaControl`. */
final class ErrandControls {
	/** The place: a text field with help text. */
	public static function place(control:MetaControl<String>):BrowserNode {
		return <TextControl __next40pxDefaultSize={true} help="Where the errand is run." label={control.label} value={control.value} onChange={control.set} />;
	}

	/** The minutes: a button that adds five. */
	public static function minutes(control:MetaControl<Int>):BrowserNode {
		return <Button onClick={_ -> control.set(control.value + 5)}>{control.label}</Button>;
	}

	/** Not a control: it takes no argument. */
	public static function label():String {
		return "Errand";
	}
}
