import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	@:keep
	public static function view(props:Null<ButtonProps>, maybe:Null<Bool>):BrowserNode {
		return <Main.SaveButton {...((props ?? ({disabled: maybe} : ButtonProps)) : ButtonProps)}/>;
	}

	private static function SaveButton(props:ButtonProps):BrowserNode {
		return <Button {...props}/>;
	}
}
