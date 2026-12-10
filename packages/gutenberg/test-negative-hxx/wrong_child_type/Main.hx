import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	public static function main():Void {}

	/**
	 * Genes checks children in the code it generates, so the view is kept, as
	 * a view that a plugin registers is.
	 */
	@:keep
	public static function view():BrowserNode {
		return <Main.Caption><strong>Not text</strong></Main.Caption>;
	}

	private static function Caption(props:CaptionProps):BrowserNode {
		return <p>{props.children}</p>;
	}
}

private typedef CaptionProps = {
	final children:String;
}
