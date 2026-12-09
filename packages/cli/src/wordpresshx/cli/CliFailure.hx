package wordpresshx.cli;

import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/** Stable, redacted command failure suitable for human or JSON diagnostics. **/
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

	public function new(code:String, message:String, exitCode:Int, stage:String, ?relativePath:String, ?remediations:Array<String>, ?previous:haxe.Exception,
			?compilerErrors:Array<HaxeError>) {
		super(message, previous);
		this.code = code;
		this.exitCode = exitCode;
		this.stage = stage;
		this.relativePath = relativePath;
		this.remediations = remediations == null ? [] : remediations;
		this.compilerErrors = compilerErrors == null ? [] : compilerErrors;
		this.primary = primaryError(this.compilerErrors);
		final primary = this.primary;
		this.position = primary == null ? null : primary.position;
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
