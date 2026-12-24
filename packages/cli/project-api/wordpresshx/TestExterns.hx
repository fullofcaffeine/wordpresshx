package wordpresshx;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.PositionTools;
import haxe.macro.Type.ClassType;
import haxe.macro.Type.TypedExpr;
import haxe.macro.TypedExprTools;
import wordpresshx._internal.PluginErrors;

/**
	Externs in the compile of `wphx test`. An extern declares code that a
	target may not have. A test that reaches such code fails, also when the
	code under test catches the error, with a message that names the extern;
	the other tests run.

	PHP finds out when the call runs, so there each `catch` only tells the
	runner. The interpreter looks up every function that the compiled code
	names before the first test starts, and JavaScript the parent of every
	class and every module. There, each extern is bound to a stand-in, a class
	made here whose functions throw. The extern keeps its own declaration, so
	Haxe checks each use of it as in a build. A form that a stand-in cannot
	replace is a compile error where the code uses it (`refuseValues`).
**/
class TestExterns {
	static inline final PACKAGE = "wordpresshx_test_externs";

	/** The errors of PHP about the project's externs that it does not have, one line each: the error, a tab, the message. */
	static inline final PHP_ERRORS = "wordpress-hx-test-externs";

	/** More than any call has. The interpreter takes a call with fewer arguments than a function declares, not with more. */
	static inline final ARGUMENTS = 32;

	/** The externs that have a stand-in, each named by its place in this list. */
	static final bound:Array<String> = [];

	public static function prepare():Void {
		if (Context.defined("php")) {
			Compiler.addGlobalMetadata("", "@:build(wordpresshx.TestExterns.tellCaught())", true, true, false);
			Context.onAfterTyping(types -> {
				final lines:Array<String> = [];
				for (type in types) {
					switch type {
						case TClassDecl(_.get() => declared) if (declared.isExtern && place(declared.pos) != null):
							for (line in phpErrors(declared)) {
								lines.push(line);
							}
						case _:
					}
				}
				Context.addResource(PHP_ERRORS, haxe.io.Bytes.ofString(lines.join("\n")));
			});
		} else {
			Compiler.allowPackage("php");
			Compiler.addGlobalMetadata("", "@:build(wordpresshx.TestExterns.bind())", true, true, false);
			Context.onAfterTyping(types -> {
				for (type in types) {
					switch type {
						case TClassDecl(_.get() => declared) if (!declared.isExtern && place(declared.pos) != null):
							for (field in declared.statics.get().concat(declared.fields.get())) {
								refuseValues(field.expr());
							}
							refuseValues(declared.constructor?.get().expr());
						case _:
					}
				}
			});
		}
	}

	/** The build macro of every class for PHP: each `catch` of the project first tells the runner what it caught. */
	static function tellCaught():Null<Array<Field>> {
		final type = Context.getLocalClass()?.get();
		if (type == null || type.isExtern || place(type.pos) == null) {
			return null;
		}
		final fields = Context.getBuildFields();
		for (field in fields) {
			switch field.kind {
				case FFun(method) if (method.expr == null && (field.access ?? []).contains(AExtern)):
					fillOwn(pathOf(type), field, method);
				case FFun(method) if (method.expr != null && !(field.access ?? []).contains(AMacro)):
					method.expr = telling(method.expr);
				case FVar(valueType, value) if (value != null):
					field.kind = FVar(valueType, telling(value));
				case _:
			}
		}
		return fields;
	}

	/** Give `extern static function`, in a module or in a class that also has other code, a body that throws. */
	static function fillOwn(path:String, field:Field, method:Function):Void {
		method.expr = failing(path + "." + field.name, field.pos, field.meta ?? [], false);
		field.access = field.access?.filter(modifier -> modifier != AExtern);
		field.meta = withoutNames(field.meta);
	}

	static function telling(expression:Expr):Expr {
		final inner = ExprTools.map(expression, telling);
		switch inner.expr {
			case ETry(_, catches):
				for (part in catches) {
					part.expr = macro @:pos(inner.pos) {
						wordpresshx.TestRunner.caught($i{part.name});
						${part.expr ?? macro {}};
					};
				}
			case _:
		}
		return inner;
	}

	static function phpErrors(type:ClassType):Array<String> {
		final path = pathOf(type);
		final meta = type.meta.get();
		if (!type.meta.has(":phpGlobal")) {
			final name = (nativeName(meta) ?? type.pack.concat([type.name]).join(".")).split(".").join("\\");
			return [
				for (kind in ["Class", "Interface"])
					'$kind "$name" not found\t' + message(path, type.pos, meta)
			];
		}
		final lines:Array<String> = [];
		for (field in type.statics.get()) {
			final name = nativeName(field.meta.get()) ?? field.name;
			final text = message(path + "." + field.name, field.pos, meta);
			lines.push('Call to undefined function $name()\t' + text);
			// Haxe also writes a function that is used as a value as a constant.
			lines.push('Undefined constant "$name"\t' + text);
		}
		return lines;
	}

	/** The build macro of every class: it binds an extern to a stand-in, and takes out PHP's own code, which types only for PHP. */
	static function bind():Null<Array<Field>> {
		final type = Context.getLocalClass()?.get();
		if (type == null) {
			return null;
		}
		final ofPhp = type.pack[0] == "php";
		final meta = type.meta.get();
		if (!ofPhp && (isStandard(type.pos) || (type.isExtern && Context.defined("js") && (place(type.pos) == null || isOfNode(meta))))) {
			return null;
		}
		if (type.isInterface) {
			if (type.isExtern && Context.defined("js")) {
				// No object here has it, except of the project's own classes.
				bindTo(type, []);
			}
			return null;
		}
		final path = pathOf(type);
		// `wphx check` checks the source for nulls. Here, the getters below would hide from Haxe that a value was tested.
		final checked = (Context.definedValue("wordpress-hx-test-classes") ?? "").split(",").contains(path);
		if (!checked) {
			type.meta.remove(":nullSafety");
		}
		final global = ofPhp || type.meta.has(":phpGlobal");
		final isAbstract = type.kind.match(KAbstractImpl(_));
		final fields:Array<Field> = [];
		final standIn:Array<Field> = [];
		for (field in Context.getBuildFields()) {
			if (!checked) {
				field.meta = field.meta?.filter(entry -> entry.name != ":nullSafety");
			}
			final access = field.access ?? [];
			final isStatic = access.contains(AStatic);
			final own = !type.isExtern && access.contains(AExtern) && !(Context.defined("js") && isOfNode(field.meta ?? []));
			// An object fails where it is made, so only its class is named.
			final named = own || (global && field.name != "new" && field.name != "_new");
			final fails = failing(named ? path + "." + field.name : path, named ? field.pos : type.pos, own ? field.meta ?? [] : meta, ofPhp);
			switch field.kind {
				case FFun(method) if (type.isExtern && method.expr == null):
					// Haxe makes each function of an abstract static, and calls its constructor `_new`.
					standIn.push(throwing(isAbstract && field.name == "new" ? "_new" : field.name, isStatic || isAbstract, fails));
				case FFun(method) if (own && method.expr == null):
					fillOwn(path, field, method);
				case FFun(method)
					if (ofPhp
						&& !type.isExtern
						&& !access.contains(AMacro)
						&& method.expr != null
						&& field.name != "new"
						&& (method.ret != null || field.name == "__init__")):
					method.expr = field.name == "__init__" ? macro {} : fails;
				case FVar(valueType, value) if (ofPhp && isStatic && value != null && !access.contains(AInline)):
					// Runs before the first test, so it may not throw.
					field.kind = FVar(valueType, macro wordpresshx.ReachedExtern.initial(() -> $value));
				case FVar(valueType, null) | FProp("default", _, valueType, null) if (isStatic && (type.isExtern || own)):
					// A value cannot throw, so reading it becomes a call of a getter.
					final canSet = !access.contains(AFinal) && !field.kind.match(FProp(_, "never" | "null", _, _));
					field.access = access.filter(modifier -> modifier != AFinal && modifier != AExtern);
					field.kind = FProp("get", canSet ? "set" : "never", valueType);
					for (accessor in (canSet ? ["get_", "set_"] : ["get_"])) {
						fields.push({
							name: accessor + field.name,
							access: [AStatic],
							kind: FFun({
								args: accessor == "get_" ? [] : [{name: "value", type: valueType}],
								ret: valueType,
								expr: type.isExtern ? null : fails
							}),
							pos: field.pos
						});
						standIn.push(throwing(accessor + field.name, true, fails));
					}
				case FVar(_, null) | FProp(_, _, _, null) if (type.isExtern && !isStatic):
					// Never read, since nothing makes an object of the class; `refuseValues` finds the values of an abstract.
					standIn.push({
						name: field.name,
						access: [APublic],
						kind: FVar(macro :Null<Int>),
						pos: field.pos
					});
				case _:
			}
			fields.push(field);
		}
		if (type.isExtern) {
			final fails = failing(path, type.pos, meta, ofPhp);
			// For an extern whose parent declares the constructor. A second `new` is left out.
			standIn.push(throwing("new", false, fails));
			if (Context.defined("js")) {
				// Genes writes the `super(...)` of a class that extends an extern as `Parent.call(this, ...)`.
				standIn.push(throwing("call", true, fails));
			}
			bindTo(type, standIn);
			for (field in fields) {
				field.meta = withoutNames(field.meta);
			}
		}
		return fields;
	}

	static function bindTo(type:ClassType, fields:Array<Field>):Void {
		final name = "Extern" + bound.length;
		bound.push(pathOf(type));
		Context.defineType({
			pack: [PACKAGE],
			name: name,
			meta: [{name: ":keep", pos: type.pos}],
			kind: TDClass(),
			// An overloaded function has several declarations and one name.
			fields: [
				for (index => field in fields)
					if (!Lambda.exists(fields.slice(0, index), other -> other.name == field.name)) field
			],
			pos: type.pos
		});
		type.meta.remove(":native");
		type.meta.remove(":jsRequire");
		if (Context.defined("js")) {
			// `wphx test` maps `#tests/` to the compiled files.
			type.meta.add(":jsRequire", [macro $v{'#tests/$PACKAGE/$name.js'}, macro $v{name}], type.pos);
		} else {
			type.meta.add(":native", [macro $v{'$PACKAGE.$name'}], type.pos);
		}
	}

	/** Without what gives a field another name or form than its Haxe name, which a stand-in has. */
	static function withoutNames(meta:Null<Metadata>):Null<Metadata> {
		return meta?.filter(entry -> ![":native", ":jsRequire", ":selfCall"].contains(entry.name));
	}

	/** A function of a stand-in. Haxe checks a call against the extern, so here any types do. */
	static function throwing(name:String, isStatic:Bool, body:Expr):Field {
		return {
			name: name,
			access: isStatic ? [APublic, AStatic] : [APublic],
			kind: FFun({
				params: name == "new" ? [] : [{name: "Result"}],
				args: [
					for (index in 0...ARGUMENTS)
						{name: "argument" + index, opt: true, type: macro :Null<Int>}
				],
				ret: name == "new" ? null : macro :Result,
				expr: body
			}),
			pos: body.pos
		};
	}

	/** Refuse to read a value of an extern that is not a call: without the extern it would be null, and a test could pass. */
	static function refuseValues(expression:Null<TypedExpr>):Void {
		if (expression == null) {
			return;
		}
		switch expression.expr {
			case TField(_, FStatic(_.get() => owner, _.get() => field)) if (owner.isExtern && field.kind.match(FVar(_, _)) && bound.contains(pathOf(owner))):
				final flag = Context.defined("js") ? "js" : "interp";
				PluginErrors.TestExternValue.fail(at(pathOf(owner) + "." + field.name, field.pos)
					+ " is a value of an extern, which the tests cannot read on this target", flag,
					expression.pos);
			case _:
				TypedExprTools.iter(expression, refuseValues);
		}
	}

	static function failing(name:String, position:Position, meta:Metadata, ofPhp:Bool):Expr {
		final text = ofPhp ? '$name is PHP\'s own, and this target is not PHP. Test it with `--targets php`, or move what you test into a function that does not use it.' : message(name,
			position, meta);
		return macro @:pos(position) throw wordpresshx.ReachedExtern.by($v{text});
	}

	static function message(name:String, position:Position, meta:Metadata):String {
		final required = parameter(meta, ":jsRequire");
		final move = "ove what you test into a function that does not use it";
		return at(name, position)
			+
			(isOfNode(meta) ? ' is an extern of JavaScript, and this target is not JavaScript. Test it with `--targets node`, or m$move.' : required != null ? ' is an extern of the JavaScript module `$required`, which the tests do not load. M$move, and try the extern in the editor, such as with `wphx dev`.' : ' is an extern: its code is in WordPress or PHP, not in this test run. M$move, and try the extern in WordPress, such as with `wphx dev`.');
	}

	/** `acme.Native (src/acme/Native.hx:5)` */
	static function at(name:String, position:Position):String {
		final place = place(position);
		return place == null ? name : '$name ($place)';
	}

	/** `src/acme/Native.hx:5`, or null outside the project, whose class paths alone are relative. */
	static function place(position:Position):Null<String> {
		final file = Context.getPosInfos(position).file;
		return Path.isAbsolute(file) ? null : file.split("\\").join("/") + ":" + PositionTools.toLocation(position).range.start.line;
	}

	static function isStandard(position:Position):Bool {
		final file = Path.normalize(Context.getPosInfos(position).file);
		return Lambda.exists(Compiler.getConfiguration().stdPath, root -> StringTools.startsWith(file, Path.normalize(root)));
	}

	/** Whether an extern says that it is a module or a global of Node. The files of a project and npm's are not beside the compiled tests. */
	static function isOfNode(meta:Metadata):Bool {
		final names = (Context.definedValue("wordpress-hx-test-node") ?? "").split(",");
		final required = parameter(meta, ":jsRequire");
		if (required != null) {
			return StringTools.startsWith(required, "node:") || names.contains("node:" + required);
		}
		final global = nativeName(meta);
		return global != null && !Lambda.exists(meta, entry -> entry.name == ":phpGlobal") && names.contains(global.split(".")[0]);
	}

	/** The name of a class as the author writes it, `acme.Native` or `acme.Module.Native`. */
	static function pathOf(type:ClassType):String {
		final name = switch type.kind {
			case KAbstractImpl(_.get() => declared): declared.name;
			case KModuleFields(_): return type.module;
			case _: type.name;
		};
		return type.module.split(".").pop() == name ? type.module : type.module + "." + name;
	}

	static function nativeName(meta:Metadata):Null<String> {
		return parameter(meta, ":native");
	}

	/** The first parameter of a metadata entry, when it is a text. */
	static function parameter(meta:Metadata, name:String):Null<String> {
		for (entry in meta) {
			final first = entry.name == name && entry.params != null ? entry.params[0] : null;
			switch first?.expr {
				case EConst(CString(text)):
					return text;
				case _:
			}
		}
		return null;
	}
}
#end
