package negative;

import wordpresshx.WordPress;

final class EntryNotRegistration {
	static final registrations = [];

	public static final definition = WordPress.plugin({hooks: [registrations]});
}
