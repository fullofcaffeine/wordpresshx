package reflaxe.php.compiler;

#if macro
import haxe.io.Path;
import haxe.macro.CompilationServer;
import haxe.macro.Compiler as MacroCompiler;
import haxe.macro.Context;
import sys.FileSystem;
import reflaxe.BaseCompiler.BaseCompilerFileOutputType;
import reflaxe.ReflectCompiler;
#end

/** Registers the generic PHP compiler only for an explicit reflaxe_php build. **/
class CompilerInit {
	#if macro
	static var initialized:Bool = false;

	public static function Start():Void {
		if (!Context.defined("reflaxe_php_output") || initialized) {
			return;
		}
		initialized = true;
		MacroCompiler.define("reflaxe_php");
		// Keep `for (index in 0...3)` a loop: Haxe's typer would write its body
		// three times, which PhpRangeLoopShape could not read back.
		MacroCompiler.define("loop_unroll_max_cost", "0");
		final config = new PhpCompilerConfig();
		retypeApplicationSources(Context.definedValue("reflaxe_php_source_root"));
		final compiler = new PhpCompiler(config);
		Context.onAfterTyping(compiler.lowerApplication);
		ReflectCompiler.AddCompiler(compiler, {
			outputDirDefineName: "reflaxe_php_output",
			fileOutputType: Manual,
			fileOutputExtension: ".php",
			targetCodeInjectionName: "__reflaxe_php__",
			expressionPreprocessors: [],
			ignoreBodilessFunctions: false,
			ignoreExterns: true,
			trackUsedTypes: true,
			deleteOldOutput: false
		});
	}

	/**
		Make Haxe type the application's own modules again on every request.

		On a warm `haxe --wait` server Haxe reuses the cached typed tree of an
		unchanged module, and that tree has already been through Haxe's filters
		(constant folding, extra parentheses). reflaxe.php regenerates the whole
		program on every build, so it must read the same trees a cold build
		reads, or warm and cold output differ. Only files under the source root
		are invalidated; the standard library and macro libraries stay cached.
	**/
	static function retypeApplicationSources(configuredRoot:String):Void {
		final files:Array<String> = [];
		collectHaxeFiles(FileSystem.absolutePath(configuredRoot), files);
		// Haxe keys its cache by the path as written on the class path, which
		// may go through a symbolic link (macOS /var -> /private/var). Invalidate
		// both the written and the resolved spelling of every file.
		final spellings:Array<String> = [];
		for (file in files) {
			spellings.push(file);
			final resolved = FileSystem.fullPath(file);
			if (resolved != file) {
				spellings.push(resolved);
			}
		}
		CompilationServer.invalidateFiles(spellings);
	}

	static function collectHaxeFiles(directory:String, files:Array<String>):Void {
		for (entry in FileSystem.readDirectory(directory)) {
			final path = Path.join([directory, entry]);
			if (FileSystem.isDirectory(path)) {
				collectHaxeFiles(path, files);
			} else if (StringTools.endsWith(entry, ".hx")) {
				files.push(path);
			}
		}
	}
	#else
	public static function Start():Void {}
	#end
}
