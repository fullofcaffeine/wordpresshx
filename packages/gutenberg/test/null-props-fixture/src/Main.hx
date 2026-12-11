import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Notice;

/**
	Props whose TypeScript type accepts `null` keep accepting it: an optional
	prop of a Haxe function component (Genes writes `note?: string | null`), a
	required `Null<T>` prop, a `ReactNode` prop, and React's `key`.
**/
class Main {
	public static function main():Void {}

	@:keep
	public static function view(flag:Bool):BrowserNode {
		return <ul>
			<li key={null}>
				<Main.Caption maybe={null} note={null}/>
			</li>
			<li key="conditional">
				<Main.Caption maybe={flag ? "shown" : null} note={flag ? "shown" : null}/>
			</li>
			<li key="node">
				<Notice spokenMessage={null}>Saved</Notice>
			</li>
		</ul>;
	}

	private static function Caption(props:CaptionProps):BrowserNode {
		return <p>{props.note}{props.maybe}</p>;
	}
}

private typedef CaptionProps = {
	final maybe:Null<String>;
	@:optional final note:String;
}
