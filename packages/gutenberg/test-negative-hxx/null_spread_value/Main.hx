import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.ToggleControl;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	@:keep
	public static function view(maybe:Null<Bool>):BrowserNode {
		final options = {checked: maybe};
		return < ToggleControl
		{
			...options
		}
		label = "Notify"
		onChange = {
			next -> {}
		}
			/ >;
	}
}
