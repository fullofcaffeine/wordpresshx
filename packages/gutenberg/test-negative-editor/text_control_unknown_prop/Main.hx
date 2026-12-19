import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.TextControl;

class Main {
	static function main():Void {}

	static function ignore(_:String):Void {}

	static function Field():BrowserNode {
		return <TextControl __next40pxDefaultSize={true} label="Due date" placeholder="Soon" value="" onChange={ignore} />;
	}
}
