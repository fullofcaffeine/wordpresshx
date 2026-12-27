package wordpresshx.cli;

import js.node.events.EventEmitter.Event;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.generatedoutput.GeneratedOutputCommands;
import wordpresshx.cli.ownership.ArtifactOwner;
import wordpresshx.cli.project.LockCommand;
import wordpresshx.cli.project.ProcessLiveness;
import wordpresshx.cli.project.ProjectCommands;
import wordpresshx.cli.project.ScriptTrace;
import wordpresshx.cli.project.development.ServiceHost;
import wordpresshx.cli.scaffold.ScaffoldCommands;
import wordpresshx.cli.setup.SetupCommand;

@:native("Error")
private extern class OutputError extends js.lib.Error {
	final code:String;
}

/** Haxe-authored WordPressHx CLI entry point, emitted as Node ESM by Genes. **/
class WphxMain {
	/**
		`wphx ... | head -1`: a write fails after its reader has ended (EPIPE) or its terminal has closed (EIO). The command does its
		work and keeps its exit status; without this, Node stops it with a stack trace. `wphx dev` stops by itself (DevEngine).
	**/
	static function unread(error:OutputError):Void {
		if (error.code != "EPIPE" && error.code != "EIO") {
			throw error;
		}
	}

	static function main():Void {
		final nodeProcess = NodeGlobals.process();
		final arguments = nodeProcess.argv.slice(2);
		if (arguments.length > 0 && arguments[0] == ServiceHost.INTERNAL_COMMAND) {
			try {
				ServiceHost.run(arguments);
			} catch (_:haxe.Exception) {
				nodeProcess.stderr.write("wphx: invalid internal service-host invocation\n");
				nodeProcess.exit(70);
			}
			return;
		}
		final outputError:Event<OutputError->Void> = "error";
		nodeProcess.stdout.on(outputError, unread);
		nodeProcess.stderr.on(outputError, unread);
		if (arguments.length == 1 && (arguments[0] == "--version" || arguments[0] == "-v")) {
			nodeProcess.stdout.write(WphxVersion.CURRENT + "\n");
			return;
		}
		final help = CommandHelp.asked(arguments);
		if (help != null) {
			nodeProcess.stdout.write(help);
			return;
		}
		if (arguments.length > 0 && arguments[0] == "trace" && !ScriptTrace.accepts(arguments)) {
			try {
				TraceCommand.run(arguments);
			} catch (failure:TraceFailure) {
				nodeProcess.stderr.write("wphx: " + failure.message + "\n");
				nodeProcess.exit(failure.exitCode);
			} catch (_:haxe.Exception) {
				nodeProcess.stderr.write("wphx: unexpected trace failure\n");
				nodeProcess.exit(70);
			}
			return;
		}
		ArtifactOwner.otherRuns = ProcessLiveness.otherRuns;
		if (arguments.indexOf("--json") < 0) {
			ArtifactOwner.onWait = writer -> nodeProcess.stderr.write("wphx: waiting for process " + writer + ", which writes the built files\n");
		}
		try {
			if (arguments.length > 0 && arguments[0] == "generated-output") {
				final status = GeneratedOutputCommands.run(arguments);
				if (status != 0) {
					nodeProcess.exit(status);
				}
				return;
			}
			if (arguments.length > 0 && (arguments[0] == "new" || arguments[0] == "init")) {
				final status = ScaffoldCommands.run(arguments);
				if (status != 0) {
					nodeProcess.exit(status);
				}
				return;
			}
			if (arguments.length > 0 && ScriptTrace.accepts(arguments)) {
				ScriptTrace.run(arguments);
				return;
			}
			if (arguments.length > 0 && arguments[0] == "lock") {
				LockCommand.run(arguments);
				return;
			}
			if (arguments.length > 0 && arguments[0] == "setup") {
				SetupCommand.run(arguments);
				return;
			}
			final invocation = CliArguments.parse(arguments);
			final status = ProjectCommands.run(invocation);
			if (invocation.command == "test") {
				// Tests can print more than a pipe holds, and `exit` would drop what is not written yet. Nothing else still runs here.
				nodeProcess.exitCode = status;
			} else if (status != 0) {
				nodeProcess.exit(status);
			}
		} catch (failure:CliFailure) {
			standaloneFailure(failure, arguments.indexOf("--json") >= 0);
			nodeProcess.exit(failure.exitCode);
		} catch (_:haxe.Exception) {
			final diagnostic = new CliFailure("WPHX9000", "unexpected internal CLI failure", 70, "command", null, [
				"Rerun with the exact locked CLI; if reproducible, report the command without secrets."
			]);
			standaloneFailure(diagnostic, arguments.indexOf("--json") >= 0);
			nodeProcess.exit(70);
		}
	}

	static function standaloneFailure(failure:CliFailure, json:Bool):Void {
		if (json) {
			// Outside a project, machine output still names a file of this machine without its absolute path (MachinePaths).
			final compile = failure.paths;
			final paths:PathNames = compile == null ? new MachinePaths(null, null, []) : compile;
			NodeGlobals.process().stderr.write(OwnershipJson.encode(paths.json(OwnershipJson.object([
				"schema" => "wordpress-hx.cli-diagnostic.v1",
				"code" => failure.code,
				"exitCode" => failure.exitCode,
				"stage" => failure.stage,
				"message" => failure.message,
				"path" => OwnershipJson.nullableText(failure.relativePath),
				"remediations" => failure.remediations
			]))) + "\n");
			return;
		}
		NodeGlobals.process().stderr.write("wphx " + failure.code + " [" + failure.stage + "]: " + failure.message + "\n");
		for (remediation in failure.remediations) {
			NodeGlobals.process().stderr.write("  fix: " + remediation + "\n");
		}
	}
}
