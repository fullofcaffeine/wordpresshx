import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.SelectControl;

class Main {
	static function main():Void {}

	static function ignore(_:String):Void {}

	static function Field():BrowserNode {
		return <SelectControl __next40pxDefaultSize={true} label="Shelf" value="fiction" options={[{value: "fiction"}]} onChange={ignore} />;
	}
}
