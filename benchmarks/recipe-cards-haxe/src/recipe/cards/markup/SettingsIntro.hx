package recipe.cards.markup;

/**
	The intro of Settings > Recipe Cards, which WordPress prints between the
	page heading and the settings form. It receives the saved settings.
**/
final class SettingsIntro {
	public static function render(settings:CardSettings):ServerMarkup {
		return <div class="recipe-cards-intro">
			<p>{tr("Card footer:")} <strong>{settings.footer}</strong></p>
			<p>{tr("Show cooking time:")} <strong><if {settings.showTime}>{tr("yes", {comment: "whether cards show the cooking time"})}<else>{tr("no")}</if></strong></p>
		</div>;
	}
}
