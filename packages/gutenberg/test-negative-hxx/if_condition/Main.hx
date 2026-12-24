import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	public static function main():Void {}

	private static function view(title:String):BrowserNode {
		return <div><if {title}><p>Titled</p></if></div>;
	}
}
