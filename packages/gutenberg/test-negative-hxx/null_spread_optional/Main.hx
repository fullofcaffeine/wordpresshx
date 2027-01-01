import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.ToggleControl;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	@:keep
	public static function view(options:{final ?checked:Bool;}, change:Bool->Void):BrowserNode {
		return <ToggleControl {...options} label="Notify" onChange={change}/>;
	}
}
