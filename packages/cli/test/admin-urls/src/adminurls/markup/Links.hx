package adminurls.markup;

import adminurls.AdvancedSettings;
import adminurls.LinkSettings;
import adminurls.Task;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** Links to the plugin's own admin screens, as an admin notice or a settings page intro writes them. */
final class Links {
	public static function settings(waiting:Int):ServerMarkup {
		return
			<span>{waiting} links wait. <a href={SettingsPage.url(LinkSettings)}>Settings</a> <a href={SettingsPage.url(AdvancedSettings)}>Advanced</a></span>;
	}

	public static function tasks(label:String):ServerMarkup {
		return <p><a href={PostTypes.listUrl(Task)}>{label}</a> <a href={PostTypes.newUrl(adminurls.Task)}>Add a task</a></p>;
	}
}
