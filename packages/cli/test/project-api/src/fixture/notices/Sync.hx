package fixture.notices;

/** The text notices' message functions: an empty message shows no notice. */
final class Sync {
	public static function missingKey(settings:SyncSettings):String {
		return settings.apiKey == "" ? "Add an API key to start syncing." : "";
	}

	public static function welcome():String {
		return "Sync is ready.";
	}

	public static function quota_exceeded():String {
		return "";
	}
}
