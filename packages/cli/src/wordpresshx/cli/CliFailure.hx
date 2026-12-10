package wordpresshx.cli;

import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	Stable, redacted command failure suitable for human or JSON diagnostics.

	A failed Haxe compile passes its errors as `compilerErrors`. When the
	primary error comes from a compile-time check of WordPressHx, which writes
	its own code and fix into its message (`WPHX7001: <problem>. Fix: <fix>.`,
	see `HaxeError`), the failure has that code and that fix in place of the
	ones its stage gives, whichever compile reported it; its exit code and
	stage stay the stage's.

	A failed compile also passes its `paths` (MachinePaths), with the named
	roots of that compile, so that machine output names the files in the
	failure's message, notes and fixes as it names its `source`.
**/
class CliFailure extends haxe.Exception {
	public final code:String;
	public final exitCode:Int;
	public final stage:String;
	public final relativePath:Null<String>;
	public final remediations:Array<String>;

	/** The errors of a failed Haxe compile, in the order Haxe printed them; empty for other failures. */
	public final compilerErrors:Array<HaxeError>;

	/**
		The compiler error the diagnostic points at: the first one in a project
		file, else the first one with a position, else null.
	**/
	public final primary:Null<HaxeError>;

	/** Where the failure is: the primary compiler error's position; null for a positionless failure. */
	public final position:Null<SourcePosition>;

	/** How machine output names the files of the compile that failed; null for a failure that no compile reported. */
	public final paths:Null<PathNames>;

	public function new(code:String, message:String, exitCode:Int, stage:String, ?relativePath:String, ?remediations:Array<String>, ?previous:haxe.Exception,
			?compilerErrors:Array<HaxeError>, ?paths:PathNames) {
		super(message, previous);
		this.exitCode = exitCode;
		this.stage = stage;
		this.relativePath = relativePath;
		this.paths = paths;
		this.compilerErrors = compilerErrors == null ? [] : compilerErrors;
		this.primary = primaryError(this.compilerErrors);
		final primary = this.primary;
		this.position = primary == null ? null : primary.position;
		final checkCode = primary == null ? null : primary.code;
		final checkFix = primary == null ? null : primary.fix;
		this.code = checkCode == null ? code : checkCode;
		this.remediations = checkCode != null && checkFix != null ? [checkFix] : remediations == null ? [] : remediations;
	}

	static function primaryError(errors:Array<HaxeError>):Null<HaxeError> {
		for (error in errors) {
			final position = error.position;
			if (position != null && position.origin == SourceOrigin.Project) {
				return error;
			}
		}
		for (error in errors) {
			if (error.position != null) {
				return error;
			}
		}
		return null;
	}
}
