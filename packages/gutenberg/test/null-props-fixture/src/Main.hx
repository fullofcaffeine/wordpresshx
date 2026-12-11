import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps;
import wordpress.hx.gutenberg.components.Notice;

/**
	Props whose TypeScript type accepts `null` keep accepting it: an optional
	prop of a Haxe function component whose props type Genes writes (`note?:
	string | null`, also for a structure that extends ButtonProps), a required
	`Null<T>` prop, a `ReactNode` prop, and React's `key` and `ref` (React
	declares `ref` with a type that includes null), also on a function
	component whose props type `@:ts.type` names.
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
			<li key="ref">
				<button ref={null}>Native</button>
				<Button ref={null}>Component</Button>
				<Main.SaveButton ref={null}>Wrapped</Main.SaveButton>
			</li>
			<li key="extended">
				<Main.LabeledButton disabled={null} hint="Extends ButtonProps"/>
			</li>
		</ul>;
	}

	private static function Caption(props:CaptionProps):BrowserNode {
		return <p>{props.note}{props.maybe}</p>;
	}

	private static function SaveButton(props:ButtonProps):BrowserNode {
		return <Button {...props}/>;
	}

	private static function LabeledButton(props:LabeledButtonProps):BrowserNode {
		return <Button disabled={props.disabled == true}>{props.hint}</Button>;
	}
}

private typedef CaptionProps = {
	final maybe:Null<String>;
	@:optional final note:String;
}

private typedef LabeledButtonProps = {
	> ButtonProps,
	final hint:String;
}
