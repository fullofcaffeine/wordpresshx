package wordpresshx.cli.project;

import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CommandHelp;
import wordpresshx.cli.NodeGlobals;

/** `wphx lock [--project <folder>]`: bring the project lock up to date after a change of wordpress-hx.json or of wphx. */
class LockCommand {
	public static function run(arguments:Array<String>):Void {
		final project = switch arguments.slice(1) {
			case []: NodeGlobals.process().cwd();
			case ["--project", folder]: folder;
			case rest:
				final unknown = rest[0] == "--project" ? null : rest[0];
				throw new CliFailure("WPHX0001", unknown == null ? "--project needs one folder" : "wphx lock does not know: " + unknown, 2, "command", null,
					CommandHelp.fix("lock", unknown));
		};
		final report = ProjectLock.update(ProjectLoader.discover(project));
		final lines = report.length == 0 ? ["The project lock is up to date."] : report.concat(["Commit these files."]);
		NodeGlobals.process().stdout.write(lines.join("\n") + "\n");
	}
}
