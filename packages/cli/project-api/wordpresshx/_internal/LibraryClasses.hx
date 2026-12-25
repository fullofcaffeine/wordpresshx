package wordpresshx._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Type;
import sys.io.File;

/**
	Tells wphx which classes of the private PHP come from Haxe's standard
	library or from `wordpresshx.api`, whose doc comments it leaves out of the
	plugin. Only the compiler knows the file that a class is written in: its
	PHP file can have another folder and another name.
**/
final class LibraryClasses {
	/**
		The init macro of the private PHP compile: writes the names of those
		classes, one on each line, to the file `wordpress-hx-library-classes`.
		A class from any other file, such as another library, is not in it.
	**/
	public static function write():Void {
		final output = Context.definedValue("wordpress-hx-library-classes");
		Context.onGenerate(types -> {
			final libraries = [directoryOf("StdTypes.hx", 0), directoryOf("wordpresshx/WordPress.hx", 1)];
			final names = new Map<String, Bool>();
			final others:Array<String> = [];
			for (type in types) {
				final base:BaseType = switch type {
					case TInst(reference, _): reference.get();
					case TEnum(reference, _): reference.get();
					case _: continue;
				};
				final name = base.pack.concat([base.name]).join(".");
				final file = Context.getPosInfos(base.pos).file;
				// The project first: a file of its own can have the name of a library's.
				if (!ReturnSwitchMacros.inProject(file)
					&& Lambda.exists(libraries, directory -> StringTools.startsWith(Path.normalize(file), directory))) {
					names.set(name, true);
				} else {
					others.push(name);
					// `@:native` can give a class the name of a library's.
					for (entry in base.meta.extract(":native")) {
						switch entry.params {
							case [{expr: EConst(CString(native, _))}]: others.push(native);
							case _:
						}
					}
				}
			}
			for (name in others) {
				names.remove(name);
			}
			File.saveContent(output, [for (name in names.keys()) name].join("\n"));
		});
	}

	/** The class path that has `module`, with a `/` at the end; `depth` is the number of folders in `module`. */
	static function directoryOf(module:String, depth:Int):String {
		var directory = Path.directory(Path.normalize(Context.resolvePath(module)));
		for (_ in 0...depth) {
			directory = Path.directory(directory);
		}
		return Path.addTrailingSlash(directory);
	}
}
#end
