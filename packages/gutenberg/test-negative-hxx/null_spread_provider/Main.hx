import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps;

@:nullSafety(Loose)
class Main {
	public static function main():Void {}

	public static function view(props:Null<ButtonProps>):BrowserNode {
		if (props != null) {
			return <Button {...props}/>;
		}
		return <Button/>;
	}
}
