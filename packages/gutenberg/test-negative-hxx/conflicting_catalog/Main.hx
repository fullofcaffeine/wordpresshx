import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.PanelBody;

/**
	The catalog conflict-fixture admits PanelBody with another children rule
	than the editor-plugin catalog, so the two cannot be selected together.
**/
class Main {
	public static function main():Void {}

	public static function view():BrowserNode {
		return <PanelBody><span>Body</span></PanelBody>;
	}
}
