package negative;

import fixture.markup.InlineViews;
import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A settings intro must be a normal static method, not inline. */
final class MarkupInlineIntro {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {intro: InlineViews.intro})]
	});
}
