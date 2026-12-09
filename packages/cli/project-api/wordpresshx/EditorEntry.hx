package wordpresshx;

/**
	The `main` of a plugin's editor compiles, which Genes compiles to an
	editor script: the block script registers the browser half of every block
	that `WordPress.plugin` declares in the project's entry point, and the
	editor extensions script runs its `editor` entries, each in declaration
	order. wphx writes this module only into those compiles.
**/
final class EditorEntry {
	public static function main():Void {
		WordPress.editorRegistrations();
	}
}
