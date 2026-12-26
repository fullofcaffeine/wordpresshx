package wordpresshx.cli;

import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.generatedoutput.GeneratedOutputCommands;
import wordpresshx.cli.project.ProjectCommands;
import wordpresshx.cli.project.ScriptTrace;
import wordpresshx.cli.project.development.ServiceHost;
import wordpresshx.cli.scaffold.ScaffoldCommands;
import wordpresshx.cli.setup.SetupCommand;

/** Haxe-authored WordPressHx CLI entry point, emitted as Node ESM by Genes. **/
class WphxMain {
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
		if (arguments.length == 1 && (arguments[0] == "--help" || arguments[0] == "help")) {
			help();
			return;
		}
		if (arguments.length == 1 && arguments[0] == "--version") {
			nodeProcess.stdout.write("0.0.0\n");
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

	static function help():Void {
		NodeGlobals.process()
			.stdout.write('WordPressHx CLI 0.0.0\n\n'
				+ 'Usage: wphx <command> [options]\n\n'
				+ '  setup              Download what a build runs, once for this computer\n'
				+ '  new site <name>    Create a minimal Haxe-owned site project\n'
				+ '  new plugin <name>  Create a Haxe-owned native plugin project\n'
				+ '  init [name]        Initialize the current existing directory\n'
				+ '  build [--dry-run]  Type, validate, and atomically publish\n'
				+ '  check              Run the complete no-publication gate\n'
				+ '  test               Run the Haxe tests of the test roots\n'
				+ '  inspect            Explain project, inputs, build, or provenance\n'
				+ '  clean              Remove only exact manifest-owned files\n'
				+ '  doctor             Diagnose exact pins without mutation\n'
				+ '  dev [--fresh]      Development loop with a kept WordPress site; --fresh starts a new site\n'
				+ '  generated-output   Explicit per-root Git deployment policy\n'
				+ '  trace <file or ->  Show the Haxe lines of an error in the browser\n\n'
				+ 'Options: --project <path> --profile <id> --json\n');
	}
}
