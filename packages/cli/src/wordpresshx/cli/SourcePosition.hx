package wordpresshx.cli;

/** Where a reported source file lives, relative to the project. **/
enum abstract SourceOrigin(String) to String {
	/** A project file; its path is relative to the project root. */
	var Project = "project";

	/** A file that wphx wrote: below the project's state root (relative path) or in a build stage (absolute path). */
	var Generated = "generated";

	/** A file outside the project, such as a Haxe library; its path is absolute. */
	var External = "external";
}

/**
	A place that a compiler reported. Lines and columns count from 1;
	`endColumn` is the column just after the range, as Haxe prints
	`characters 13-30`. Haxe's `lines 4-9` form gives lines and no columns.
**/
class SourcePosition {
	public final path:String;
	public final origin:SourceOrigin;
	public final line:Null<Int>;
	public final column:Null<Int>;
	public final endLine:Null<Int>;
	public final endColumn:Null<Int>;

	public function new(path:String, origin:SourceOrigin, ?line:Int, ?column:Int, ?endLine:Int, ?endColumn:Int) {
		this.path = path;
		this.origin = origin;
		this.line = line;
		this.column = column;
		this.endLine = endLine;
		this.endColumn = endColumn;
	}

	/** `path:line:column`, `path:line` or `path`, the form terminals and editors link. */
	public function label():String {
		final line = this.line;
		final column = this.column;
		return line == null ? path : column == null ? path + ":" + line : path + ":" + line + ":" + column;
	}
}
