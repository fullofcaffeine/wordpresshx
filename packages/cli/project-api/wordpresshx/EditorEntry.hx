package wordpresshx;

/**
	The `main` of a plugin's editor compile, which Genes compiles to the
	editor script: it registers the browser half of every block that
	`WordPress.plugin` declares in the project's entry point, in declaration
	order. wphx writes this module only into that compile.
**/
final class EditorEntry {
	public static function main():Void {
		WordPress.editorRegistrations();
	}
}
