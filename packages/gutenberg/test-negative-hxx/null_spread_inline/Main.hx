import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.ToggleControl;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	@:keep
	public static function view(maybe:Null<Bool>, change:Bool->Void):BrowserNode {
		return <ToggleControl {...{checked: maybe}} label="Notify" onChange={change}/>;
	}
}
