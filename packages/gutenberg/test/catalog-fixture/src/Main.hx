import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Notice;
import wordpress.hx.gutenberg.components.PanelBody;
import wordpress.hx.gutenberg.components.ToggleControl;
import wordpress.hx.gutenberg.editor.PluginSidebar;
import wordpress.hx.gutenberg.editor.SidebarName;

/**
	Components of the base catalog (Notice), the static-block catalog
	(PlainText), and the editor-plugin and data-store catalogs, which both
	admit PanelBody, ToggleControl and PluginSidebar, in one compile: the
	catalogs compose because they agree on every component they share.
**/
class Main {
	static final sidebar = SidebarName.literal("catalog-fixture");

	public static function main():Void {}

	@:keep
	public static function view():BrowserNode {
		return <PluginSidebar name={sidebar} title="Catalogs">
			<Notice>Base catalog</Notice>
			<PanelBody>
				<PlainText ariaLabel="Static block catalog" onChange={_ -> {}} value="" />
				<ToggleControl label="Editor catalogs" onChange={_ -> {}} />
			</PanelBody>
		</PluginSidebar>;
	}
}
