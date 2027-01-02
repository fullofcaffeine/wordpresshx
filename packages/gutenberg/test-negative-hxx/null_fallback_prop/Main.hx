import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

class Main {
	public static function main():Void {}

	public static function view(flag:Bool, value:Bool):BrowserNode {
		return <Button disabled={(flag ? null : value) ?? null}/>;
	}
}
