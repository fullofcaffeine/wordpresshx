import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.editor.PluginDocumentSettingPanel;

class Main {
	static function main():Void {}

	static function Panel():BrowserNode {
		return <PluginDocumentSettingPanel name="meta"><p>Fields</p></PluginDocumentSettingPanel>;
	}
}
