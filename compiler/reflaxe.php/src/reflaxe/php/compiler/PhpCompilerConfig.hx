package reflaxe.php.compiler;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import reflaxe.php.ir.PhpQualifiedName;
import sys.FileSystem;
#end

/** Closed compiler inputs that select application source and generated paths. **/
class PhpCompilerConfig {
	#if macro
	public final sourceRoot:String;
	public final targetProfile:PhpTargetProfile;

	/**
		`-D reflaxe_php_namespace=Vendor\Package`: the PHP namespace every
		generated class, including runtime helpers, is declared in. Without it
		classes are global. Two programs compiled with different namespaces can
		be loaded into one PHP process without a class name collision.
	**/
	public final namespace:Null<PhpQualifiedName>;

	/**
		`-D reflaxe_php_library`: a build without a main class. The modules
		named on the command line and the classes they use are emitted, with
		no `bootstrap.php`: PHP code loads the files in the manifest's
		`loadOrder`, then calls the classes itself.
	**/
	public final library:Bool;

	/**
		Words the PHP 7.4 parser reads as keywords anywhere in a namespace
		name, compared without letter case. `match` and `readonly` are PHP 8
		keywords; the php74-modern-v1 output also runs on PHP 8.
	**/
	static final RESERVED_NAMESPACE_WORDS = [
		"__halt_compiler",
		"abstract",
		"and",
		"array",
		"as",
		"break",
		"callable",
		"case",
		"catch",
		"class",
		"clone",
		"const",
		"continue",
		"declare",
		"default",
		"die",
		"do",
		"echo",
		"else",
		"elseif",
		"empty",
		"enddeclare",
		"endfor",
		"endforeach",
		"endif",
		"endswitch",
		"endwhile",
		"eval",
		"exit",
		"extends",
		"final",
		"finally",
		"fn",
		"for",
		"foreach",
		"function",
		"global",
		"goto",
		"if",
		"implements",
		"include",
		"include_once",
		"instanceof",
		"insteadof",
		"interface",
		"isset",
		"list",
		"match",
		"namespace",
		"new",
		"or",
		"print",
		"private",
		"protected",
		"public",
		"readonly",
		"require",
		"require_once",
		"return",
		"static",
		"switch",
		"throw",
		"trait",
		"try",
		"unset",
		"use",
		"var",
		"while",
		"xor",
		"yield",
		"__class__",
		"__dir__",
		"__file__",
		"__function__",
		"__line__",
		"__method__",
		"__namespace__",
		"__trait__"
	];

	public function new() {
		PhpSemanticCapabilities.requireAdmitted(ApplicationSourceRoot);
		this.library = Context.defined("reflaxe_php_library");
		final configuredNamespace = Context.definedValue("reflaxe_php_namespace");
		if (configuredNamespace == null) {
			this.namespace = null;
		} else {
			PhpSemanticCapabilities.requireAdmitted(PhpNamespace);
			this.namespace = try {
				PhpQualifiedName.relative(configuredNamespace);
			} catch (message:String) {
				Context.fatalError("reflaxe.php requires -D reflaxe_php_namespace=<relative PHP namespace such as Vendor\\Package>: " + message,
					Context.currentPos());
				null;
			}
			for (segment in configuredNamespace.split("\\")) {
				if (RESERVED_NAMESPACE_WORDS.indexOf(segment.toLowerCase()) >= 0) {
					Context.fatalError("reflaxe.php -D reflaxe_php_namespace segment `"
						+ segment
						+ "` is a PHP reserved word, which PHP 7.4 does not accept in a namespace name",
						Context.currentPos());
				}
			}
		}
		if (library) {
			PhpSemanticCapabilities.requireAdmitted(LibraryBuild);
		}
		final configuredProfile = Context.definedValue("reflaxe_php_profile");
		if (configuredProfile == null || StringTools.trim(configuredProfile).length == 0) {
			Context.fatalError("reflaxe.php requires -D reflaxe_php_profile=<exact profile ID>", Context.currentPos());
			this.targetProfile = Php74ModernV1;
		} else {
			try {
				this.targetProfile = PhpTargetProfile.parse(configuredProfile);
			} catch (message:String) {
				Context.fatalError(message, Context.currentPos());
				this.targetProfile = Php74ModernV1;
			}
		}
		final configuredRoot = Context.definedValue("reflaxe_php_source_root");
		if (configuredRoot == null || StringTools.trim(configuredRoot).length == 0) {
			Context.fatalError("reflaxe.php requires -D reflaxe_php_source_root=<application source directory>", Context.currentPos());
			this.sourceRoot = "";
			return;
		}
		final resolved = Path.normalize(FileSystem.fullPath(configuredRoot));
		if (!FileSystem.exists(resolved) || !FileSystem.isDirectory(resolved)) {
			Context.fatalError("reflaxe.php application source root is not a directory: " + configuredRoot, Context.currentPos());
		}
		this.sourceRoot = withoutTrailingSlash(resolved);
	}

	public function owns(position:Position):Bool {
		final info = Context.getPosInfos(position);
		if (!FileSystem.exists(info.file) || FileSystem.isDirectory(info.file)) {
			return false;
		}
		final file = Path.normalize(FileSystem.fullPath(info.file));
		return file == sourceRoot || StringTools.startsWith(file, sourceRoot + "/");
	}

	public function logicalPath(position:Position):String {
		if (!owns(position)) {
			Context.fatalError("reflaxe.php cannot emit a source outside reflaxe_php_source_root", position);
			return "invalid.hx";
		}
		final file = Path.normalize(FileSystem.fullPath(Context.getPosInfos(position).file));
		final relative = file.substr(sourceRoot.length + 1).split("\\").join("/");
		if (relative.length == 0) {
			Context.fatalError("reflaxe.php source root must contain source files rather than naming a file", position);
			return "invalid.hx";
		}
		return relative;
	}

	static function withoutTrailingSlash(value:String):String {
		var result = value.split("\\").join("/");
		while (result.length > 1 && StringTools.endsWith(result, "/")) {
			result = result.substr(0, result.length - 1);
		}
		return result;
	}
	#end
}
