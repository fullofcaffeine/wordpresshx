package wordpresshx.cli;

import wordpresshx.cli.HaxeReport.HaxeError;

/** Stable, redacted command failure suitable for human or JSON diagnostics. **/
class CliFailure extends haxe.Exception {
	public final code:String;
	public final exitCode:Int;
	public final stage:String;
	public final relativePath:Null<String>;
	public final remediations:Array<String>;

	/** The errors of a failed Haxe compile, in the order Haxe printed them; empty for other failures. */
	public final compilerErrors:Array<HaxeError>;

	/** Where the failure is: the first compiler error's position, if it has one; null for a positionless failure. */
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
		this.position = this.compilerErrors.length == 0 ? null : this.compilerErrors[0].position;
	}
}
