package wordpresshx.cli.project;

/** One admin page under the WordPress Settings menu, saved through the Settings API. */
class PluginSettingsPage {
	/** The menu slug, which is also the settings group. */
	public final slug:String;

	public final title:String;
	public final menuTitle:String;

	/** The capability WordPress checks before it shows the page and before options.php saves it. */
	public final capability:String;

	public final settings:Array<PluginSetting>;

	/**
		The markup-package function the page prints between its heading and
		its form, or null. It takes one parameter per setting, named after the
		option, in the order of `settings`, and returns ServerMarkup.
	**/
	public final intro:Null<PluginHookCallback>;

	public final sourcePath:String;
	public final startLine:Int;
	public final startColumn:Int;
	public final endLine:Int;
	public final endColumn:Int;

	public function new(slug:String, title:String, menuTitle:String, capability:String, settings:Array<PluginSetting>, sourcePath:String, startLine:Int,
			startColumn:Int, endLine:Int, endColumn:Int, ?intro:PluginHookCallback) {
		this.slug = slug;
		this.title = title;
		this.menuTitle = menuTitle;
		this.capability = capability;
		this.settings = settings.copy();
		this.intro = intro;
		this.sourcePath = sourcePath;
		this.startLine = startLine;
		this.startColumn = startColumn;
		this.endLine = endLine;
		this.endColumn = endColumn;
	}
}
