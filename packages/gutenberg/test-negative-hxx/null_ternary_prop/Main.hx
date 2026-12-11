import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

class Main {
	public static function main():Void {}

	public static function view(busy:Bool):BrowserNode {
		return <Button disabled={busy ? true : null}>Save</Button>;
	}
}
