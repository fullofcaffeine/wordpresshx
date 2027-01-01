import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	@:keep
	public static function view(load:() -> ButtonProps, maybe:Null<Bool>):BrowserNode {
		return <Main.SaveButton {...((try load() catch (e:haxe.Exception) ({disabled: maybe} : ButtonProps)) : ButtonProps)}/>;
	}

	private static function SaveButton(props:ButtonProps):BrowserNode {
		return <Button {...props}/>;
	}
}
