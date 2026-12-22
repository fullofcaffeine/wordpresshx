package fixture.markup;

import fixture.admin.ReviewSettings;
import wordpress.hx.hxx.ServerMarkup;

/** The body of a page that shows only settings. */
final class ReviewState {
	public static function render(settings:ReviewSettings):ServerMarkup {
		return <p>Reviewer: {settings.reviewer}</p>;
	}
}
