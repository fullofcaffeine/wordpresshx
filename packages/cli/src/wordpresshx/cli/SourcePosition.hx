package wordpresshx.cli;

/** Where a reported source file lives, relative to the project. **/
enum abstract SourceOrigin(String) to String {
	/** A project file; its path is relative to the project root. */
	var Project = "project";

	/** A file that wphx wrote: below the project's state root, or in a temporary build stage. */
	var Generated = "generated";

	/** A file outside the project, such as a Haxe library. */
	var External = "external";
}

/**
	A place that a compiler reported. Lines and columns count from 1, and a
	column counts Unicode code points, as Haxe counts them; `endColumn` is the
	column just after the range, as Haxe prints `characters 13-30`. Haxe's
	`lines 4-9` form gives lines and no columns.

	`path` is the form for machine output: a project-relative path, or a path
	below a named root such as `<haxe-std>/haxe/ds/StringMap.hx`, never an
	absolute path (ADR-016). `display` is the form for a terminal, where an
	editor opens it: the same relative path for a project file, the absolute
	path for any other file.
**/
class SourcePosition {
	public final path:String;
	public final display:String;
	public final origin:SourceOrigin;
	public final line:Null<Int>;
	public final column:Null<Int>;
	public final endLine:Null<Int>;
	public final endColumn:Null<Int>;

	public function new(path:String, display:String, origin:SourceOrigin, ?line:Int, ?column:Int, ?endLine:Int, ?endColumn:Int) {
		this.path = path;
		this.display = display;
		this.origin = origin;
		this.line = line;
		this.column = column;
		this.endLine = endLine;
		this.endColumn = endColumn;
	}

	/** `display:line:column`, `display:line` or `display`, the form terminals and editors link. */
	public function label():String {
		final line = this.line;
		final column = this.column;
		return line == null ? display : column == null ? display + ":" + line : display + ":" + line + ":" + column;
	}

	public function equals(other:SourcePosition):Bool {
		return path == other.path && origin == other.origin && line == other.line && column == other.column && endLine == other.endLine
			&& endColumn == other.endColumn;
	}
}
