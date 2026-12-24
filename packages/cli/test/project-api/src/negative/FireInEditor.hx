package negative;

/** Compiled for the browser (FIXTURE_DEFINES), with an editor class that fires a hook. */
final class FireInEditor {
	public static function open():Void {
		negative.editor.FiringPanel.open();
	}
}
