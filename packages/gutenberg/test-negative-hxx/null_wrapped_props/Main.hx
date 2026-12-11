import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;
import wordpress.hx.gutenberg.components.ButtonProps;

/**
	ButtonProps names Button's TypeScript props through @:ts.type, so Genes
	declares disabled as `disabled?: boolean` for this function component too.
**/
class Main {
	public static function main():Void {}

	public static function view():BrowserNode {
		return <Main.SaveButton disabled={null}>Save</Main.SaveButton>;
	}

	private static function SaveButton(props:ButtonProps):BrowserNode {
		return <Button {...props}/>;
	}
}
