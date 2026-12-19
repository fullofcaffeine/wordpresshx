package shop.editor;

import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.editor.MetaControl;

/** `@wordpress/components`'s RangeControl, which the editor profile does not admit. */
@:jsRequire("@wordpress/components", "RangeControl")
extern class RangeControl {}

/** A control of the minutes that renders the RangeControl. */
final class UnadmittedControls {
	public static function minutes(control:MetaControl<Int>):BrowserNode {
		return <RangeControl />;
	}
}
