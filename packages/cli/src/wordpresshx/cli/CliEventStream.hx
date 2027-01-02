package wordpresshx.cli;

import js.node.Crypto;
import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.SourcePosition.SourceOrigin;
import wordpresshx.cli.closedjson.JsonValue;

/**
	Canonical JSONL event stream with a compact human rendering.

	No string of a JSON event holds an absolute path of this machine
	(ADR-016): each is named as `MachinePaths` names it, with the project
	once the configuration is read and, for a failed compile, that compile's
	named roots. The human rendering keeps absolute paths, so that a terminal
	or an editor can open them.
**/
class CliEventStream {
	/** Where the CLI README explains each code of the compile-time checks; the code in lowercase is its anchor. */
	public static inline final CHECK_REFERENCE = "https://github.com/fullofcaffeine/wordpresshx/blob/main/packages/cli/README.md#";

	final command:String;
	final json:Bool;
	final runId:String;
	final started:Float;
	var sequence:Int = 0;

	/** The project's state root (`paths.stateRoot`), once the configuration is read; a failure's file below it is generated. */
	var stateRoot:Null<String> = null;

	/** How the events name a file of this machine: without a project until the configuration is read. */
	var paths:PathNames;

	public function new(command:String, json:Bool) {
		this.command = command;
		this.json = json;
		this.runId = "run/" + Crypto.randomBytes(12).toString("hex");
		this.started = Date.now().getTime();
		this.paths = new MachinePaths(null, null, []);
	}

	/** The project's root and its state root (`paths.stateRoot`), once the configuration is read. */
	public function useProject(root:String, stateRoot:String):Void {
		this.stateRoot = stateRoot;
		this.paths = new MachinePaths(root, stateRoot, []);
	}

	public function emit(event:String, stage:String, status:String, payload:JsonValue, ?note:String):Void {
		write(event, stage, status, payload, note, paths);
	}

	/** An event whose JSON names files as `machine` does. */
	function write(event:String, stage:String, status:String, payload:JsonValue, note:Null<String>, machine:PathNames):Void {
		sequence++;
		final value = CliJson.object([
			"schema" => CliJson.text("wordpress-hx.cli-event.v1"),
			"runId" => CliJson.text(runId),
			"sequence" => CliJson.number(sequence),
			"elapsedMs" => CliJson.number(Std.int(Date.now().getTime() - started)),
			"command" => CliJson.text(command),
			"event" => CliJson.text(event),
			"stage" => CliJson.text(stage),
			"status" => CliJson.text(status),
			"payload" => json ? machine.json(payload) : payload
		]);
		if (json) {
			NodeGlobals.process().stdout.write(CanonicalJson.encode(value) + "\n");
			return;
		}
		switch (event) {
			case "stage-started":
				NodeGlobals.process().stdout.write("→ " + stage + "\n");
			case "stage-completed":
				NodeGlobals.process().stdout.write("✓ " + stage + (note == null ? "" : ": " + note) + "\n");
			case "stage-skipped":
				NodeGlobals.process().stdout.write("– " + stage + ": " + Contract.string(payload, "reason", "stage-skipped payload") + "\n");
			case "build-published":
				NodeGlobals.process().stdout.write("✓ published generation " + Contract.string(payload, "manifestDigest", "build-published payload") + "\n");
			case "build-retained":
				NodeGlobals.process().stdout.write("! rebuild failed; last-good generation retained\n");
			case "compiler-server-ready":
				NodeGlobals.process().stdout.write("✓ project compiler cache ready\n");
			case "change-detected":
				NodeGlobals.process().stdout.write("↻ " + Contract.integer(payload, "coalescedChanges", "change-detected payload") + " changed path(s)\n");
			case "service-ready":
				final service = Contract.string(payload, "serviceId", "service-ready payload");
				final url = Contract.string(payload, "url", "service-ready payload");
				NodeGlobals.process().stdout.write("✓ " + service + " ready at " + url + "\n");
				if (Contract.has(payload, "adminLogin", "service-ready payload")) {
					final login = Contract.fieldValue(payload, "adminLogin", "service-ready payload");
					NodeGlobals.process().stdout.write("  log in at " + Contract.string(login, "url", "adminLogin") + "\n");
					NodeGlobals.process().stdout.write("  user: " + Contract.string(login, "user", "adminLogin") + "\n");
					NodeGlobals.process().stdout.write("  password: " + Contract.string(login, "password", "adminLogin") + "\n");
				}
			case "watch-ready":
				NodeGlobals.process().stdout.write("✓ watching effective inputs\n");
			case "shutdown-started":
				NodeGlobals.process().stdout.write("→ shutting down development services\n");
			case "dry-run-planned":
				NodeGlobals.process().stdout.write("✓ dry-run validated; project files unchanged\n");
			case _:
		}
	}

	public function stageStarted(stage:String, payload:JsonValue):Void {
		emit("stage-started", stage, "running", payload);
	}

	/** `note`, when given, follows the stage name in the human rendering; JSON carries the payload's reason instead. */
	public function stageCompleted(stage:String, payload:JsonValue, ?note:String):Void {
		emit("stage-completed", stage, "passed", payload, note);
	}

	public function stageSkipped(stage:String, reason:String, ?mode:String):Void {
		final fields:Map<String, JsonValue> = ["reason" => CliJson.text(reason)];
		if (mode != null) {
			fields.set("mode", CliJson.text(mode));
		}
		emit("stage-skipped", stage, "skipped", CliJson.object(fields));
	}

	public function failure(failure:CliFailure, profile:String):Void {
		diagnostic(failure, profile);
		if (json) {
			write("command-completed", "command", "failed", CliJson.object([
				"exitCode" => CliJson.number(failure.exitCode),
				"reason" => CliJson.text(failure.code + ": " + failure.message)
			]), null, machinePaths(failure));
		}
	}

	/** How the events of `failure` name files: with the named roots of the compile that failed, if one did. */
	function machinePaths(failure:CliFailure):PathNames {
		final compile = failure.paths;
		return compile == null ? paths : compile;
	}

	/**
		A warning that must not be missed, such as a dev plugin that fails the
		PHP quality gate after it was published: in the terminal it stands
		between two rules; with `--json` it is an ordinary warning diagnostic.
	**/
	public function attention(failure:CliFailure, profile:String, ?buildId:String):Void {
		if (json) {
			diagnostic(failure, profile, buildId, "warning");
			return;
		}
		final rule = StringTools.lpad("", "━", 72) + "\n";
		final stderr = NodeGlobals.process().stderr;
		stderr.write("\n" + rule);
		diagnostic(failure, profile, buildId, "warning");
		stderr.write(rule + "\n");
	}

	/** The fix of a failure that has none of its own. `wphx doctor` reads the same setup first, so it cannot help with a fault in it. */
	static function generalFix(stage:String):String {
		return stage == "configuration"
			|| stage == "profile-resolution" ? "Correct the file that the message is about, or restore it from version control: wordpress-hx.json, package.json, or a file in .wphx/." : "Run `wphx doctor`: it checks the tools and the project's setup.";
	}

	public function diagnostic(failure:CliFailure, profile:String, ?buildId:String, severity:String = "error"):Void {
		final remediations = failure.remediations.length == 0 ? [generalFix(failure.stage)] : failure.remediations;
		final primary = failure.primary;
		final primaryCode = primary == null ? null : primary.code;
		// A compile-time check of the project API wrote its code and fix into its report, and the failure took them (CliFailure).
		final checked = primary != null && primaryCode != null && primary.fix != null;
		if (json) {
			final fields:Map<String, JsonValue> = [
				"code" => CliJson.text(failure.code),
				"severity" => CliJson.text(severity),
				"message" => CliJson.text(failure.message),
				"problem" => CliJson.text(primary == null ? failure.message : primary.problem),
				"profile" => CliJson.text(profile),
				"remediations" => CliJson.texts(remediations),
				"reference" => CliJson.text(primaryCode != null ? CHECK_REFERENCE + primaryCode.toLowerCase() : remediations.join(" ")
					.indexOf("wphx doctor") >= 0 ? "wphx doctor" : CHECK_REFERENCE
						+ "exit-statuses")
			];
			final source = sourceJson(failure);
			if (source != null) {
				fields.set("source", source);
			}
			if (severity == "error" && failure.compilerErrors.length > 0) {
				fields.set("errors", CliJson.array([for (error in failure.compilerErrors) errorJson(error)]));
			}
			if (primary != null && primary.notes.length > 0) {
				fields.set("notes", CliJson.array([
					for (note in primary.notes) {
						final position = note.position;
						position == null ? CliJson.object(["message" => CliJson.text(note.message)]) : CliJson.object(["message" => CliJson.text(note.message), "source" => positionJson(position)]);
					}
				]));
			}
			final payload:Map<String, JsonValue> = ["diagnostic" => CliJson.object(fields)];
			if (buildId != null) {
				payload.set("buildId", CliJson.text(buildId));
			}
			write("diagnostic", failure.stage, severity == "error" ? "failed" : "running", CliJson.object(payload), null, machinePaths(failure));
			return;
		}
		final stderr = NodeGlobals.process().stderr;
		final label = switch (severity) {
			case "error": "wphx ";
			case "warning": "wphx warning ";
			case _: "wphx info ";
		};
		final heading = label + failure.code + " [" + failure.stage + "]: ";
		final errors = failure.compilerErrors;
		if (errors.length > 0) {
			// One line per compiler error, `path:line:column: message`, so terminals and editors link it. An error with a
			// code shows its problem, with the code where the heading does not give it, and its own fix under it.
			for (index in 0...errors.length) {
				final error = errors[index];
				final position = error.position;
				final code = error.code;
				final text = code == null ? error.message : index == 0
					&& code == failure.code ? error.problem : code + ": " + error.problem;
				stderr.write((position == null ? "" : position.label() + ": ") + (index == 0 ? heading : "") + text + "\n");
				for (note in error.notes) {
					// A note at another place, such as `Base field is defined here`, keeps its own position.
					final at = note.position;
					final shown = at != null && (position == null || !at.equals(position));
					stderr.write("  ... " + (shown ? at.label() + ": " : "") + note.message + "\n");
				}
				final fix = error.fix;
				if (fix != null) {
					stderr.write("  fix: " + fix + "\n");
				}
			}
		} else {
			stderr.write(heading + failure.message + "\n");
			if (failure.relativePath != null) {
				stderr.write("  at " + failure.relativePath + "\n");
			}
		}
		// A check's fix is printed under its error above; any other failure ends with its stage's fixes.
		if (!checked) {
			for (remediation in remediations) {
				stderr.write("  fix: " + remediation + "\n");
			}
		}
	}

	/** One compiler error for machine output: its message, the code, problem, fix and README reference of a compile-time check, and its position. */
	static function errorJson(error:HaxeError):JsonValue {
		final fields:Map<String, JsonValue> = ["message" => CliJson.text(error.message)];
		final code = error.code;
		final fix = error.fix;
		if (code != null) {
			fields.set("code", CliJson.text(code));
			fields.set("problem", CliJson.text(error.problem));
			fields.set("reference", CliJson.text(CHECK_REFERENCE + code.toLowerCase()));
		}
		if (fix != null) {
			fields.set("fix", CliJson.text(fix));
		}
		final position = error.position;
		if (position != null) {
			fields.set("source", positionJson(position));
		}
		return CliJson.object(fields);
	}

	/**
		Where the diagnostic points: the compiler error's position, or the
		project file a failure names, without a line; null when it has neither,
		so a diagnostic never points at an invented line.
	**/
	function sourceJson(failure:CliFailure):Null<JsonValue> {
		final position = failure.position;
		if (position != null) {
			return positionJson(position);
		}
		final path = failure.relativePath;
		if (path == null || !projectPath(path)) {
			return null;
		}
		final root = stateRoot;
		final generated = root != null && (path == root || StringTools.startsWith(path, root + "/"));
		return CliJson.object([
			"path" => CliJson.text(path),
			"origin" => CliJson.text(generated ? SourceOrigin.Generated : SourceOrigin.Project)
		]);
	}

	/** A position for machine output: its `path` (never absolute), origin, and the lines and columns it has. */
	static function positionJson(position:SourcePosition):JsonValue {
		final fields:Map<String, JsonValue> = ["path" => CliJson.text(position.path), "origin" => CliJson.text(position.origin)];
		final line = position.line;
		final column = position.column;
		final endLine = position.endLine;
		final endColumn = position.endColumn;
		if (line != null) {
			fields.set("line", CliJson.number(line));
		}
		if (column != null) {
			fields.set("column", CliJson.number(column));
		}
		if (endLine != null) {
			fields.set("endLine", CliJson.number(endLine));
		}
		if (endColumn != null) {
			fields.set("endColumn", CliJson.number(endColumn));
		}
		return CliJson.object(fields);
	}

	static function projectPath(candidate:String):Bool {
		if (candidate.length == 0 || StringTools.startsWith(candidate, "/") || candidate.indexOf("\\") >= 0) {
			return false;
		}
		for (segment in candidate.split("/")) {
			if (segment.length == 0 || segment == "." || segment == "..") {
				return false;
			}
		}
		return true;
	}
}
