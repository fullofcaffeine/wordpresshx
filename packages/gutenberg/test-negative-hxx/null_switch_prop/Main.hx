import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

class Main {
	public static function main():Void {}

	public static function view(state:String, busy:Bool):BrowserNode {
		return <Button disabled={switch state {
			case "saving": true;
			default: {
				if (busy) true else null;
			}
		}}>Save</Button>;
	}
}
