package adminurls.markup;

import adminurls.AdvancedSettings;
import adminurls.LinkSettings;
import adminurls.Task;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress.PostTypes;
import wordpresshx.WordPress.SettingsPage;

/** Links to the plugin's own admin screens and to core's, as an admin notice or a settings page intro writes them. */
final class Links {
	public static function settings(waiting:Int):ServerMarkup {
		return
			<span>{waiting} links wait. <a href={SettingsPage.url(LinkSettings)}>Settings</a> <a href={SettingsPage.url(AdvancedSettings)}>Advanced</a></span>;
	}

	public static function tasks(label:String):ServerMarkup {
		return <p><a href={PostTypes.listUrl(Task)}>{label}</a> <a href={PostTypes.newUrl(adminurls.Task)}>Add a task</a></p>;
	}

	public static function core(label:String):ServerMarkup {
		return
			<p><a href={PostTypes.listUrl(Post)}>{label}</a> <a href={PostTypes.newUrl(Post)}>Add a post</a> <a href={PostTypes.listUrl(Page)}>Pages</a> <a href={PostTypes.newUrl(Page)}>Add a page</a></p>;
	}
}
