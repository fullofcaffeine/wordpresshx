import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	public static function main():Void {}

	public static function view():BrowserNode {
		return <Main.Caption text={null}/>;
	}

	private static function Caption(props:CaptionProps):BrowserNode {
		return <p>{props.text}</p>;
	}
}

private typedef CaptionProps = {
	final text:String;
}
