package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** After the attributes record, the render function takes a settings class the plugin does not list. */
final class SettingsRenderUnlisted {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings)],
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.unlisted
			})
		]
	});
}
