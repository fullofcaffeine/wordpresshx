import wordpress.hx.gutenberg.browser.BrowserNode;

/** With @:ts.optional, Genes declares note as `note?: string`, without null. **/
class Main {
	public static function main():Void {}

	public static function view():BrowserNode {
		return <Main.Caption note={null}/>;
	}

	private static function Caption(props:CaptionProps):BrowserNode {
		return <p>{props.note}</p>;
	}
}

private typedef CaptionProps = {
	@:ts.optional
	@:optional final note:String;
}
