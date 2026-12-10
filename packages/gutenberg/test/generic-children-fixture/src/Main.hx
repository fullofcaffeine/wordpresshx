import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	A function component whose children type is a type parameter. Genes binds
	the parameter from the child and checks the child; the lowerer does not
	need to name the type.
**/
class Main {
	public static function main():Void {}

	@:keep
	public static function view():BrowserNode {
		return <Main.Slot><strong>Element child</strong></Main.Slot>;
	}

	private static function Slot<T:ReactNode>(props:SlotProps<T>):BrowserNode {
		return <div>{props.children}</div>;
	}
}

private typedef SlotProps<T> = {
	final children:T;
}
