package plugingenerations;

import haxe.Exception;
import js.node.Fs;
import js.node.events.EventEmitter.Event;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.project.development.PluginGenerations;
import wordpresshx.cli.project.development.WordPressReloadAdapter;

/**
	The code that `wphx dev` runs to give its WordPress site each plugin
	generation, driven by packages/cli/scripts/test-dev-plugin-generations.py.

		main.js adapter <file>
			writes the site's reload mu-plugin, which links the plugin folder
		main.js deploy <directory> <project root> <plugin folder> <source map folder> <retention ms>
			keeps one PluginGenerations for <directory>, as a wphx dev session
			does, and deploys the plugin folder for each line `deploy` on
			stdin; prints the copy's name, or `failed <code>`, on a line

	Build it from packages/cli:

		haxe -lib genes-ts -lib hxnodejs -cp src -cp project-api -cp ../../compiler/reflaxe.php/src -cp ../../compiler/wordpress/src -cp ../hxx/src -cp ../build/src -cp test/plugin-generations/src -main plugingenerations.Main -js <file>
**/
class Main {
	static function main():Void {
		final nodeProcess = NodeGlobals.process();
		final arguments = nodeProcess.argv.slice(2);
		if (arguments.length == 2 && arguments[0] == "adapter") {
			Fs.writeFileSync(arguments[1], WordPressReloadAdapter.pluginSource());
			return;
		}
		if (arguments.length != 6 || arguments[0] != "deploy") {
			nodeProcess.stderr.write("usage: main.js adapter <file> | deploy <directory> <project root> <plugin folder> <source map folder> <retention ms>\n");
			nodeProcess.exit(2);
		}
		final generations = new PluginGenerations(arguments[1], Std.parseFloat(arguments[5]));
		final projectRoot = arguments[2];
		final pluginFolder = arguments[3];
		final sourceMapFolder = arguments[4];
		var pending = "";
		final dataEvent:Event<String->Void> = "data";
		nodeProcess.stdin.setEncoding("utf8");
		nodeProcess.stdin.on(dataEvent, chunk -> {
			pending += chunk;
			var end = pending.indexOf("\n");
			while (end >= 0) {
				final line = pending.substr(0, end);
				pending = pending.substr(end + 1);
				if (line == "deploy") {
					final reply = try {
						generations.deploy(projectRoot, pluginFolder, sourceMapFolder);
					} catch (failure:CliFailure) {
						"failed " + failure.code;
					} catch (_:Exception) {
						"failed unexpected";
					}
					nodeProcess.stdout.write(reply + "\n");
				}
				end = pending.indexOf("\n");
			}
		});
	}
}
