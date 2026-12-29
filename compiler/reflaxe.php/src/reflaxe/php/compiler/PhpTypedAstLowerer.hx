package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Binop;
import haxe.macro.Expr.Position;
import haxe.macro.Expr.Unop;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import reflaxe.data.ClassFuncData;
import reflaxe.php.compiler.PhpComprehensionShape.PhpComprehensionStep;
import reflaxe.php.compiler.PhpForLoopShape.PhpForLoop;
import reflaxe.php.compiler.PhpFunctionShape.PhpCoalesce;
import reflaxe.php.compiler.PhpHaxeTypes.PhpEnumAbstract;
import reflaxe.php.compiler.PhpHaxeTypes.PhpHaxeType;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordField;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordFieldType;
import reflaxe.php.compiler.PhpHaxeTypes.PhpRecordType;
import reflaxe.php.compiler.PhpRuntimeLibrary.PhpLibraryFunction;
import reflaxe.php.compiler.PhpSemanticCapabilities.PhpSemanticCapabilityId;
import reflaxe.php.compiler.PhpTypeConversions.PhpTypeProblem;
import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpClassKind;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;

using Lambda;
using reflaxe.helpers.ClassFieldHelper;

private enum ConstantIntOperation {
	Add;
	Subtract;
	Multiply;
	Modulo;
}

private typedef PhpIntDivisionOperands = {
	final left:TypedExpr;
	final right:TypedExpr;
}

private enum PhpLoweredDeclaration {
	LoweredProperty(property:PhpProperty);
	LoweredMethod(method:PhpMethod);
}

/** A method's PHP parameters and return type, and the PHPDoc its record and list parameters need. **/
private typedef PhpLoweredSignature = {
	final parameters:Array<PhpParameter>;
	final returnType:Null<PhpType>;
	final documentation:Null<PhpMethodDoc>;
}

private typedef PhpLoweredMember = {
	final name:String;
	final declaration:PhpLoweredDeclaration;
	final stringRuntimeUse:Null<Position>;
	final int32RuntimeUse:Null<Position>;

	/** The functions of the library runtime it calls, and the first call. **/
	final libraryFunctions:Array<PhpLibraryFunction>;

	final libraryRuntimeUse:Null<Position>;
}
#end

/**
	Lowers typed Haxe to PHP IR, and is the only place that decides which typed
	Haxe shapes reflaxe.php admits.

	Each match ends in a positioned compile error for the shapes it cannot
	translate, so a program either lowers completely or stops at the offending
	expression before any PHP is written. Types are recognized by path through
	`PhpHaxeTypes`, which follows typedefs and plain abstracts.

	Errors use `Context.error`, not `Context.fatalError`. Both stop a build at
	the first error, but only `Context.error` reaches an editor's diagnostics
	request as a diagnostic at the offending expression.
**/
class PhpTypedAstLowerer {
	#if macro
	final sources:PhpSourceRegistry;
	// Every member of every source-owned class, by class identity, as lowered
	// after typing. emitClass picks the members Reflaxe emits.
	final loweredMembers:Map<String, Array<PhpLoweredMember>> = [];
	var stringRuntimeTrigger:Null<Position>;
	var int32RuntimeTrigger:Null<Position>;
	var libraryRuntimeTrigger:Null<Position>;
	final libraryFunctions:Array<PhpLibraryFunction> = [];

	// False while lowering a class Reflaxe will not emit (an extern class):
	// it is checked like any class, but its source file is not read.
	var mapSources:Bool;

	// The first use of each runtime helper inside the member being lowered.
	// lowerClass credits these in emission order (see there).
	var memberStringRuntimeUse:Null<Position>;
	var memberInt32RuntimeUse:Null<Position>;
	var memberLibraryRuntimeUse:Null<Position>;
	var memberLibraryFunctions:Array<PhpLibraryFunction>;

	// PHP has one variable scope per function, so two Haxe locals with the same
	// name in different blocks of one method would be one PHP variable. A string
	// closure body shares the enclosing method's names and try count.
	var methodLocalNames:Map<String, Bool>;
	var methodTryCount:Int;

	// Every name the method's code uses, in any scope, and the names already
	// given to locals the compiler adds, so that none of them clash.
	var methodNames:Map<String, Bool>;

	// The locals (by id) that code anywhere in the method assigns again.
	var changedLocals:Map<Int, Bool>;

	// The PHP value of each local Haxe's typer makes itself, all of them named
	// "`" (see PhpForLoopShape), such as the subject of a switch.
	var haxeLocals:Map<Int, PhpExpr>;

	// The value of each `count++` in the expression being lowered, by local id.
	// orderChanges fills it and writes the change as a statement of its own.
	var changeValues:Map<Int, PhpExpr>;

	// The number of elements each Array<Int> local surely has, by local id, for
	// one whose value is known. A push in a branch or a loop can only add to it.
	var intArrayLengths:Map<Int, Int>;

	// What the code around the place being lowered has checked (see PhpProvenBounds).
	var bounds:PhpProvenBounds;

	// Lowers the calls of Haxe's standard library.
	final standard:PhpStandardLibrary;

	// The lists of the method that lose elements, by local id.
	var shortenedLists:Map<Int, Bool>;

	// The local that takes results nothing uses, once the method has one (see unusedLocalName).
	var unusedLocal:Null<String>;

	// How often each statement ID occurs in the class: Haxe copies the default
	// of a switch over two values into several branches, and the body of an
	// inline method into each caller.
	var statementIds:Map<String, Int>;

	// The declared return type of the method or closure whose body is being
	// lowered. A return statement checks its value against it (see TReturn).
	var functionReturn:Null<Type>;

	// The class whose members are being lowered (classKey), whose own static
	// methods its code calls through `self::` (see staticTarget).
	var loweredClassKey:String;

	// The namespace every generated class is declared in, or null for global
	// classes (PhpCompilerConfig.namespace).
	final namespace:Null<PhpQualifiedName>;

	/** The first value of the program that has the wrong type (see refuseTypeProblem). **/
	var typeProblem:Null<PhpTypeProblem> = null;

	public function new(sources:PhpSourceRegistry, namespace:Null<PhpQualifiedName>) {
		this.sources = sources;
		this.namespace = namespace;
		this.stringRuntimeTrigger = null;
		this.int32RuntimeTrigger = null;
		this.mapSources = true;
		this.memberStringRuntimeUse = null;
		this.memberInt32RuntimeUse = null;
		this.libraryRuntimeTrigger = null;
		this.memberLibraryRuntimeUse = null;
		this.memberLibraryFunctions = [];
		this.shortenedLists = [];
		this.bounds = new PhpProvenBounds([], []);
		this.standard = new PhpStandardLibrary(this);
		this.methodLocalNames = [];
		this.methodTryCount = 0;
		this.methodNames = [];
		this.changedLocals = [];
		this.haxeLocals = [];
		this.changeValues = [];
		this.intArrayLengths = [];
		this.unusedLocal = null;
		this.statementIds = [];
		this.functionReturn = null;
		this.loweredClassKey = "";
	}

	public function requiredStringRuntimeTrigger():Null<Position> {
		return stringRuntimeTrigger;
	}

	public function requiredInt32RuntimeTrigger():Null<Position> {
		return int32RuntimeTrigger;
	}

	public function requiredLibraryRuntimeTrigger():Null<Position> {
		return libraryRuntimeTrigger;
	}

	/** The functions of the library runtime that emitted code calls. **/
	public function requiredLibraryFunctions():Array<String> {
		return [for (name in libraryFunctions) name];
	}

	/**
		Checks and lowers every member of one source-owned class, in declaration
		order, so the first diagnostic is the first problem in the source.
		emitClass later builds the PHP class from the members Reflaxe emits.

		When Reflaxe will not emit the class (`emitted` is false), its members
		are still checked, but no source range is measured, so its file is not
		read or counted as a build input, as before lowering moved here.
	**/
	public function lowerClass(classType:ClassType, emitted:Bool):Void {
		mapSources = emitted;
		loweredClassKey = classKey(classType);
		statementIds = [];
		PhpSemanticCapabilities.requireAdmitted(StaticClass);
		if (classType.superClass != null || classType.interfaces.length != 0) {
			Context.error("reflaxe.php instance layout does not yet support inheritance or interfaces", classType.pos);
		}
		final members:Array<PhpLoweredMember> = [];
		var constructorData:Null<ClassFuncData> = null;
		if (classType.constructor != null) {
			final constructor = classType.constructor.get();
			rejectUntypedCode(constructor);
			constructorData = constructor.findFuncData(classType, false);
			if (constructorData == null) {
				Context.error("reflaxe.php application constructor has no typed function data", constructor.pos);
			} else {
				members.push(lowerMethodMember(constructor, constructorData));
			}
		}
		lowerFields(classType, classType.fields.get(), false, members);
		// After the fields, so that a field no constructor can set, such as a getter, is reported itself.
		if (constructorData != null) {
			requireFieldsSet(constructorData);
		}
		lowerFields(classType, classType.statics.get(), true, members);
		requireCaseDistinctMethodNames(classType.fields.get().concat(classType.statics.get()));
		loweredMembers.set(classKey(classType), members);
	}

	/**
		Builds the PHP class for a class Reflaxe compiles, from the members it
		names, in name order.

		Reflaxe leaves out members that are never emitted: extern members
		(CompilerInit sets ignoreExterns) and, with `-dce full`, members Haxe
		removed as unused. They were still checked by lowerClass. A runtime helper
		maps to its first use in emission order.
	**/
	public function emitClass(classType:ClassType, emittedFieldNames:Array<String>):PhpClass {
		final members = loweredMembers.get(classKey(classType));
		if (members == null) {
			Context.error("reflaxe.php internal error: Reflaxe passed a class that was not lowered after typing", classType.pos);
			return new PhpClass(PhpClassKindClass, PhpIdentifier.named(declarationName(classType)), sources.range(classType.pos), null, [], [], [],
				"class:unreachable");
		}
		final emitted = members.filter(member -> emittedFieldNames.contains(member.name));
		if (emitted.length != emittedFieldNames.length) {
			Context.error("reflaxe.php internal error: Reflaxe passed a member that was not lowered after typing", classType.pos);
		}
		emitted.sort((left, right) -> compareText(left.name, right.name));
		final properties:Array<PhpProperty> = [];
		final methods:Array<PhpMethod> = [];
		for (member in emitted) {
			switch (member.declaration) {
				case LoweredProperty(property):
					properties.push(property);
				case LoweredMethod(method):
					methods.push(method);
			}
			if (stringRuntimeTrigger == null) {
				stringRuntimeTrigger = member.stringRuntimeUse;
			}
			if (int32RuntimeTrigger == null) {
				int32RuntimeTrigger = member.int32RuntimeUse;
			}
			if (libraryRuntimeTrigger == null) {
				libraryRuntimeTrigger = member.libraryRuntimeUse;
			}
			for (name in member.libraryFunctions) {
				if (!libraryFunctions.contains(name)) {
					libraryFunctions.push(name);
				}
			}
		}
		final path = nativeClassPath(classType);
		return new PhpClass(PhpClassKindClass, PhpIdentifier.named(declarationName(classType)), sources.range(classType.pos), null, [], properties, methods,
			"class:"
			+ classType.module
			+ ":"
			+ path[path.length - 1]);
	}

	/** The runtime classes that the PHP of the members named calls. **/
	public function usedRuntimes(classType:ClassType, emittedFieldNames:Array<String>):Array<String> {
		final identities:Array<String> = [];
		final members = loweredMembers.get(classKey(classType));
		if (members != null) {
			final emitted = members.filter(member -> emittedFieldNames.contains(member.name));
			if (emitted.exists(member -> member.stringRuntimeUse != null)) {
				identities.push(PhpRuntimeLibrary.STRING_IDENTITY);
			}
			if (emitted.exists(member -> member.int32RuntimeUse != null)) {
				identities.push(PhpRuntimeLibrary.INT32_IDENTITY);
			}
			if (emitted.exists(member -> member.libraryRuntimeUse != null)) {
				identities.push(PhpRuntimeLibrary.LIBRARY_IDENTITY);
			}
		}
		return identities;
	}

	function lowerFields(classType:ClassType, fields:Array<ClassField>, isStatic:Bool, members:Array<PhpLoweredMember>):Void {
		for (field in fields) {
			rejectUntypedCode(field);
			switch (field.kind) {
				case FVar(_, write):
					members.push({
						name: memberName(field),
						declaration: LoweredProperty(lowerProperty(field, isStatic, write)),
						stringRuntimeUse: null,
						int32RuntimeUse: null,
						libraryFunctions: [],
						libraryRuntimeUse: null
					});
				case FMethod(_):
					final functionData = field.findFuncData(classType, isStatic);
					if (functionData == null) {
						Context.error("reflaxe.php application method has no typed function data", field.pos);
					} else {
						members.push(lowerMethodMember(field, functionData));
					}
			}
		}
	}

	/**
		Rejects a member that Haxe marked `:has_untyped`.

		Haxe gives a field that metadata when its body or initializer turns off
		type checking for an expression. Such an expression takes whatever type
		its context expects, and the typed tree records no conversion, so
		`return <unchecked> input;` in a function declared to return an
		abstract over String would give a String that abstract's type without
		its own code. The metadata is the only trace, so it is checked here.
	**/
	static function rejectUntypedCode(field:ClassField):Void {
		if (field.meta.has(":has_untyped")) {
			Context.error("reflaxe.php cannot lower "
				+ field.name
				+ ": Haxe marked it :has_untyped, so part of it skips type checking and its values can take any type",
				field.pos);
		}
	}

	function lowerMethodMember(field:ClassField, functionData:ClassFuncData):PhpLoweredMember {
		memberStringRuntimeUse = null;
		memberInt32RuntimeUse = null;
		memberLibraryRuntimeUse = null;
		memberLibraryFunctions = [];
		final method = lowerMethod(functionData);
		return {
			name: memberName(field),
			declaration: LoweredMethod(method),
			stringRuntimeUse: memberStringRuntimeUse,
			int32RuntimeUse: memberInt32RuntimeUse,
			libraryFunctions: memberLibraryFunctions,
			libraryRuntimeUse: memberLibraryRuntimeUse
		};
	}

	/**
		PHP method names ignore letter case, so `label` and `Label` would be one
		method in PHP. Report the clash at the Haxe field instead of emitting a
		class that PHP refuses to load.
	**/
	static function requireCaseDistinctMethodNames(fields:Array<ClassField>):Void {
		final methodNames:Map<String, String> = [];
		for (field in fields) {
			switch (field.kind) {
				case FMethod(_):
					final name = memberName(field);
					final previous = methodNames.get(name.toLowerCase());
					if (previous != null) {
						Context.error("reflaxe.php cannot emit methods " + previous + " and " + name
							+ " in one class because PHP method names ignore letter case",
							field.pos);
					}
					methodNames.set(name.toLowerCase(), name);
				case FVar(_, _):
			}
		}
	}

	/**
		Every Haxe member becomes a PHP public member.

		Haxe checks access when it compiles. A Haxe private member may still be
		called by the bootstrap (a private static main), by subclasses, and by
		classes named in @:allow or @:access. PHP checks visibility again when the
		code runs, and no PHP visibility other than public allows all of those
		callers, so emitting PHP private or protected turns valid Haxe into a
		runtime "Call to private method" error.
	**/
	static final memberVisibility:PhpVisibility = PhpPublic;

	function lowerProperty(field:ClassField, isStatic:Bool, write:VarAccess):PhpProperty {
		if (isStatic) {
			Context.error("reflaxe.php does not support static variables yet; write a static method that gives the value, such as static function limit():Int return 3;",
				field.pos);
		}
		if (field.isPublic || PhpHaxeTypes.classify(field.type) != HaxeString) {
			Context.error("reflaxe.php supports only private instance String fields in the admitted instance-layout slice", field.pos);
		}
		if (field.hasDefaultValue()) {
			Context.error("reflaxe.php instance fields do not yet support declaration initializers", field.pos);
		}
		switch (write) {
			case AccCtor:
			case _:
				Context.error("reflaxe.php instance fields must be constructor-initialized and immutable after construction", field.pos);
		}
		PhpSemanticCapabilities.requireAdmitted(PrivateInstanceStringField);
		return new PhpProperty(memberVisibility, false, PhpIdentifier.named(memberName(field)), null, PhpStringType);
	}

	/**
		The name a generated class is declared with: `Hx_` and the
		length-prefixed parts of the class path (PhpArtifactLayout.className).

		Every PHP class, method, and property name comes from declarationName,
		className, and memberName. They read `@:native` themselves: Haxe applies
		`@:native` renames in its filters, after lowering has run but before
		Reflaxe compiles, so a class or field shows its Haxe name during lowering
		and its native name afterwards. Reading the metadata gives the same
		answer at both times.
	**/
	public function declarationName(classType:ClassType):String {
		return PhpArtifactLayout.className(nativeClassPath(classType));
	}

	/**
		The name generated code refers to a class by: the declared name, and,
		with a configured namespace, root-qualified in that namespace.
	**/
	public function className(classType:ClassType):String {
		return qualified(declarationName(classType));
	}

	/**
		The class a static call names: `self` inside the class that declares
		the method, and className elsewhere. An admitted class extends nothing,
		so `self` is always that class. PHP coding standards ask for `self`,
		and a formatter rewrites the full name to it.
	**/
	function staticTarget(classType:ClassType):String {
		return classKey(classType) == loweredClassKey ? "self" : className(classType);
	}

	/** A compiler runtime class (PhpRuntimeLibrary), root-qualified as generated code refers to it. **/
	function runtimeClass(name:String):String {
		return namespace == null ? "\\" + name : qualified(name);
	}

	function qualified(name:String):String {
		return namespace == null ? name : "\\" + namespace.toString() + "\\" + name;
	}

	/** The class path after `@:native`, split at dots as Haxe does. **/
	static function nativeClassPath(classType:ClassType):Array<String> {
		final native = nativeName(classType.meta);
		return native == null ? classType.pack.concat([classType.name]) : native.split(".");
	}

	/** The PHP name of a method or property: its `@:native` name if it has one (see className). **/
	static function memberName(field:ClassField):String {
		final native = nativeName(field.meta);
		return native == null ? field.name : native;
	}

	/** The name in the first `@:native("...")` entry, which is the one Haxe applies. **/
	static function nativeName(meta:MetaAccess):Null<String> {
		for (entry in meta.get()) {
			if (entry.name == ":native") {
				return entry.params.length == 1 ? switch (entry.params[0].expr) {
					case EConst(CString(value, _)): value;
					case _: null;
				} : null;
			}
		}
		return null;
	}

	/**
		Checks the defaults of a `@:structInit` class's fields. A record class
		is not lowered as a class, so nothing else looks at how they are typed.
	**/
	public function checkRecordDefaults(classType:ClassType):Void {
		for (field in classType.fields.get()) {
			final value = field.kind.match(FVar(_, _)) ? field.expr() : null;
			if (value != null) {
				rejectUntypedCode(field);
				keepTypeProblem(PhpTypeConversions.checkDefault(value, field.type));
			}
		}
	}

	function keepTypeProblem(problem:Null<PhpTypeProblem>):Void {
		if (typeProblem == null) {
			typeProblem = problem;
		}
	}

	/** Stops the build at the first value that has another type than its place asks for (PhpTypeConversions.check). Call it when Haxe has found no error. **/
	public function refuseTypeProblem():Void {
		if (typeProblem != null) {
			Context.error(typeProblem.message, typeProblem.position);
		}
	}

	/** Lowered members are keyed by module and native path, which do not change when Haxe applies `@:native`. **/
	static function classKey(classType:ClassType):String {
		return classType.module + ":" + nativeClassPath(classType).join(".");
	}

	/**
		True for a member method of an abstract, including `@:to`, `@:op`, and
		`@:arrayAccess` functions with a body. Haxe compiles each one to a static
		method of the abstract's implementation class whose first parameter is
		the abstract's value, named `this`. Parsed Haxe source cannot name a
		parameter `this`, so in an implementation class the name identifies
		these methods. (A macro can build a parameter named `this` in any
		class; requirePhpVariableName rejects that.)

		PHP refuses `$this` as a parameter name, so when Reflaxe emits such a
		method, PHP refuses to load the file. Renaming the parameter would let
		the file load, but the method still could not run: a value of an
		abstract that is not plain (see PhpHaxeTypes) cannot be a local, a
		parameter, or a return value, and converting a value to the abstract
		is typed as a TCast node, which no lowering admits. Only another
		member method of the same abstract could call it.

		So these methods are rejected where they are declared. That includes
		methods Reflaxe would not emit (`-dce full` removes an unused one, and
		an `extern inline` one is never emitted), because the lowerer checks
		every member, emitted or not (see lowerClass), and these methods can
		never be called in the subset.

		A static method of an abstract has no `this` and lowers like any other
		static method. An abstract's constructor (`_new`) has no `this`
		parameter either; it returns the abstract, which the signature check
		rejects.
	**/
	static function isAbstractMemberMethod(functionData:ClassFuncData):Bool {
		return switch (functionData.classType.kind) {
			case KAbstractImpl(_): functionData.args.length > 0 && functionData.args[0].getName() == "this";
			case _: false;
		}
	}

	/**
		Checks the name and the signature of every method of one source-owned
		class. PhpCompiler runs this for all classes before it lowers any body,
		so a parameter that reflaxe.php does not accept is reported where it is
		declared, and never first at a call in another class.
	**/
	public function checkSignatures(classType:ClassType):Void {
		// The constructor of a `@:structInit` class is generated, so nobody
		// can correct it: its class or a field of it is reported instead.
		if (classType.constructor != null && !classType.meta.has(":structInit")) {
			final constructorData = classType.constructor.get().findFuncData(classType, false);
			if (constructorData != null) {
				lowerSignature(constructorData);
			}
		}
		for (isStatic in [false, true]) {
			for (field in (isStatic ? classType.statics : classType.fields).get()) {
				if (field.kind.match(FMethod(_))) {
					final functionData = field.findFuncData(classType, isStatic);
					if (functionData != null) {
						lowerSignature(functionData);
					}
				}
			}
		}
	}

	function lowerSignature(functionData:ClassFuncData):PhpLoweredSignature {
		if (isAbstractMemberMethod(functionData)) {
			Context.error("reflaxe.php does not support member methods on abstracts, because no admitted code can hold a value of the abstract to call them on; declare the method static or move it to a class",
				functionData.field.pos);
		}
		final names:Array<String> = [];
		for (argument in functionData.args) {
			final name = argument.getName();
			if (names.contains(name)) {
				Context.error("reflaxe.php needs another name for each parameter, because PHP does; rename one of the parameters " + name,
					parameterPosition(functionData, name));
			}
			names.push(name);
		}
		if (functionData.field.name == "new") {
			return lowerConstructorSignature(functionData);
		}
		if (StringTools.startsWith(memberName(functionData.field), "__")) {
			Context.error("reflaxe.php cannot emit a method whose name starts with two underscores, which PHP reserves for its own methods; rename "
				+ memberName(functionData.field),
				functionData.field.pos);
		}
		return lowerMethodSignature(functionData);
	}

	function lowerMethod(functionData:ClassFuncData):PhpMethod {
		final isConstructor = functionData.field.name == "new";
		final signature = lowerSignature(functionData);
		if (functionData.expr == null) {
			Context.error("reflaxe.php application methods require a typed body", functionData.field.pos);
			return unreachableMethod(functionData);
		}
		rejectEnumImplementationUse(functionData.expr);
		keepTypeProblem(PhpTypeConversions.check(functionData));
		methodLocalNames = [];
		methodTryCount = 0;
		methodNames = [];
		changedLocals = [];
		shortenedLists = [];
		haxeLocals = [];
		changeValues = [];
		intArrayLengths = [];
		unusedLocal = null;
		collectLocals(functionData.expr);
		bounds = new PhpProvenBounds(changedLocals, shortenedLists);
		functionReturn = functionData.ret;
		for (argument in functionData.args) {
			requirePhpVariableName(argument.getName(), functionData.field.pos);
			methodLocalNames.set(argument.getName(), true);
			methodNames.set(argument.getName(), true);
		}
		PhpListSharing.check(functionData.expr);
		final body = lowerStatementList(functionData.expr, true);
		return new PhpMethod(memberVisibility, functionData.isStatic, false,
			PhpIdentifier.named(isConstructor ? "__construct" : memberName(functionData.field)), signature.parameters, range(functionData.field.pos),
			signature.returnType, body, "method:"
			+ functionData.classType.module
			+ ":"
			+ memberName(functionData.field), signature.documentation);
	}

	/**
		Refuses a constructor that may use the object before each field has
		its value: a field that is not set yet is null in Haxe, and reading
		one in PHP is a fatal error.
	**/
	static function requireFieldsSet(functionData:ClassFuncData):Void {
		final fields = [
			for (field in functionData.classType.fields.get())
				if (field.kind.match(FVar(_, _))) field.name
		];
		final set = fieldsSetAfter(functionData.expr, [], fields);
		if (set.length < fields.length) {
			Context.error(FIELDS_NOT_SET, functionData.field.pos);
		}
	}

	static inline final FIELDS_NOT_SET = "reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static";

	/** The fields that surely have a value after `code`, when those in `set` have one before it. **/
	static function fieldsSetAfter(code:TypedExpr, set:Array<String>, fields:Array<String>):Array<String> {
		final after = (child:TypedExpr, before:Array<String>) -> fieldsSetAfter(child, before, fields);
		final inBoth = (left:Array<String>, right:Array<String>) -> left.filter(name -> right.contains(name));
		return switch (code.expr) {
			case TBinop(OpAssign, {expr: TField({expr: TConst(TThis)}, FInstance(_, _, fieldRef))}, value):
				after(value, set).concat([fieldRef.get().name]).filter(name -> fields.contains(name));
			case TField({expr: TConst(TThis)}, FInstance(_, _, fieldRef)) if (set.contains(fieldRef.get().name)): set;
			case TConst(TThis) if (!fields.foreach(name -> set.contains(name))):
				Context.error(FIELDS_NOT_SET, code.pos);
				set;
			case TReturn(value):
				final before = value == null ? set : after(value, set);
				if (!fields.foreach(name -> before.contains(name))) {
					Context.error(FIELDS_NOT_SET, code.pos);
				}
				fields;
			case TIf(condition, thenBranch, elseBranch):
				final before = after(condition, set);
				inBoth(after(thenBranch, before), elseBranch == null ? before : after(elseBranch, before));
			case TSwitch(subject, cases, defaultBody):
				final before = after(subject, set);
				var result = defaultBody != null ? after(defaultBody, before) : isExhaustive(subject) ? fields : before;
				for (branch in cases) {
					result = inBoth(result, after(branch.expr, before));
				}
				result;
			case TWhile(condition, body, _):
				final before = after(condition, set);
				after(body, before);
				before;
			case TTry(body, catches):
				after(body, set);
				for (handler in catches) {
					after(handler.expr, set);
				}
				set;
			// Its returns are not the constructor's, and lowerStringClosure refuses one that uses `this`.
			case TFunction(_): set;
			case _:
				var result = set;
				TypedExprTools.iter(code, child -> result = after(child, result));
				result;
		}
	}

	/**
		Refuses a use of a closed enum abstract's implementation class, for
		which reflaxe.php compiles no class (PhpHaxeTypes.isClosedEnumImplementation):
		a member that Haxe did not inline, such as a method declared without
		`inline`.
	**/
	static function rejectEnumImplementationUse(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TField(_, FStatic(classRef, fieldRef)) if (PhpHaxeTypes.isClosedEnumImplementation(classRef.get())):
				final owner = switch (classRef.get().kind) {
					case KAbstractImpl(abstractRef): abstractRef.get().name;
					case _: classRef.get().name;
				};
				Context.error("reflaxe.php inlines the constants and inline methods of enum abstract "
					+ owner
					+ " and compiles no class for it; "
					+ owner
					+ "."
					+ fieldRef.get().name
					+ " is not inline",
					expression.pos);
			case _:
		}
		TypedExprTools.iter(expression, rejectEnumImplementationUse);
	}

	function lowerConstructorSignature(functionData:ClassFuncData):PhpLoweredSignature {
		if (functionData.isStatic || PhpHaxeTypes.classify(functionData.ret) != HaxeVoid || functionData.args.length == 0) {
			Context.error("reflaxe.php constructors require at least one required String parameter", functionData.field.pos);
		}
		PhpSemanticCapabilities.requireAdmitted(RequiredStringConstructor);
		final parameters = functionData.args.map(argument -> {
			if (argument.opt || argument.expr != null) {
				Context.error("reflaxe.php constructors take no optional parameters; give the value of " + argument.getName() + " where the object is made",
					parameterPosition(functionData, argument.getName()));
			}
			if (PhpHaxeTypes.classify(argument.type) != HaxeString) {
				Context.error("reflaxe.php constructors take only String parameters, and "
					+ argument.getName()
					+ " is "
					+ TypeTools.toString(argument.type),
					parameterPosition(functionData, argument.getName()));
			}
			return PhpParameter.named(PhpIdentifier.named(argument.getName()), PhpStringType);
		});
		return {parameters: parameters, returnType: null, documentation: null};
	}

	/** The signature of a method: its return type, and each parameter by its own type (see lowerParameters). **/
	function lowerMethodSignature(functionData:ClassFuncData):PhpLoweredSignature {
		if (!functionData.isStatic) {
			PhpSemanticCapabilities.requireAdmitted(SourceOwnedInstanceMethod);
		}
		final returnType = switch (PhpHaxeTypes.classify(functionData.ret)) {
			case HaxeVoid:
				PhpSemanticCapabilities.requireAdmitted(VoidMethod);
				PhpVoidType;
			case HaxeInt:
				PhpSemanticCapabilities.requireAdmitted(IntReturn);
				PhpIntType;
			case HaxeBool:
				PhpSemanticCapabilities.requireAdmitted(BoolReturn);
				PhpBoolType;
			case HaxeString:
				PhpSemanticCapabilities.requireAdmitted(StringReturn);
				PhpStringType;
			case HaxeNullableString:
				PhpSemanticCapabilities.requireAdmitted(NullableStringReturn);
				PhpNullableType(PhpStringType);
			case HaxeIntArray | HaxeStringArray | HaxeOtherType:
				PhpArrayType;
		}
		return lowerParameters(functionData, returnType, returnType == PhpArrayType ? returnedArrayDoc(functionData) : null);
	}

	/** The PHPDoc type of the list or record a method returns; any other type is an error at the method. **/
	static function returnedArrayDoc(functionData:ClassFuncData):PhpDocType {
		final type = functionData.ret;
		switch (PhpHaxeTypes.record(type)) {
			case RejectedRecord(reason, field):
				Context.error("reflaxe.php cannot return a record from " + memberName(functionData.field) + ": " + recordAdvice(reason),
					field == null ? functionData.field.pos : field);
			case NotRecord | Record(_):
		}
		final documented = arrayDoc(type);
		if (documented == null) {
			Context.error("reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns, and "
				+ memberName(functionData.field)
				+ " returns "
				+ TypeTools.toString(type),
				functionData.field.pos);
			return PhpDocType.mixed();
		}
		PhpSemanticCapabilities.requireAdmitted(PhpHaxeTypes.listElement(type) == null ? RecordReturn : ListReturn);
		return documented;
	}

	/** Haxe gives a literal without a declared type fields that can change. **/
	static function recordAdvice(reason:String):String {
		return reason.indexOf(" is not final") == -1 ? reason : reason
			+ "; a literal needs a declared type with final fields, such as typedef Card = {final title:String;} and final card:Card = {title: \"Soup\"};";
	}

	/** The PHPDoc type of a list of strings, numbers or records, or of a record; null for any other type. **/
	static function arrayDoc(type:Type):Null<PhpDocType> {
		final element = PhpHaxeTypes.listElement(type);
		return switch (PhpHaxeTypes.classify(type)) {
			case HaxeStringArray: PhpDocType.array(PhpDocType.integer(), PhpDocType.string());
			case HaxeIntArray: PhpDocType.array(PhpDocType.integer(), PhpDocType.integer());
			case _ if (element != null):
				switch (PhpHaxeTypes.record(element)) {
					case Record(fields): PhpDocType.array(PhpDocType.integer(), recordDocType(fields));
					case RejectedRecord(_, _) | NotRecord: null;
				}
			case _:
				switch (PhpHaxeTypes.record(type)) {
					case Record(fields): recordDocType(fields);
					case RejectedRecord(_, _) | NotRecord: null;
				}
		}
	}

	static inline final RECORD_SUMMARY = "Takes each record parameter as an array of its fields.";
	static inline final RECORD_LIST_SUMMARY = "Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.";
	static inline final STRING_LIST_SUMMARY = "Takes each list of strings as an array.";
	static inline final LIST_SUMMARY = "Takes each list as an array.";
	static inline final RETURNED_RECORD_SUMMARY = "Returns a record as an array of its fields.";
	static inline final RETURNED_LIST_SUMMARY = "Returns a list as an array.";
	static inline final RETURNED_RECORD_DESCRIPTION = "The record.";
	static inline final RETURNED_LIST_DESCRIPTION = "The list.";
	static inline final INT_LIST_PARAMETER_DESCRIPTION = "Read-only list of numbers.";
	static inline final STRING_LIST_PARAMETER_DESCRIPTION = "Read-only list of strings.";
	static inline final RECORD_PARAMETER_DESCRIPTION = "Read-only record.";
	static inline final RECORD_LIST_PARAMETER_DESCRIPTION = "Read-only list of records.";

	/**
		The parameters of a method, whatever it returns. Each one is declared
		with the native PHP type that matches its own Haxe type, so a method can
		take the values, flags, counts, lists, and records it needs. A call
		lowers each argument by its parameter's type (see lowerArguments).

		A method never changes a list it takes, and nobody changes one that
		was passed on and may still be in use elsewhere (see PhpListSharing).
		PHP passing the array by value therefore behaves like Haxe sharing it.

		A record (PhpHaxeTypes.record) is a PHP array with one entry per
		field, keyed by the field's name. Its fields are final, and admitted
		code neither assigns a field nor compares records, so PHP copying the
		array is unobservable. PHP checks only `array`;
		the method's PHPDoc gives each record its array shape, such
		as `array{count: int, title: string}`, and each Array<String>
		`array<int, string>`, so a static analyzer knows the keys
		and the types of the values.
	**/
	function lowerParameters(functionData:ClassFuncData, returnType:PhpType, returnDoc:Null<PhpDocType>):PhpLoweredSignature {
		final parameterDocs:Array<PhpDocParameter> = [];
		var takesRecord = false;
		var takesList = false;
		var takesNumbers = false;
		final defaults = lowerDefaults(functionData);
		final parameters = functionData.args.map(argument -> {
			final name = argument.getName();
			final phpType = switch (PhpHaxeTypes.classify(argument.type)) {
				case HaxeString:
					PhpSemanticCapabilities.requireAdmitted(RequiredStringParameters);
					PhpStringType;
				case HaxeInt:
					PhpSemanticCapabilities.requireAdmitted(RequiredIntParameters);
					PhpIntType;
				case HaxeBool:
					PhpSemanticCapabilities.requireAdmitted(RequiredBoolParameters);
					PhpBoolType;
				case HaxeNullableString:
					PhpSemanticCapabilities.requireAdmitted(RequiredNullableStringParameter);
					PhpNullableType(PhpStringType);
				case HaxeStringArray:
					parameterDocs.push(new PhpDocParameter(PhpIdentifier.named(name), PhpDocType.array(PhpDocType.integer(), PhpDocType.string()),
						STRING_LIST_PARAMETER_DESCRIPTION));
					PhpArrayType;
				case HaxeIntArray:
					takesNumbers = true;
					parameterDocs.push(new PhpDocParameter(PhpIdentifier.named(name), PhpDocType.array(PhpDocType.integer(), PhpDocType.integer()),
						INT_LIST_PARAMETER_DESCRIPTION));
					PhpArrayType;
				case HaxeOtherType if (PhpHaxeTypes.listElement(argument.type) != null):
					final fields = requireRecordListParameter(functionData, name, argument.type);
					takesList = true;
					parameterDocs.push(new PhpDocParameter(PhpIdentifier.named(name), PhpDocType.array(PhpDocType.integer(), recordDocType(fields)),
						RECORD_LIST_PARAMETER_DESCRIPTION));
					PhpArrayType;
				case HaxeOtherType:
					final fields = requireRecordParameter(functionData, name, argument.type);
					takesRecord = true;
					parameterDocs.push(new PhpDocParameter(PhpIdentifier.named(name), recordDocType(fields), RECORD_PARAMETER_DESCRIPTION));
					PhpArrayType;
				case HaxeVoid:
					rejectParameterType(functionData, name, argument.type);
					PhpStringType;
			};
			return PhpParameter.named(PhpIdentifier.named(name), phpType, false, false, defaults[argument.index]);
		});
		final returnsList = PhpHaxeTypes.listElement(functionData.ret) != null;
		final summary = if (takesList) {
			RECORD_LIST_SUMMARY;
		} else if (takesRecord) {
			RECORD_SUMMARY;
		} else if (takesNumbers) {
			LIST_SUMMARY;
		} else if (parameterDocs.length > 0) {
			STRING_LIST_SUMMARY;
		} else {
			returnsList ? RETURNED_LIST_SUMMARY : RETURNED_RECORD_SUMMARY;
		}
		return {
			parameters: parameters,
			returnType: returnType,
			documentation: if (returnDoc != null) {
				new PhpMethodDoc(summary, parameterDocs, returnDoc, returnsList ? RETURNED_LIST_DESCRIPTION : RETURNED_RECORD_DESCRIPTION);
			} else {
				parameterDocs.length == 0 ? null : new PhpMethodDoc(summary, parameterDocs);
			}
		};
	}

	static function rejectParameterType(functionData:ClassFuncData, name:String, type:Type):Void {
		Context.error("reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and "
			+ name
			+ " is "
			+ TypeTools.toString(type),
			parameterPosition(functionData, name));
	}

	/**
		Where a parameter is declared. Haxe's typed tree has no position for a
		parameter, so this looks for its name in the text of the signature, and
		gives the whole method when it cannot tell. An error message uses it;
		nothing that is generated depends on it.
	**/
	static function parameterPosition(functionData:ClassFuncData, name:String):Position {
		final method = functionData.field.pos;
		if (functionData.expr == null || haxe.macro.Compiler.getDisplayPos() != null) {
			// An editor request can type a buffer that differs from the file.
			return method;
		}
		final info = Context.getPosInfos(method);
		final end = Context.getPosInfos(functionData.expr.pos).min;
		final text = sys.io.File.getContent(info.file);
		if (info.min < 0 || end <= info.min || end > text.length) {
			return method;
		}
		// Comments and texts become spaces, which keeps every place.
		final signature = ~/\/\*[\s\S]*?\*\/|\/\/[^\n]*|"(\\.|[^"\\])*"|'(\\.|[^'\\])*'/g.map(text.substring(info.min, end),
			skipped -> StringTools.rpad("", " ", skipped.matched(0).length));
		final declared = new EReg("[(,]\\s*(?:\\?|\\.\\.\\.)?(" + name + ")\\s*[:=,)]", "");
		if (!declared.match(signature)) {
			return method;
		}
		final found = declared.matchedPos();
		final start = info.min + found.pos + declared.matched(0).indexOf(name);
		return Context.makePosition({file: info.file, min: start, max: start + name.length});
	}

	/**
		The fields of a record parameter; any other type is an error at the
		parameter. A field that a record cannot have is reported at that
		field's declaration.
	**/
	static function requireRecordParameter(functionData:ClassFuncData, name:String, type:Type):Array<PhpRecordField> {
		return switch (PhpHaxeTypes.record(type)) {
			case Record(fields):
				PhpSemanticCapabilities.requireAdmitted(ReadOnlyRecordParameter);
				fields;
			case RejectedRecord(reason, field):
				Context.error("reflaxe.php cannot take " + name + " as a record parameter: " + reason,
					field == null ? parameterPosition(functionData, name) : field);
				[];
			case NotRecord:
				rejectParameterType(functionData, name, type);
				[];
		}
	}

	/**
		The fields of the records in a list-of-records parameter, an
		`Array<Record>`; any other array is an error at the parameter. A list
		of records is a PHP list of record arrays (see lowerParameters).
	**/
	static function requireRecordListParameter(functionData:ClassFuncData, name:String, type:Type):Array<PhpRecordField> {
		final element = PhpHaxeTypes.listElement(type);
		return switch (element == null ? NotRecord : PhpHaxeTypes.record(element)) {
			case Record(fields):
				PhpSemanticCapabilities.requireAdmitted(ReadOnlyRecordList);
				fields;
			case RejectedRecord(reason, field):
				Context.error("reflaxe.php cannot take " + name + " as a list of records: " + reason,
					field == null ? parameterPosition(functionData, name) : field);
				[];
			case NotRecord:
				rejectParameterType(functionData, name, type);
				[];
		}
	}

	/**
		The PHPDoc array shape of a record: its field names as keys, with
		their scalar types. A closed enum abstract is its underlying string or
		int.
	**/
	static function recordDocType(fields:Array<PhpRecordField>):PhpDocType {
		return PhpDocType.shape([
			for (field in fields)
				{
					key: PhpIdentifier.named(field.name),
					type: switch (field.type) {
						case RecordString | RecordStringEnum(_, _): PhpDocType.string();
						case RecordInt | RecordIntEnum(_, _): PhpDocType.integer();
						case RecordBool: PhpDocType.boolean();
					}
				}
		]);
	}

	/**
		The PHP default of each parameter, or null for a parameter that has
		none. PHP allows a default only where every later parameter has one
		too; a call gives the value of any other (see suppliedArguments).
	**/
	static function lowerDefaults(functionData:ClassFuncData):Array<Null<PhpExpr>> {
		var laterHaveDefaults = true;
		final defaults:Array<Null<PhpExpr>> = [];
		final arguments = functionData.args.copy();
		arguments.reverse();
		for (argument in arguments) {
			final value = argument.expr;
			if (value == null && !argument.opt) {
				laterHaveDefaults = false;
				defaults.unshift(null);
				continue;
			}
			final lowered = value == null ? null : lowerDefault(argument.type, value);
			if (lowered == null) {
				Context.error("reflaxe.php supports an optional parameter only as an Int, String or Bool with a constant default, such as size:Int = 2, written without a question mark, and "
					+ argument.getName()
					+ " is not one",
					parameterPosition(functionData, argument.getName()));
			}
			defaults.unshift(laterHaveDefaults ? lowered : null);
		}
		return defaults;
	}

	static function lowerDefault(type:Type, value:TypedExpr):Null<PhpExpr> {
		return switch [PhpHaxeTypes.classify(type), value.expr] {
			case [HaxeInt, _]:
				final number = constantIntValue(value);
				number == null ? null : PhpInt(number);
			case [HaxeString, TConst(TString(text))]: PhpString(text);
			case [HaxeBool, TConst(TBool(flag))]: PhpBool(flag);
			case _: null;
		}
	}

	/**
		The arguments of a call to a source-owned method. Haxe marks an
		argument that the call leaves out with null, and null given for a
		parameter with a default means the default as well. Trailing ones are
		left out in PHP, too; one before a given argument is written as its
		default, a constant.
	**/
	static function suppliedArguments(classType:ClassType, field:ClassField, isStatic:Bool, arguments:Array<TypedExpr>):Array<TypedExpr> {
		final functionData = field.findFuncData(classType, isStatic);
		if (functionData == null || !functionData.args.exists(argument -> argument.expr != null)) {
			return arguments;
		}
		final supplied:Array<TypedExpr> = [];
		var given = 0;
		for (index => parameter in functionData.args) {
			final argument = index < arguments.length ? arguments[index] : null;
			final usesDefault = parameter.expr != null && (argument == null || isNullLiteral(argument));
			if (usesDefault) {
				supplied.push(parameter.expr);
			} else if (argument != null) {
				supplied.push(argument);
				given = index + 1;
			}
		}
		return supplied.slice(0, given);
	}

	function lowerStatementList(expression:TypedExpr, allowDirectArrayMutation:Bool):Array<PhpStmt> {
		return switch (expression.expr) {
			case TBlock(expressions): inScope(() -> lowerBlock(expression, expressions, allowDirectArrayMutation));
			case TCall(target, arguments):
				inHaxeOrder(expression, () -> {
					if (isArrayMethod(target, "push")) {
						[lowerPush(expression, target, arguments, allowDirectArrayMutation)];
					} else if (isArrayMethod(target, "pop")) {
						[lowerIntArrayPop(expression, target, arguments, allowDirectArrayMutation)];
					} else {
						[lowerCall(expression, target, arguments)];
					}
				});
			case TVar(variable, initialValue):
				if (initialValue == null) {
					lowerLocalWithoutValue(expression, variable);
				} else if (variable.name == PhpForLoopShape.HAXE_LOCAL) {
					lowerSwitchSubject(variable, initialValue);
				} else {
					reserveMethodLocalName(variable.name, expression);
					final statements = lowerChosenValue(initialValue, expression,
						(value, source) -> inHaxeOrder(value, () -> lowerLocal(source, variable, value)));
					final length = PhpHaxeTypes.classify(variable.t) == HaxeIntArray ? surelyHolds(initialValue) : null;
					// A list assigned again, perhaps in a loop, can be shorter at any place.
					if (length != null && !changedLocals.exists(variable.id)) {
						intArrayLengths.set(variable.id, length);
					}
					bounds.setLocal(variable, initialValue);
					statements;
				}
			case TIf(condition, thenBranch, elseBranch):
				lowerIf(expression, condition, () -> lowerBody(thenBranch), elseBranch == null ? null : () -> lowerBody(elseBranch));
			case TSwitch(subject, cases, defaultBody):
				lowerSwitch(expression, subject, cases, defaultBody, lowerBody);
			case TWhile(condition, body, true):
				lowerWhile(expression, condition, body);
			case TWhile(condition, body, false):
				lowerDoWhile(expression, condition, body);
			// A switch becomes if and elseif, so PHP's break and continue always
			// belong to the loop, as Haxe's do.
			case TBreak: [mapped(PhpBreak, expression, "break")];
			case TContinue: [mapped(PhpContinue, expression, "continue")];
			case TBinop(OpAssign, target, value):
				switch (target.expr) {
					case TField(receiver, FInstance(classRef, _, fieldRef))
						if (sources.owns(classRef.get().pos) && PhpHaxeTypes.classify(fieldRef.get().type) == HaxeString):
						PhpSemanticCapabilities.requireAdmitted(InstanceStringFieldConstructorAssignment);
						[
							mapped(PhpAssign(PhpObjectProperty(lowerObjectValue(receiver), memberName(fieldRef.get())), lowerStringValue(value)), expression,
								"assign-instance-string")
						];
					case _:
						lowerChosenValue(value, expression,
							(chosen, source) -> inHaxeOrder(chosen, () -> [lowerAssignment(source, target, chosen, allowDirectArrayMutation)], target));
				}
			case TBinop(OpAssignOp(operation), target, value):
				final assigned = changedLocal(expression);
				if (assigned != null && needsStatements(value) && changes(value, assigned)) {
					Context.error("reflaxe.php cannot lower a compound assignment whose value changes its target; compute the value into a local first, such as final step = ...; total += step;",
						value.pos);
				}
				lowerChosenValue(value, expression, (chosen, source) -> inHaxeOrder(chosen, () -> [
					lowerCompoundAssignment(expression, source, operation, target, chosen, allowDirectArrayMutation)
				], target));
			case TUnop(operation = OpIncrement | OpDecrement, _, target):
				[
					lowerAssignment(expression, target, changedByOne(expression, operation, target), allowDirectArrayMutation)
				];
			case TReturn(null): [mapped(PhpReturnVoid, expression, "return")];
			// Null<String> is the only admitted type whose values can be null.
			// A Haxe String is declared `string` in PHP, which rejects null, so
			// no Null<String> value may reach a String position. Haxe's typer
			// lets Null<String> unify with String, so lowering checks each
			// position: lowerStringValue (arguments, locals, fields, operands)
			// rejects the null literal and every Null<String> value.
			//
			// A return is lowered by the type of its value, so a return checks
			// the function's declared type itself: a Null<String> value may be
			// returned only from a function declared Null<String>. Haxe does
			// not narrow a local after `if (s != null)`, so a checked local is
			// still Null<String> and is rejected as well. Emitting `?string`
			// for every String instead would match Haxe, where any String may
			// be null, but would drop the PHP check that keeps String values
			// non-null throughout the generated code.
			case TReturn(value): lowerChosenValue(value, expression, lowerReturn);
			case TTry(tryExpression, catches): lowerHaxeExceptionTry(expression, tryExpression, catches);
			case TMeta(_, inner) | TParenthesis(inner): lowerStatementList(inner, allowDirectArrayMutation);
			case _ if (PhpHaxeTypes.classify(expression.t).match(HaxeInt | HaxeBool | HaxeString | HaxeNullableString)):
				Context.error("reflaxe.php does not support a value that nothing uses as a statement; give it to a local, such as final result = ..., or write a condition as if (ready) show();",
					expression.pos);
				[];
			case _:
				Context.error("reflaxe.php tracer does not support statement " + expression.expr.getName(), expression.pos);
				[];
		}
	}

	function lowerReturn(value:TypedExpr, source:TypedExpr):Array<PhpStmt> {
		// The local ends here, so `return count++` returns the old value and
		// nothing can read the new one.
		final declared = functionReturn;
		return inHaxeOrder(value, () -> switch (PhpHaxeTypes.classify(value.t)) {
			case _ if (declared != null && arrayDoc(declared) != null):
				final kind = PhpHaxeTypes.listElement(declared) == null ? "return-record" : "return-list";
					[mapped(PhpReturn(lowerValueAs(value, declared)), source, kind)];
			case HaxeInt:
				PhpSemanticCapabilities.requireAdmitted(IntReturn);
				[mapped(PhpReturn(lowerIntValue(value)), source, "return-int")];
			case HaxeBool:
				PhpSemanticCapabilities.requireAdmitted(BoolReturn);
				[mapped(PhpReturn(lowerBoolValue(value)), source, "return-bool")];
			case HaxeString:
				PhpSemanticCapabilities.requireAdmitted(StringReturn);
				[mapped(PhpReturn(lowerStringValue(value)), source, "return-string")];
			case HaxeNullableString:
				if (declared == null || PhpHaxeTypes.classify(declared) != HaxeNullableString) {
					Context.error("reflaxe.php cannot return a Null<String> value from a function declared String, because PHP rejects null there; a null check does not change the value's type, so declare the function Null<String> or return a String value",
						value.pos);
				}
				PhpSemanticCapabilities.requireAdmitted(NullableStringReturn);
				[
					mapped(PhpReturn(lowerNullableStringValue(value)), source, "return-nullable-string")
				];
			case HaxeVoid | HaxeIntArray | HaxeStringArray | HaxeOtherType:
				Context.error(standard.parsedInt(value) != null ? MAYBE_NO_NUMBER : "reflaxe.php supports only Int, Bool, String, Null<String>, list, and record return expressions",
					value.pos);
				[];
		}, null, true);
	}

	/** The statements of a block. A `for` loop is one, too: Haxe's typer has already made it a while loop with a counter. **/
	function lowerBlock(block:TypedExpr, expressions:Array<TypedExpr>, allowDirectArrayMutation:Bool):Array<PhpStmt> {
		final loop = PhpForLoopShape.analyze(expressions);
		if (loop != null) {
			return switch (loop.source) {
				case OverRange(start, end): lowerRangeLoop(block, loop, start, end);
				case OverList(list): lowerListLoop(block, loop, list);
			}
		}
		if (PhpForLoopShape.isLoop(expressions)) {
			Context.error("reflaxe.php supports a for loop only over a range of Int, such as for (index in 0...count), or over the elements of a list, such as for (name in names); to number the elements, count in a local of its own, such as var index = 0; for (name in names) { index++; }",
				block.pos);
		}
		final statements:Array<PhpStmt> = [];
		for (child in expressions) {
			for (statement in lowerStatementList(child, allowDirectArrayMutation)) {
				statements.push(statement);
			}
			learnFromLeaving(child);
		}
		return statements;
	}

	/** After `if (names.length == 0) return "";` the list has an element for the rest of the block. **/
	function learnFromLeaving(statement:TypedExpr):Void {
		switch (statement.expr) {
			case TIf(condition, thenBranch, elseBranch) if (leaves(thenBranch)):
				bounds.learn(condition, false);
				if (elseBranch != null) {
					learnFromLeaving(elseBranch);
				}
			case TBlock([inner]) | TMeta(_, inner):
				learnFromLeaving(inner);
			case _:
		}
	}

	/** Whether no code after this statement runs in the same block. **/
	static function leaves(statement:TypedExpr):Bool {
		return switch (statement.expr) {
			case TReturn(_) | TThrow(_) | TBreak | TContinue: true;
			case TBlock(statements) if (statements.length > 0): leaves(statements[statements.length - 1]);
			case TIf(_, thenBranch, elseBranch) if (elseBranch != null): leaves(thenBranch) && leaves(elseBranch);
			case TMeta(_, inner) | TParenthesis(inner): leaves(inner);
			case _: false;
		}
	}

	/** Lowers code that runs only when `condition` is true, or only when it is false. **/
	function knowing<T>(condition:TypedExpr, holds:Bool, lower:Void->T):T {
		final outer = bounds.snapshot();
		bounds.learn(condition, holds);
		final result = lower();
		bounds.restore(outer);
		return result;
	}

	/** A branch or a loop body: its locals end with it, and it may add to a list but not remove or replace an element. **/
	function lowerBody(body:TypedExpr):Array<PhpStmt> {
		return inScope(() -> lowerStatementList(body, false));
	}

	/**
		Lowers a scope and then frees the names of its locals. PHP has one
		scope for the whole function, so the next block with such a name uses
		the same PHP variable. It cannot read the old value: every admitted
		local is assigned where it is declared.
	**/
	function inScope<T>(lower:Void->T):T {
		final outer = methodLocalNames.copy();
		final known = bounds.snapshot();
		final result = lower();
		methodLocalNames = outer;
		bounds.restore(known);
		return result;
	}

	function lowerIf(expression:TypedExpr, condition:TypedExpr, thenBranch:Void->Array<PhpStmt>, elseBranch:Null<Void->Array<PhpStmt>>):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(IfElse);
		final ordered = orderChanges(condition, () -> lowerCondition(condition), true);
		final thenStatements = knowing(condition, true, thenBranch);
		final test = ordered.value.expression;
		final lowered = elseBranch == null ? PhpIf(test, thenStatements) : PhpIfElse(test, thenStatements, knowing(condition, false, elseBranch));
		return ordered.before.concat([mapped(lowered, expression, ordered.value.mappingKind)]);
	}

	/**
		`for (index in start...end) body` as a PHP `for`. Haxe evaluates the
		start and then the end once, before the first pass, and refuses code
		that changes the index.

		PHP evaluates the condition on each pass, so an end that a pass could
		change, or that costs a call, is computed into a local first. The
		index stops at the end, which is an Int, so `++` never passes the
		largest Int and needs no overflow check.
	**/
	function lowerRangeLoop(expression:TypedExpr, loop:PhpForLoop, rangeStart:TypedExpr, rangeEnd:TypedExpr):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(RangeLoop);
		rejectChangedValues(rangeStart);
		rejectChangedValues(rangeEnd);
		final before:Array<PhpStmt> = [];
		final hoisted = (value:TypedExpr, suffix:String) -> {
			final name = compilerLocalName(loop.variable.name == "_" ? suffix : loop.variable.name + "_" + suffix);
			before.push(mapped(PhpLocal(name, lowerIntValue(withoutParentheses(value))), value, "range-" + suffix));
			PhpVar(name);
		};
		final endStays = isUnchangedDuring(rangeEnd, loop.body);
		final start = !endStays
			&& PhpForLoopShape.callsCode(rangeStart)
			&& PhpForLoopShape.callsCode(rangeEnd) ? hoisted(rangeStart, "start") : lowerIntValue(withoutParentheses(rangeStart));
		final end = endStays ? lowerIntValue(withoutParentheses(rangeEnd)) : hoisted(rangeEnd, "end");
		final name = loopVariableName(expression, loop, "index");
		final index = PhpVar(name);
		final body = inScope(() -> {
			bounds.setIndex(loop.variable, rangeStart, rangeEnd);
			lowerBody(loop.body);
		});
		before.push(mapped(PhpFor(PhpAssignExpr(index, start), PhpBinop("<", index, end), PhpPreIncrement(index), body), expression, "for-range"));
		return before;
	}

	/**
		`for (item in list) body` as a PHP `foreach`. Both evaluate the list
		once. Haxe then reads the array on each pass, so it sees an element
		that the body adds and a new value of the local, while PHP goes over
		the list as it was at the start. So the body may change neither; it
		has no other name for the list to change (see PhpListSharing).
	**/
	function lowerListLoop(expression:TypedExpr, loop:PhpForLoop, list:TypedExpr):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(ListLoop);
		rejectChangedValues(list);
		rejectLiteralChangedDuring(list, loop.body);
		switch (withoutParentheses(list).expr) {
			case TLocal(variable) if (changes(loop.body, variable)):
				Context.error("reflaxe.php cannot loop over "
					+ variable.name
					+ " while the loop changes it, because Haxe goes on with the changed list and PHP with the list as it was; "
					+ (changesElement(loop.body,
						variable) ? "a loop does not support pop or a change of an element, so push the new values to another list" : "loop over a copy, such as for ("
						+ loop.variable.name
						+ " in "
						+ variable.name
						+ ".copy())"),
					list.pos);
			case _:
		}
		final items = lowerLoopList(list);
		final name = loopVariableName(expression, loop, "item");
		return [mapped(PhpForeach(items, name, lowerBody(loop.body)), expression, "for-list")];
	}

	/**
		Refuses a loop over an array literal whose body changes a local that an
		element reads. Haxe evaluates the elements first, but its optimizer may
		write such a loop out as `item = first; body; item = second; body;`,
		where the second element sees the change. The same code then has two
		results in Haxe itself.
	**/
	static function rejectLiteralChangedDuring(list:TypedExpr, body:TypedExpr):Void {
		switch (withoutParentheses(list).expr) {
			case TArrayDecl(_):
				function visit(value:TypedExpr):Void {
					switch (value.expr) {
						case TLocal(variable) if (changes(body, variable)):
							Context.error("reflaxe.php cannot loop over an array literal that reads "
								+ variable.name
								+ ", because the loop changes it; give the value to a final local of its own before the loop and write that in the literal",
								value.pos);
						case _:
					}
					TypedExprTools.iter(value, visit);
				}
				visit(list);
			case _:
		}
	}

	/**
		The PHP variable of a loop's variable. By convention `_` is a variable
		that nothing reads, and loops inside each other may all use it; the
		inner one then gets a name of its own, so that it does not change the
		outer loop's.
	**/
	function loopVariableName(expression:TypedExpr, loop:PhpForLoop, unread:String):String {
		final name = loop.variable.name;
		if (name == "_" && methodLocalNames.exists(name) && countReads(loop.body, loop.variable) == 0) {
			return compilerLocalName(unread);
		}
		reserveMethodLocalName(name, expression);
		return name;
	}

	static inline final LOOP_LIST = "reflaxe.php supports a loop over a list only when it is a list of String, Int or records with final fields, or an array literal of Bool; it cannot loop over a literal of records, or one with a type of its own such as ([1] : Array<Int>), that is written in the loop, so give the list to a local with a type first, such as final cards:Array<Card> = [...]";

	/** The PHP array a loop goes over: a list, or an array literal of Bool. **/
	function lowerLoopList(list:TypedExpr):PhpExpr {
		final element = PhpHaxeTypes.listElement(list.t);
		// Haxe converts a literal whose type is given, `([{name: "a"}] : Array<Item>)`, and reflaxe.php reads no converted list.
		final converted = withoutParentheses(list).expr.match(TCast(_, _));
		return switch (withoutParentheses(list).expr) {
			case _ if (arrayDoc(list.t) != null && !converted): lowerListValue(list, list.t);
			case TArrayDecl(values) if (element != null && PhpHaxeTypes.classify(element) == HaxeBool):
				listLiteral(values, lowerBoolValue);
			case _:
				Context.error(LOOP_LIST, list.pos);
				PhpLongArray([]);
		}
	}

	static function listLiteral(values:Array<TypedExpr>, lower:TypedExpr->PhpExpr):PhpExpr {
		return PhpLongArray(values.map(value -> {key: null, value: lower(value)}));
	}

	/**
		A while loop. A `count--` in its condition runs before each pass, also
		after a `continue`, so the loop becomes `while ( true )` with the
		change and the test at its start.
	**/
	function lowerWhile(expression:TypedExpr, condition:TypedExpr, body:TypedExpr):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(WhileLoop);
		final ordered = orderChanges(condition, () -> lowerCondition(condition), true);
		final test = ordered.value.expression;
		final statements = knowing(condition, true, () -> lowerBody(body));
		final kind = StringTools.startsWith(ordered.value.mappingKind, "if-int") ? "while-int" : "while-bool";
		if (ordered.before.length == 0) {
			return [mapped(PhpWhile(test, statements), expression, kind)];
		}
		final end = mapped(PhpIf(negated(test), [PhpBreak]), condition, "while-end");
		return [
			mapped(PhpWhile(PhpBool(true), ordered.before.concat([end]).concat(statements)), expression, kind)
		];
	}

	/**
		A do-while loop, as PHP's own. A `count--` in its condition becomes the
		last statement of the body, which a `continue` would skip in PHP but
		not in Haxe, so the two together are refused.
	**/
	function lowerDoWhile(expression:TypedExpr, condition:TypedExpr, body:TypedExpr):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(DoWhileLoop);
		final statements = lowerBody(body);
		final ordered = orderChanges(condition, () -> lowerCondition(condition), true);
		if (ordered.before.length > 0 && continues(body)) {
			Context.error("reflaxe.php supports ++ and -- in the condition of a do-while loop only when its body has no continue; put the code that continue skips into an if instead",
				condition.pos);
		}
		return [
			mapped(PhpDoWhile(statements.concat(ordered.before), ordered.value.expression), expression, "do-while")
		];
	}

	/** Whether a loop's body has a `continue` of that loop, not of a loop inside it. **/
	static function continues(body:TypedExpr):Bool {
		return switch (body.expr) {
			case TContinue: true;
			case TWhile(_, _, _) | TFor(_, _, _) | TFunction(_): false;
			case _:
				var found = false;
				TypedExprTools.iter(body, child -> found = found || continues(child));
				found;
		}
	}

	/** The opposite of a condition. Its operands are Int, Bool, String or null, never a Float, whose NaN is neither less nor more. **/
	static function negated(condition:PhpExpr):PhpExpr {
		return switch (condition) {
			case PhpBinop("<", left, right): PhpBinop(">=", left, right);
			case PhpBinop("<=", left, right): PhpBinop(">", left, right);
			case PhpBinop(">", left, right): PhpBinop("<=", left, right);
			case PhpBinop(">=", left, right): PhpBinop("<", left, right);
			case PhpBinop("===", left, right): PhpBinop("!==", left, right);
			case PhpBinop("!==", left, right): PhpBinop("===", left, right);
			case PhpNot(inner): inner;
			case _: PhpNot(condition);
		}
	}

	/** Whether the end of a range may stay in the loop's condition: a constant, or a local or a record's field that the body does not change. **/
	function isUnchangedDuring(end:TypedExpr, body:TypedExpr):Bool {
		final record = recordRead(end);
		return constantIntValue(end) != null || (record != null && !changes(body, record)) || switch (withoutParentheses(end).expr) {
			case TLocal(variable): !changes(body, variable);
			case _: false;
		}}

	/**
		The local whose record's field a value reads, or null for any other
		value. The fields of a record are final, so the read gives the same
		value each time until the local gets another record.
	**/
	static function recordRead(value:TypedExpr):Null<TVar> {
		return switch (withoutParentheses(value).expr) {
			case TField({expr: TLocal(variable)}, _) if (PhpHaxeTypes.record(variable.t).match(Record(_))): variable;
			case _: null;
		}
	}

	/**
		A local that Haxe's typer makes for the subject of a switch that is
		not a local already, so that it is evaluated once. The cases read a
		record's field itself, unless the method gives its local another record.
	**/
	function lowerSwitchSubject(variable:TVar, subject:TypedExpr):Array<PhpStmt> {
		final ordered = orderChanges(subject, () -> lowerSwitchedValue(subject), true);
		final record = recordRead(subject);
		if (record != null && !changedLocals.exists(record.id)) {
			haxeLocals.set(variable.id, ordered.value);
			bounds.setSubject(variable, subject);
			return [];
		}
		bounds.setSubject(variable, subject);
		final name = compilerLocalName("subject");
		haxeLocals.set(variable.id, PhpVar(name));
		return ordered.before.concat([mapped(PhpLocal(name, ordered.value), subject, "switch-subject")]);
	}

	/** A value a switch can compare: an Int, a String, or a closed enum abstract's value. **/
	function lowerSwitchedValue(value:TypedExpr):PhpExpr {
		return switch (PhpHaxeTypes.classify(value.t)) {
			case HaxeInt: lowerIntValue(withoutParentheses(value));
			case HaxeString: lowerStringValue(value);
			case _ if (PhpHaxeTypes.enumAbstract(value.t).match(ClosedEnumAbstract(_))): lowerEnumValue(value);
			case _:
				Context.error("reflaxe.php supports a switch, and other code that needs a local Haxe makes itself, only over Int, String, and closed enum abstract values",
					value.pos);
				PhpNull;
		}
	}

	/**
		A switch as if and elseif with `===`. PHP's own switch compares with
		`==`, which takes "10" and "1e1" for one value. The subject is a local
		or a constant, so comparing it again evaluates nothing twice.

		Haxe marks the subject of a switch without a default whose cases
		cover every value; the last case then needs no comparison.
	**/
	function lowerSwitch(expression:TypedExpr, subject:TypedExpr, cases:Array<{values:Array<TypedExpr>, expr:TypedExpr}>, defaultBody:Null<TypedExpr>,
			lowerBranch:TypedExpr->Array<PhpStmt>):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(SwitchStatement);
		final compared = lowerSwitchedValue(subject);
		final last = defaultBody == null && isExhaustive(subject) ? cases[cases.length - 1] : null;
		final tested = last == null ? cases : cases.slice(0, cases.length - 1);
		final branches = tested.map(branch -> {
			test: lowerCaseTest(compared, branch.values),
			body: inScope(() -> {
				learnCase(subject, [branch], true);
				lowerBranch(branch.expr);
			})
		});
		final otherwise = last == null ? defaultBody : last.expr;
		var chain = otherwise == null ? [] : inScope(() -> {
			learnCase(subject, tested, false);
			lowerBranch(otherwise);
		});
		branches.reverse();
		for (branch in branches) {
			chain = [
				chain.length == 0 ? PhpIf(branch.test, branch.body) : PhpIfElse(branch.test, branch.body, chain)
			];
		}
		return branches.length == 0 ? chain : [mapped(chain[0], expression, "switch")];
	}

	/** What the branch of one case, or the code after all of them, knows about the subject. **/
	function learnCase(subject:TypedExpr, cases:Array<{values:Array<TypedExpr>, expr:TypedExpr}>, matches:Bool):Void {
		for (branch in cases) {
			for (value in branch.values) {
				if (PhpHaxeTypes.classify(value.t) == HaxeInt && (!matches || branch.values.length == 1)) {
					bounds.learn({expr: TBinop(OpEq, subject, value), pos: value.pos, t: value.t}, matches);
				}
			}
		}
	}

	static function lowerCaseTest(subject:PhpExpr, values:Array<TypedExpr>):PhpExpr {
		var test:Null<PhpExpr> = null;
		for (value in values) {
			final comparison = equality("===", subject, lowerCaseConstant(value));
			test = test == null ? comparison : PhpBinop("||", test, comparison);
		}
		return test == null ? PhpBool(false) : test;
	}

	static function lowerCaseConstant(value:TypedExpr):PhpExpr {
		final number = constantIntValue(value);
		return number != null ? PhpInt(number) : switch (value.expr) {
			case TConst(TString(text)): PhpString(text);
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null): lowerCaseConstant(inner);
			case _:
				Context.error("reflaxe.php supports only Int and String constants as the values of a case", value.pos);
				PhpNull;
		}
	}

	static function isExhaustive(subject:TypedExpr):Bool {
		return switch (subject.expr) {
			case TMeta(entry, inner): entry.name == ":exhaustive" || isExhaustive(inner);
			case TParenthesis(inner): isExhaustive(inner);
			case _: false;
		}
	}

	/**
		Lowers a value that a statement returns or stores. A switch, or an if
		whose branches hold more than one expression, has no readable form as
		one PHP expression, so the statement moves into the branches:
		`return switch (size) { case 1: "one"; case _: "many"; }` becomes an if
		and an else that each return. Every other value is lowered in place.
		`lower` takes a value and the code its statement comes from.
	**/
	function lowerChosenValue(value:TypedExpr, source:TypedExpr, lower:(TypedExpr, TypedExpr) -> Array<PhpStmt>):Array<PhpStmt> {
		if (!needsStatements(value)) {
			return lower(value, source);
		}
		final lowerBranch = (branch:TypedExpr) -> lowerChosenValue(singleExpression(branch), singleExpression(branch), lower);
		return switch (value.expr) {
			case TMeta(_, inner) | TParenthesis(inner): lowerChosenValue(inner, inner, lower);
			case TBlock(expressions):
				inScope(() -> {
					final statements:Array<PhpStmt> = [];
					for (child in expressions.slice(0, expressions.length - 1)) {
						for (statement in lowerStatementList(child, false)) {
							statements.push(statement);
						}
						learnFromLeaving(child);
					}
					statements.concat(lowerBranch(expressions[expressions.length - 1]));
				});
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerIf(value, condition, () -> inScope(() -> lowerBranch(thenBranch)), () -> inScope(() -> lowerBranch(elseBranch)));
			case TSwitch(subject, cases, defaultBody): lowerSwitch(value, subject, cases, defaultBody, lowerBranch);
			case _: lowerStatementList(value, false);
		}
	}

	/** Whether lowerChosenValue must move a statement into the branches of its value. **/
	static function needsStatements(value:TypedExpr):Bool {
		return switch (value.expr) {
			case _ if (PhpFunctionShape.coalesce(value) != null || PhpFunctionShape.inlinedContains(value) != null): false;
			case TMeta(_, inner) | TParenthesis(inner) | TBlock([inner]): needsStatements(inner);
			case TSwitch(_, _, _) | TReturn(_) | TBreak | TContinue | TThrow(_): true;
			case TIf(_, thenBranch, elseBranch) if (elseBranch != null): needsStatements(thenBranch) || needsStatements(elseBranch);
			// A comprehension or a record literal is a block as well, but one expression in the source.
			case TBlock(statements): PhpHaxeTypes.classify(value.t)
					.match(HaxeInt | HaxeString | HaxeBool | HaxeNullableString) || (arrayDoc(value.t) != null
					&& statements.length > 0
					&& !PhpComprehensionShape.isComprehension(value)
					&& !isRecordClassConstruction(statements[statements.length - 1]));
			case _: false;
		}
	}

	/** Records every name in the method and the locals it assigns again (see methodNames and changedLocals). **/
	function collectLocals(expression:TypedExpr):Void {
		switch (expression.expr) {
			case TVar(variable, _) | TLocal(variable):
				methodNames.set(variable.name, true);
			case TFunction(functionData):
				for (argument in functionData.args) {
					methodNames.set(argument.v.name, true);
				}
			case TTry(_, catches):
				for (handler in catches) {
					methodNames.set(handler.v.name, true);
				}
			case TBlock(statements):
				for (index => statement in statements) {
					switch (withoutParentheses(statement).expr) {
						case TVar(variable, null): requireValueBeforeLeaving(variable, statements.slice(index + 1));
						case _:
					}
				}
			case _:
		}
		final changed = changedLocal(expression);
		if (changed != null) {
			changedLocals.set(changed.id, true);
		}
		final list = isPopCall(expression) ? PhpListSharing.changedList(expression) : null;
		if (list != null) {
			shortenedLists.set(list.id, true);
		}
		TypedExprTools.iter(expression, collectLocals);
	}

	/** A name for a local the compiler adds, which no other local of the method has. **/
	function compilerLocalName(wanted:String):String {
		var name = wanted;
		var suffix = 2;
		while (methodNames.exists(name) || phpSuperglobalNames.contains(name) || name == "this") {
			name = wanted + "_" + suffix++;
		}
		methodNames.set(name, true);
		return name;
	}

	/**
		The local that takes each result the method does not use. Static
		analysis of PHP takes a call whose result is dropped for a mistake
		when the method does nothing else, and nothing in the Haxe says which
		methods those are, so the PHP says that the result is not wanted.
	**/
	function unusedLocalName():String {
		final known = unusedLocal;
		final name = known == null ? compilerLocalName("unused") : known;
		unusedLocal = name;
		return name;
	}

	/** The local that an assignment, `+=` or `++` changes, or null for any other expression. **/
	static function changedLocal(expression:TypedExpr):Null<TVar> {
		return switch (expression.expr) {
			case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target):
				switch (withoutParentheses(target).expr) {
					case TLocal(variable): variable;
					case _: null;
				}
			case _: null;
		}
	}

	/** Whether `code` gives `variable` another value or changes its list. **/
	static function changes(code:TypedExpr, variable:TVar):Bool {
		final changed = changedLocal(code);
		final list = PhpListSharing.changedList(code);
		var found = (changed != null && changed.id == variable.id) || (list != null && list.id == variable.id);
		TypedExprTools.iter(code, child -> found = found || changes(child, variable));
		return found;
	}

	/** Whether `code` changes the list `variable` other than with `push`. **/
	static function changesElement(code:TypedExpr, variable:TVar):Bool {
		final list = PhpListSharing.changedList(code);
		var found = list != null && list.id == variable.id && !isPushCall(code) && PhpStandardLibrary.reorders(code) == null;
		TypedExprTools.iter(code, child -> found = found || changesElement(child, variable));
		return found;
	}

	static function isPushCall(code:TypedExpr):Bool {
		return switch (code.expr) {
			case TCall({expr: TField(_, FInstance(_, _, fieldRef))}, _): fieldRef.get().name == "push";
			case _: false;
		}
	}

	static function countReads(code:TypedExpr, variable:TVar):Int {
		var count = switch (code.expr) {
			case TLocal(read) if (read.id == variable.id): 1;
			case _: 0;
		};
		TypedExprTools.iter(code, child -> count += countReads(child, variable));
		return count;
	}

	static function withoutParentheses(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): withoutParentheses(inner);
			case _: expression;
		}
	}

	static inline final CHANGE_AS_VALUE = "reflaxe.php supports ++ and -- inside a larger expression only where they always run, once, on a local that the rest of the statement does not use; write the change as a statement of its own, such as count++;";

	/**
		Lowers the statement of `value`, writing each `count++` inside the
		value as a statement of its own: before it for `++count`, after it for
		`count++`. `target` is the local the statement assigns, if any, and
		`last` says that no code of the method runs after the statement.

		PHP does have `$count++`, but it turns an Int past the largest one
		into a float, and PHP reads a plain variable on the left of an
		operator after it has evaluated the right side. As a statement of its
		own the change has neither problem. Moving it is invisible because it
		always runs, exactly once, and nothing else in the statement can read
		the local: not the rest of the expression (checked here), and not a
		function it calls, which cannot see the locals of its caller.
	**/
	function inHaxeOrder(value:TypedExpr, lower:Void->Array<PhpStmt>, ?target:TypedExpr, last:Bool = false):Array<PhpStmt> {
		final ordered = orderChanges(value, lower, false, target);
		return ordered.before.concat(ordered.value).concat(last ? [] : ordered.after);
	}

	/**
		The changes inside `value` as statements, and what `lower` makes of it
		(see inHaxeOrder). With `allBefore`, for a condition, code follows that
		may read the local, so `count++` also changes it before, and its old
		value is kept in a local of its own.
	**/
	function orderChanges<T>(value:TypedExpr, lower:Void->T, allBefore:Bool, ?target:TypedExpr):{before:Array<PhpStmt>, value:T, after:Array<PhpStmt>} {
		final before:Array<PhpStmt> = [];
		final after:Array<PhpStmt> = [];
		final values:Map<Int, PhpExpr> = [];
		visitChanges(value, true, (change, variable, operation, postfix, always) -> {
			if (!always || countReads(value, variable) + (target == null ? 0 : countReads(target, variable)) != 1) {
				Context.error(CHANGE_AS_VALUE, change.pos);
			}
			final local:TypedExpr = {expr: TLocal(variable), pos: change.pos, t: variable.t};
			final statement = lowerAssignment(change, local, changedByOne(change, operation, local), false);
			if (postfix && allBefore) {
				final name = compilerLocalName("previous_" + variable.name);
				before.push(mapped(PhpLocal(name, PhpVar(variable.name)), change, "previous-value"));
				values.set(variable.id, PhpVar(name));
			} else {
				values.set(variable.id, PhpVar(variable.name));
			}
			(postfix && !allBefore ? after : before).push(statement);
		});
		final enclosing = changeValues;
		changeValues = values;
		final lowered = lower();
		changeValues = enclosing;
		return {before: before, value: lowered, after: after};
	}

	/** Refuses `++` and `--` in the head of a for loop. **/
	static function rejectChangedValues(value:TypedExpr):Void {
		visitChanges(value, true,
			(change, _, _, _,
					_) ->
					Context.error("reflaxe.php does not support ++ and -- in the head of a for loop; give the value to a local before the loop, such as final last = count++; for (index in 0...last)",
					change.pos));
	}

	/** Visits each `++` and `--` of a local in a value. `always` is false where only some runs of the value reach it, or where it runs more than once. **/
	static function visitChanges(value:TypedExpr, always:Bool, visit:(TypedExpr, TVar, Unop, Bool, Bool) -> Void):Void {
		final sometimes = (child:TypedExpr) -> visitChanges(child, false, visit);
		switch (value.expr) {
			case TUnop(operation = OpIncrement | OpDecrement, postfix, target):
				final variable = changedLocal(value);
				if (variable == null) {
					visitChanges(target, always, visit);
				} else if (variable.name != PhpForLoopShape.HAXE_LOCAL) {
					visit(value, variable, operation, postfix, always);
				}
			case TBinop(OpBoolAnd | OpBoolOr, left, right):
				visitChanges(left, always, visit);
				sometimes(right);
			case TIf(condition, thenBranch, elseBranch):
				visitChanges(condition, always, visit);
				sometimes(thenBranch);
				if (elseBranch != null) {
					sometimes(elseBranch);
				}
			case TSwitch(_, _, _) | TWhile(_, _, _):
				TypedExprTools.iter(value, sometimes);
			// A closure's body holds statements of its own, and lowerStringClosure
			// refuses one that captures a local that changes.
			case TFunction(_):
			case _:
				TypedExprTools.iter(value, child -> visitChanges(child, always, visit));
		}
	}

	/** `target + 1` or `target - 1`, the new value of `target++` or `target--`. **/
	static function changedByOne(change:TypedExpr, operation:Unop, target:TypedExpr):TypedExpr {
		final one:TypedExpr = {expr: TConst(TInt(1)), pos: change.pos, t: target.t};
		return {expr: TBinop(operation == OpIncrement ? OpAdd : OpSub, target, one), pos: change.pos, t: target.t};
	}

	/**
		`total += step` as `total = total + step`, with Haxe's 32-bit result.
		The target is a local or an array element with a constant index, so
		naming it twice evaluates nothing twice. Text is joined with PHP's `.=`.
	**/
	function lowerCompoundAssignment(expression:TypedExpr, source:TypedExpr, operation:Binop, target:TypedExpr, value:TypedExpr,
			allowDirectArrayMutation:Bool):PhpStmt {
		final targetType = PhpHaxeTypes.classify(target.t);
		return switch [withoutParentheses(target).expr, operation] {
			case [TLocal(variable), OpAdd] if (targetType == HaxeString):
				PhpSemanticCapabilities.requireAdmitted(LocalAssignment);
				mapped(PhpAppendText(PhpVar(variable.name), lowerTextOperand(source, value)), source, "append-string");
			case [
				TLocal(_) | TArray(_, _),
				OpAdd | OpSub | OpMult | OpMod | OpAnd | OpOr | OpXor | OpShl | OpShr | OpUShr
			] if (targetType == HaxeInt):
				lowerAssignment(source, target, {expr: TBinop(operation, target, value), pos: expression.pos, t: target.t}, allowDirectArrayMutation);
			case _:
				Context.error("reflaxe.php supports compound assignment only as +=, -=, *=, %=, &=, |=, ^=, <<=, >>= and >>>= on an Int local or a proven Array<Int> index, and as += on a String local",
					expression.pos);
				PhpReturnVoid;
		}
	}

	/**
		`var size:Int;`, which gets its value later. PHP has no declaration to
		write. Haxe refuses code that may read the local before it has a value,
		except after a do-while loop that is left early, which
		`requireValueBeforeLeaving` refuses. So the PHP variable is always
		assigned first.
	**/
	function lowerLocalWithoutValue(expression:TypedExpr, variable:TVar):Array<PhpStmt> {
		PhpSemanticCapabilities.requireAdmitted(LocalAssignedLater);
		reserveMethodLocalName(variable.name, expression);
		// For a closure, Haxe only warns that the local might have no value yet.
		changedLocals.set(variable.id, true);
		if (!PhpHaxeTypes.classify(variable.t).match(HaxeInt | HaxeString | HaxeBool) && arrayDoc(variable.t) == null) {
			Context.error("reflaxe.php supports a local without a value only as an Int, String, Bool, list or record; give "
				+ variable.name
				+ " its value where it is declared",
				expression.pos);
		}
		return [];
	}

	/**
		Refuses a `break` or `continue` of a do-while loop that is reached
		before `variable` surely has a value. Haxe takes every local for
		assigned from there on, so code after the loop, or its condition, could
		read null in Haxe and, in PHP, no value or that of an earlier pass.
		`code` is the rest of the block that declares the local.
	**/
	static function requireValueBeforeLeaving(variable:TVar, code:Array<TypedExpr>):Void {
		var assigned = false;
		for (statement in code) {
			assigned = assigns(statement, variable, assigned, false);
		}
	}

	/**
		Whether `variable` surely has a value after `code`. `inDoWhile` is true
		when a `break` here leaves a do-while loop in the local's scope. The
		right side of `&&` and `||` needs no case of its own, because no
		assignment to a local of the author compiles there.
	**/
	static function assigns(code:TypedExpr, variable:TVar, assigned:Bool, inDoWhile:Bool):Bool {
		if (assigned) {
			return true;
		}
		final next = (child:TypedExpr) -> assigns(child, variable, assigned, inDoWhile);
		switch (code.expr) {
			case TBreak | TContinue:
				if (inDoWhile) {
					Context.error("reflaxe.php cannot leave a pass of a do-while loop here, because "
						+ variable.name
						+ " may have no value yet; give it one where it is declared",
						code.pos);
				}
				return true;
			case TIf(condition, whenTrue, whenFalse):
				assigned = next(condition);
				final first = next(whenTrue);
				final second = whenFalse == null ? assigned : next(whenFalse);
				return first && second;
			case TSwitch(subject, cases, fallback):
				assigned = next(subject);
				var all = fallback == null ? assigned || isExhaustive(subject) : next(fallback);
				for (branch in cases) {
					all = next(branch.expr) && all;
				}
				return all;
			case TTry(body, catches):
				var all = next(body);
				for (handler in catches) {
					all = next(handler.expr) && all;
				}
				return all;
			case TWhile(condition, body, true):
				assigned = next(condition);
				assigns(body, variable, assigned, false);
				return assigned;
			case TWhile(condition, body, false):
				assigned = assigns(body, variable, assigned, true);
				return next(condition);
			case TFunction(_):
				// A closure cannot read a local that gets its value later.
				return assigned;
			case _:
				TypedExprTools.iter(code, child -> assigned = next(child));
				final changed = changedLocal(code);
				return assigned || (changed != null && changed.id == variable.id) || code.expr.match(TReturn(_) | TThrow(_));
		}
	}

	function lowerLocal(expression:TypedExpr, variable:TVar, initialValue:TypedExpr):Array<PhpStmt> {
		return switch (PhpHaxeTypes.classify(variable.t)) {
			case HaxeInt:
				PhpSemanticCapabilities.requireAdmitted(InitializedIntLocal);
				[
					mapped(PhpLocal(variable.name, lowerIntValue(initialValue)), expression, "local-int")
				];
			case HaxeBool:
				PhpSemanticCapabilities.requireAdmitted(InitializedBoolLocal);
				[
					mapped(PhpLocal(variable.name, lowerBoolValue(initialValue)), expression, "local-bool")
				];
			case HaxeString:
				PhpSemanticCapabilities.requireAdmitted(InitializedStringLocal);
				[
					mapped(PhpLocal(variable.name, lowerStringValue(initialValue)), expression, "local-string")
				];
			case HaxeNullableString:
				PhpSemanticCapabilities.requireAdmitted(InitializedNullableStringLocal);
				[
					mapped(PhpLocal(variable.name, lowerNullableStringValue(initialValue)), expression, "local-nullable-string")
				];
			case HaxeIntArray | HaxeStringArray | HaxeOtherType if (arrayDoc(variable.t) != null):
				final list = PhpHaxeTypes.listElement(variable.t) != null;
				PhpSemanticCapabilities.requireAdmitted(list ? ListLocal : RecordLocal);
				final kind = !list ? "local-record" : PhpHaxeTypes.classify(variable.t) == HaxeIntArray ? "local-int-array" : "local-list";
					[
						mapped(PhpLocal(variable.name, lowerValueAs(initialValue, variable.t)), expression, kind)
					];
			case HaxeVoid | HaxeIntArray | HaxeStringArray | HaxeOtherType:
				if (isPopCall(initialValue)) {
					Context.error("reflaxe.php Array<Int>.pop return values are not yet admitted", initialValue.pos);
					[];
				} else if (PhpStringClosureShape.isType(variable.t)) {
					PhpSemanticCapabilities.requireAdmitted(InitializedStringClosureLocal);
					[
						mapped(PhpLocal(variable.name, lowerStringClosure(initialValue)), expression, "local-string-closure")
					];
				} else if (PhpStringClosureShape.isFunctionType(variable.t)) {
					Context.error("reflaxe.php supports only required unary String closures with read-only String captures", expression.pos);
					[];
				} else if (isRecordType(variable.t)) {
					final reason = switch (PhpHaxeTypes.record(variable.t)) {
						case RejectedRecord(why, _): why;
						case NotRecord | Record(_): "its type is not a record";
					}
					Context.error("reflaxe.php cannot keep a record in " + variable.name + ": " + recordAdvice(reason), expression.pos);
					[];
				} else if (standard.parsedInt(initialValue) != null) {
					Context.error(MAYBE_NO_NUMBER, expression.pos);
					[];
				} else if (ownedClass(variable.t) == null) {
					Context.error("reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program",
						expression.pos);
					[];
				} else {
					PhpSemanticCapabilities.requireAdmitted(InitializedObjectLocal);
					[
						mapped(PhpLocal(variable.name, lowerObjectValue(initialValue)), expression, "local-object")
					];
				}
		}
	}

	/**
		PHP variable names that always refer to request-wide state.

		Assigning to `$_SERVER` inside a function replaces the superglobal for the
		whole request, and a parameter with one of these names is a PHP compile
		error, so a Haxe local or parameter must not take one of these names.
	**/
	static final phpSuperglobalNames = [
		"GLOBALS",
		"_COOKIE",
		"_ENV",
		"_FILES",
		"_GET",
		"_POST",
		"_REQUEST",
		"_SERVER",
		"_SESSION"
	];

	/**
		Checks that a Haxe local or parameter name can be the PHP variable of
		the same name. Besides the superglobals, PHP reserves `$this`: it
		refuses it as a parameter or closure parameter and refuses to assign
		it. Parsed Haxe source cannot use `this` as a name, but a macro can
		build a parameter or local named `this`, and Haxe accepts it.
	**/
	static function requirePhpVariableName(name:String, position:Position):Void {
		if (phpSuperglobalNames.contains(name)) {
			Context.error("reflaxe.php cannot use " + name + " as a local or parameter name because PHP reserves $" + name + " as a superglobal", position);
		}
		if (name == "this") {
			Context.error("reflaxe.php cannot use this as a local or parameter name because PHP reserves $this for the current object", position);
		}
	}

	/**
		An Int value, or an if or switch that gives one in each branch. As an
		argument of Std.string such a conditional is not itself typed Int.
	**/
	static function isIntValue(expression:TypedExpr):Bool {
		return isExactIntValue(expression) || switch (expression.expr) {
			case TIf(_, thenBranch, elseBranch) if (elseBranch != null): isIntValue(thenBranch) && isIntValue(elseBranch);
			case TSwitch(_, cases, defaultBody): cases.foreach(branch -> isIntValue(branch.expr)) && (defaultBody == null || isIntValue(defaultBody));
			case TBlock(expressions) if (expressions.length > 0): isIntValue(expressions[expressions.length - 1]);
			case TParenthesis(inner) | TMeta(_, inner): isIntValue(inner);
			case _: false;
		}}

	function reserveMethodLocalName(name:String, expression:TypedExpr):Void {
		requirePhpVariableName(name, expression.pos);
		if (methodLocalNames.exists(name)) {
			Context.error("reflaxe.php requires unique method-local PHP names across Haxe lexical scopes: another "
				+ name
				+ " is still in use here, so rename one of them",
				expression.pos);
		}
		methodLocalNames.set(name, true);
	}

	static inline final ONLY_INT_ELEMENTS = "reflaxe.php changes the elements of a list only when it is an Array<Int>; a list of String or records only grows, with push";

	/** Emits one straight-line pop and reduces the exact local array length used by later bounds checks. */
	function lowerIntArrayPop(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>, allowDirectArrayMutation:Bool):PhpStmt {
		if (!allowDirectArrayMutation) {
			Context.error("reflaxe.php Array<Int>.pop is admitted only as a direct straight-line statement, not in a branch or a loop", call.pos);
		}
		if (arguments.length != 0) {
			Context.error("reflaxe.php Array<Int>.pop does not accept arguments", call.pos);
		}
		final receiver = switch (target.expr) {
			case TField(value, _): value;
			case _:
				Context.error(ONLY_INT_ELEMENTS, call.pos);
				return PhpReturnVoid;
		}
		return switch (receiver.expr) {
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeIntArray):
				final length = intArrayLengths.get(variable.id);
				if (length == null || length <= 0) {
					Context.error("reflaxe.php Array<Int>.pop requires a compiler-proven non-empty Array<Int> local", call.pos);
				}
				intArrayLengths.set(variable.id, length == null ? 0 : length - 1);
				PhpSemanticCapabilities.requireAdmitted(IntArrayPopDiscarded);
				mapped(PhpExprStmt(PhpFunctionCall("\\array_pop", [PhpVar(variable.name)])), call, "int-array-pop");
			case _:
				Context.error(ONLY_INT_ELEMENTS, call.pos);
				PhpReturnVoid;
		}
	}

	/**
		`list.push(value)` as `$list[] = value`. PhpListSharing has made sure
		that the list has no other name. One push may run many times or not at
		all, so only a push that surely runs, once, adds to the known length.
	**/
	function lowerPush(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>, runsOnce:Bool):PhpStmt {
		final list = PhpListSharing.changedList(call);
		final element = list == null || arrayDoc(list.t) == null ? null : PhpHaxeTypes.listElement(list.t);
		if (list == null || element == null || arguments.length != 1) {
			Context.error("reflaxe.php supports push only on a list of String, Int or records in a local of the method", call.pos);
			return PhpReturnVoid;
		}
		final ofInts = PhpHaxeTypes.classify(list.t) == HaxeIntArray;
		PhpSemanticCapabilities.requireAdmitted(ofInts ? IntArrayPushDiscarded : ListLocal);
		final value = lowerValueAs(arguments[0], element);
		final length = intArrayLengths.get(list.id);
		if (runsOnce && length != null) {
			intArrayLengths.set(list.id, length + 1);
		}
		return mapped(PhpAssign(PhpArrayAppend(PhpVar(list.name)), value), call, ofInts ? "int-array-push" : "list-push");
	}

	function lowerHaxeExceptionTry(expression:TypedExpr, tryExpression:TypedExpr, catches:Array<{v:TVar, expr:TypedExpr}>):Array<PhpStmt> {
		if (methodTryCount != 0) {
			Context.error("reflaxe.php supports only one non-nested haxe.Exception try/catch per method", expression.pos);
		}
		if (catches.length != 1 || !isHaxeExceptionType(catches[0].v.t)) {
			Context.error("reflaxe.php supports exactly one haxe.Exception catch", expression.pos);
			return [];
		}
		methodTryCount++;
		reserveMethodLocalName(catches[0].v.name, catches[0].expr);
		final throwStatement = switch (tryExpression.expr) {
			case TBlock([throwExpression]):
				switch (throwExpression.expr) {
					case TThrow(value): lowerHaxeExceptionThrow(throwExpression, value);
					case _:
						Context.error("reflaxe.php exception try blocks require one immediate haxe.Exception throw", tryExpression.pos);
						PhpReturnVoid;
				}
			case _:
				Context.error("reflaxe.php exception try blocks require one immediate haxe.Exception throw", tryExpression.pos);
				PhpReturnVoid;
		}
		PhpSemanticCapabilities.requireAdmitted(CatchHaxeException);
		return [
			mapped(PhpTryCatch([throwStatement], "\\RuntimeException", catches[0].v.name, lowerStatementList(catches[0].expr, false)), expression,
				"try-haxe-exception")
		];
	}

	function lowerHaxeExceptionThrow(expression:TypedExpr, value:TypedExpr):PhpStmt {
		return switch (value.expr) {
			case TNew(classRef, _, arguments) if (isHaxeExceptionClass(classRef.get()) && arguments.length == 1):
				PhpSemanticCapabilities.requireAdmitted(ThrowHaxeException);
				mappedSpan(PhpThrow(PhpNew("\\RuntimeException", [lowerStringValue(arguments[0])])), expression, value, "throw-haxe-exception");
			case _:
				Context.error("reflaxe.php supports throwing only a new haxe.Exception with one admitted String message", value.pos);
				PhpReturnVoid;
		}
	}

	/** How many elements an Array<Int> value surely has, or null when that is not known. **/
	function surelyHolds(value:TypedExpr):Null<Int> {
		return switch (withoutParentheses(value).expr) {
			case TArrayDecl(values): values.length;
			case TLocal(variable): intArrayLengths.get(variable.id);
			case TCall(target = {expr: TField(list, _)}, _) if (PhpListSharing.isCopy(target)): surelyHolds(list);
			case _: null;
		}
	}

	/** Emits one direct scalar or indexed assignment without widening the tracked Array ownership boundary. */
	function lowerAssignment(assignment:TypedExpr, target:TypedExpr, value:TypedExpr, allowDirectArrayMutation:Bool):PhpStmt {
		return switch (withoutParentheses(target).expr) {
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeInt):
				PhpSemanticCapabilities.requireAdmitted(IntAssignment);
				mapped(PhpAssign(PhpVar(variable.name), lowerIntValue(value)), assignment, "assign-int");
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeString):
				PhpSemanticCapabilities.requireAdmitted(LocalAssignment);
				mapped(PhpAssign(PhpVar(variable.name), lowerStringValue(value)), assignment, "assign-string");
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeBool):
				PhpSemanticCapabilities.requireAdmitted(LocalAssignment);
				mapped(PhpAssign(PhpVar(variable.name), lowerBoolValue(value)), assignment, "assign-bool");
			case TLocal(variable) if (arrayDoc(variable.t) != null):
				PhpSemanticCapabilities.requireAdmitted(PhpHaxeTypes.listElement(variable.t) == null ? RecordLocal : ListLocal);
				mapped(PhpAssign(PhpVar(variable.name), lowerValueAs(value, variable.t)), assignment, "assign-array");
			case TArray(base, index):
				if (PhpHaxeTypes.classify(base.t) != HaxeIntArray) {
					Context.error(ONLY_INT_ELEMENTS, assignment.pos);
				}
				if (!allowDirectArrayMutation) {
					Context.error("reflaxe.php Array<Int> indexed assignment is admitted only as a direct straight-line statement, not in a branch or a loop",
						assignment.pos);
				}
				mapped(PhpAssign(lowerProvenIntArrayIndex(assignment, base, index, ProvenIntArrayWrite), lowerIntValue(value)), assignment,
					"assign-int-array-index");
			case _:
				Context.error("reflaxe.php supports assignment only to Int, String, Bool, list, and record locals or proven Array<Int> indices",
					assignment.pos);
				PhpReturnVoid;
		}
	}

	function lowerCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpStmt {
		final reordered = PhpStandardLibrary.reorders(call);
		if (reordered != null) {
			return lowerReorder(call, reordered.name, reordered.list, reordered.arguments);
		}
		return switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)) if (classRef.get().module == "Sys" && fieldRef.get().name == "println" && arguments.length == 1):
				PhpSemanticCapabilities.requireAdmitted(SysPrintlnString);
				// Haxe takes a value of any type here, so the argument's own type decides.
				final value = isIntValue(arguments[0]) ? lowerTextOperand(call, arguments[0]) : lowerStringValue(arguments[0]);
				// Haxe's Sys.println ends every line with "\n" on every target. PHP_EOL is
				// "\r\n" on Windows, so it would change the program's output there.
				mapped(PhpEcho(PhpBinop(".", value, PhpString("\n"))), call, "sys-println");
			case TField(_, FStatic(classRef, fieldRef)) if (hasNativeGlobalAnnotation(fieldRef.get())):
				final nativeName = nativeGlobalName(classRef.get(), fieldRef.get());
				if (nativeName == null) {
					unsupportedCall(call);
				} else {
					mapped(PhpExprStmt(PhpFunctionCall(nativeName, lowerNativeGlobalArguments(fieldRef.get(), arguments))), call, "native-global-call");
				}
			case _:
				final lowered = lowerApplicationCall(target, arguments);
				if (lowered == null) {
					unsupportedCall(call);
				} else {
					PhpSemanticCapabilities.requireAdmitted(ApplicationCallStatement);
					final statement = PhpHaxeTypes.classify(call.t) == HaxeVoid ? PhpExprStmt(lowered) : PhpLocal(unusedLocalName(), lowered);
					mapped(statement, call, "application-call");
				}
		}
	}

	/**
		`names.reverse()`, `names.sort(...)` and `ArraySort.sort(cards, ...)`,
		which change the list itself. PhpListSharing has made sure that the
		list has no other name.

		Haxe does not say in which order `sort` leaves elements that compare
		as equal, and its interpreter does change their order. So it compiles
		only where nobody can tell them apart: when the elements themselves
		are compared, as texts or numbers. ArraySort keeps their order, as
		PHP's `usort` does from PHP 8.0 on; for PHP 7.4 a function of the
		runtime does it.
	**/
	function lowerReorder(call:TypedExpr, name:String, value:TypedExpr, arguments:Array<TypedExpr>):PhpStmt {
		final list = PhpListSharing.changedList(call);
		final element = list == null || arrayDoc(list.t) == null ? null : PhpHaxeTypes.listElement(list.t);
		if (list == null || element == null) {
			Context.error("reflaxe.php supports "
				+ name
				+ " only on a list of String, Int or records in a local of the method, such as final own = names.copy();",
				call.pos);
			return PhpReturnVoid;
		}
		PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
		if (name == "Array.reverse") {
			return mapped(PhpAssign(PhpVar(list.name), PhpFunctionCall("\\array_reverse", [PhpVar(list.name)])), call, "list-reverse");
		}
		final literal = switch (withoutParentheses(arguments[0]).expr) {
			case TFunction(literal) if (literal.args.length == 2): literal;
			case _: null;
		}
		final result = literal == null ? null : PhpFunctionShape.result(literal.expr);
		final order = literal == null
			|| result == null
			|| runsProgramCode(result) ? null : PhpSortOrder.analyze(literal.args[0].v, literal.args[1].v, result);
		if (literal == null || result == null || order == null) {
			Context.error("reflaxe.php sorts only with a function literal that compares the same value of both elements, calls no method of the program, and gives 0 when they are equal, such as (a, b) -> a.count - b.count, or (a, b) -> a < b ? -1 : a > b ? 1 : 0",
				arguments[0].pos);
			return PhpReturnVoid;
		}
		final isText = PhpHaxeTypes.classify(element) == HaxeString;
		final ofElements = isText || PhpHaxeTypes.classify(element) == HaxeInt;
		if (order.length > 0 && order[0].value == "#" && ofElements) {
			final sorted = PhpFunctionCall(order[0].descending ? "\\rsort" : "\\sort", [PhpVar(list.name)].concat(isText ? [PhpConst("SORT_STRING")] : []));
			return mapped(PhpExprStmt(sorted), call, "list-sort");
		}
		final compare = lowerComparison(literal.args.map(argument -> argument.v), result);
		if (ofElements && order.exists(key -> key.value == "#")) {
			return mapped(PhpExprStmt(PhpFunctionCall("\\usort", [PhpVar(list.name), compare])), call, "list-sort");
		}
		if (name == "Array.sort") {
			Context.error("reflaxe.php cannot sort here with Array.sort, because Haxe leaves elements that compare as equal in no certain order; write haxe.ds.ArraySort.sort("
				+ list.name
				+ ", ...), which keeps them in the order they had",
				call.pos);
		}
		return mapped(PhpAssign(PhpVar(list.name), libraryCall(Sort, [PhpVar(list.name), compare], call.pos)), call, "list-sort");
	}

	/** The comparison of a sort as a PHP closure. **/
	function lowerComparison(elements:Array<TVar>, result:TypedExpr):PhpExpr {
		final parameters = [
			for (element in elements) {
				requirePhpVariableName(element.name, result.pos);
				final type = nativeElementType(element.t);
				PhpParameter.named(PhpIdentifier.named(element.name), type == null ? PhpArrayType : type);
			}
		];
		final captures = PhpComprehensionShape.capturesOf(result, elements);
		if (captures == null || captures.exists(capture -> elements.exists(element -> element.name == capture.name))) {
			Context.error("reflaxe.php cannot read these locals in a comparison; give the value to a final local with a name of its own", result.pos);
			return PhpNull;
		}
		return PhpClosure(parameters, captures.map(variable -> new PhpClosureCapture(PhpIdentifier.named(variable.name))),
			[PhpReturn(lowerDifference(result))], true, PhpIntType);
	}

	/** `a.count - b.count` in a comparison, where only its sign counts, as PHP's `<=>`. **/
	function lowerDifference(result:TypedExpr):PhpExpr {
		return switch (result.expr) {
			case TMeta(_, inner) | TParenthesis(inner) | TBlock([inner]): lowerDifference(inner);
			case TBinop(OpSub, left, right): PhpBinop("<=>", lowerIntValue(left), lowerIntValue(right));
			case TIf(condition, thenBranch,
				elseBranch) if (elseBranch != null): PhpTernary(lowerCondition(condition).expression, lowerDifference(thenBranch), lowerDifference(elseBranch));
			case _: lowerIntValue(result);
		}
	}

	/** A call of a function of the library runtime. **/
	function libraryCall(name:PhpLibraryFunction, arguments:Array<PhpExpr>, position:Position):PhpExpr {
		if (memberLibraryRuntimeUse == null) {
			memberLibraryRuntimeUse = position;
		}
		if (!memberLibraryFunctions.contains(name)) {
			memberLibraryFunctions.push(name);
		}
		return PhpStaticCall(runtimeClass(PhpRuntimeLibrary.LIBRARY_CLASS), name, arguments);
	}

	/**
		Whether evaluating a value runs code of the program, or PHP code that
		the program names, which may print or call further code. The functions
		of Haxe's standard library only give a value.
	**/
	function runsProgramCode(value:TypedExpr):Bool {
		var runs = switch (value.expr) {
			case TNew(_, _, _): true;
			case TCall({expr: TField(_, FStatic(classRef, _) | FInstance(classRef, _, _))}, _): final owner = classRef.get(); sources.owns(owner.pos) || !(owner.pack.length == 0
					&& ["String", "StringTools", "Array", "Std", "Math"].contains(owner.name));
			case TCall({expr: TFunction(_)}, _): false;
			case TCall(_, _): true;
			case _: false;
		}
		TypedExprTools.iter(value, child -> runs = runs || runsProgramCode(child));
		return runs;
	}

	/**
		A call of a source-owned method, static or on an object, or null for
		any other target. Its result can be used as a value or not used at all.
		Each argument is lowered by the type its parameter declares.
	**/
	function lowerApplicationCall(target:TypedExpr, arguments:Array<TypedExpr>):Null<PhpExpr> {
		return switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)) if (sources.owns(classRef.get().pos)):
				PhpStaticCall(staticTarget(classRef.get()), memberName(fieldRef.get()), lowerArguments(classRef.get(), fieldRef.get(), true, arguments));
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (sources.owns(classRef.get().pos)):
				PhpSemanticCapabilities.requireAdmitted(SourceOwnedInstanceCall);
				PhpMethodCall(lowerObjectValue(receiver), memberName(fieldRef.get()), lowerArguments(classRef.get(), fieldRef.get(), false, arguments));
			case _: null;
		}
	}

	/**
		The arguments of a call to a source-owned method, each lowered by the
		type its parameter declares (see lowerParameters), so a null or coerced
		value is rejected as in any other position of that type.
	**/
	function lowerArguments(classType:ClassType, field:ClassField, isStatic:Bool, given:Array<TypedExpr>):Array<PhpExpr> {
		final arguments = suppliedArguments(classType, field, isStatic, given);
		final parameters = switch (TypeTools.follow(field.type)) {
			case TFun(declared, _): declared;
			case _: [];
		};
		return [
			for (index => argument in arguments) {
				final type = index < parameters.length ? parameters[index].t : null;
				if (type == null) {
					unreachableArgument(argument.pos);
				} else {
					lowerValueAs(argument, type);
				}
			}
		];
	}

	/** A value where the code asks for one of `type`: an argument, a returned value, a local's value or an element of a list. **/
	function lowerValueAs(value:TypedExpr, type:Type):PhpExpr {
		return switch (PhpHaxeTypes.classify(type)) {
			case HaxeString: lowerStringValue(value);
			case HaxeNullableString: lowerNullableStringValue(value);
			case HaxeInt: lowerIntValue(value);
			case HaxeBool: lowerBoolValue(value);
			case HaxeIntArray | HaxeStringArray: lowerListValue(value, type);
			case HaxeOtherType if (PhpHaxeTypes.listElement(type) != null): lowerListValue(value, type);
			case HaxeOtherType: lowerRecordValue(value, type);
			case HaxeVoid: unreachableArgument(value.pos);
		}
	}

	/** The fields of a record type that checkSignatures has accepted for a parameter, or for the items of a list parameter. **/
	static function recordFields(type:Null<Type>, position:Position):Array<PhpRecordField> {
		return switch (type == null ? NotRecord : PhpHaxeTypes.record(type)) {
			case Record(fields): fields;
			case RejectedRecord(_, _) | NotRecord:
				unreachableArgument(position);
				[];
		}
	}

	/** checkSignatures refuses such a parameter before any call is lowered. **/
	static function unreachableArgument(position:Position):PhpExpr {
		Context.error("reflaxe.php internal error: a call passes a parameter whose type was not checked", position);
		return PhpNull;
	}

	/**
		The return type an extern method declares, before any type parameter
		is bound at a call: `function make<T>(value:String):T` declares `T`,
		even when a call binds `T` to String.
	**/
	static function declaredReturnType(field:ClassField):Null<Type> {
		return switch (TypeTools.follow(field.type)) {
			case TFun(_, result): result;
			case _: null;
		}
	}

	/**
		The arguments of a native global call, each lowered as the type the
		extern declares for its parameter: an admitted String expression for a
		`String` parameter, and an admitted Int expression for an `Int`
		parameter, which PHP receives as an int. Every other parameter type is
		refused, so a native function never receives a value whose PHP shape
		reflaxe.php does not define.
	**/
	function lowerNativeGlobalArguments(field:ClassField, arguments:Array<TypedExpr>):Array<PhpExpr> {
		final parameters = switch (TypeTools.follow(field.type)) {
			case TFun(declared, _): declared;
			case _: [];
		}
		return [
			for (index => argument in arguments) {
				final declared = index < parameters.length ? parameters[index].t : argument.t;
				switch (PhpHaxeTypes.classify(declared)) {
					case HaxeString:
						lowerStringValue(argument);
					case HaxeInt:
						PhpSemanticCapabilities.requireAdmitted(NativeGlobalIntArgument);
						lowerIntValue(argument);
					case _:
						Context.error("reflaxe.php native global arguments must be declared String or Int, not " + TypeTools.toString(declared), argument.pos);
						PhpString("");
				}
			}
		];
	}

	/**
		Whether a call names a comment marker: a public static extern method
		with `@:phpComment` whose signature is `(comment:String, value:String):String`.
		The generated PHP prints the comment as a block comment on its own
		line and the value on the next line, with nothing else on either
		line, as gettext extraction tools need for a `translators:` comment.
	**/
	static function isCommentMarker(classType:ClassType, field:ClassField):Bool {
		if (!field.meta.has(":phpComment")) {
			return false;
		}
		final shape = switch (TypeTools.follow(field.type)) {
			case TFun([comment, value], result): PhpHaxeTypes.classify(comment.t) == HaxeString && PhpHaxeTypes.classify(value.t) == HaxeString && PhpHaxeTypes.isStringOrTypedefOfString(result);
			case _: false;
		}
		if (!classType.isExtern || !field.isPublic || !shape) {
			Context.error("reflaxe.php @:phpComment is allowed only on a public static extern method (comment:String, value:String):String", field.pos);
		}
		return true;
	}

	/** The comment of a comment marker call: one literal line that cannot end a PHP block comment. */
	static function commentText(comment:TypedExpr):String {
		final text = switch (comment.expr) {
			case TConst(TString(value)): value;
			case _: null;
		}
		if (text == null || text.length == 0 || text.indexOf("*/") != -1 || ~/[\x00-\x1f]/.match(text)) {
			Context.error("reflaxe.php comment marker takes one literal line of text that cannot end a PHP block comment", comment.pos);
			return "comment";
		}
		return text;
	}

	static function hasNativeGlobalAnnotation(field:ClassField):Bool {
		return field.meta.has(":phpGlobalFunction");
	}

	/** The PHP function a public static extern method names with `@:phpGlobalFunction`, or null when it has no such annotation. **/
	static function nativeGlobalName(classType:ClassType, field:ClassField):Null<String> {
		final matches = field.meta.get().filter(entry -> entry.name == ":phpGlobalFunction");
		if (matches.length == 0) {
			return null;
		}
		if (matches.length != 1) {
			Context.error("reflaxe.php native global functions require exactly one @:phpGlobalFunction annotation", field.pos);
		}
		final isMethod = switch (field.kind) {
			case FMethod(_): true;
			case FVar(_, _): false;
		};
		if (!classType.isExtern || !field.isPublic || !isMethod) {
			Context.error("reflaxe.php @:phpGlobalFunction is allowed only on public static extern methods", field.pos);
		}
		final entry = matches[0];
		if (entry.params.length != 1) {
			Context.error("reflaxe.php @:phpGlobalFunction requires one literal PHP function name", entry.pos);
		}
		final name = switch (entry.params[0].expr) {
			case EConst(CString(value, _)): value;
			case _:
				Context.error("reflaxe.php @:phpGlobalFunction requires one literal PHP function name", entry.params[0].pos);
				"";
		}
		try {
			PhpIdentifier.named(name);
		} catch (_:String) {
			Context.error("reflaxe.php @:phpGlobalFunction contains an invalid PHP function name", entry.params[0].pos);
		}
		return "\\" + name;
	}

	/**
		A value of type String. The type is checked first: `+` adds two Ints
		but joins texts, and where Haxe takes a value of any type, as in
		Sys.println, one branch of a conditional may be an Int and another text.
	**/
	function lowerStringValue(expression:TypedExpr):PhpExpr {
		if (isIntValue(expression)) {
			Context.error("reflaxe.php needs a String here, and this is an Int; write it as text, such as Std.string(count)", expression.pos);
		}
		final coalesced = PhpFunctionShape.coalesce(expression);
		if (coalesced != null) {
			return lowerCoalesce(coalesced, HaxeString, lowerStringValue);
		}
		final standardText = standard.text(expression);
		if (standardText != null) {
			PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
			return standardText;
		}
		return switch (expression.expr) {
			case TCall({expr: TField(_, FStatic(classRef, fieldRef))}, [comment, value]) if (isCommentMarker(classRef.get(), fieldRef.get())):
				PhpCommented(commentText(comment), lowerStringValue(value));
			case TConst(TString(value)):
				PhpSemanticCapabilities.requireAdmitted(StringLiteral);
				PhpSemanticCapabilities.requireAdmitted(Utf8StringLiteralRoundTrip);
				PhpString(value);
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeString):
				PhpSemanticCapabilities.requireAdmitted(InitializedStringLocal);
				localValue(variable);
			case TBinop(OpAdd, left, right) if (PhpHaxeTypes.classify(expression.t).match(HaxeString | HaxeNullableString)):
				PhpSemanticCapabilities.requireAdmitted(StringConcatenation);
				concatenation(lowerTextOperand(expression, left), lowerTextOperand(expression, right), isIntValue(right));
			case TSwitch(_, _, _) | TBlock(_): lowerSwitchValue(expression, lowerStringValue);
			case TCall(target, arguments):
				switch (target.expr) {
					case TField(receiver, FInstance(classRef, _, fieldRef))
						if (isHaxeExceptionClass(classRef.get()) && fieldRef.get().name == "get_message" && arguments.length == 0):
						lowerCaughtExceptionMessage(receiver);
					case TField(_, FStatic(classRef, fieldRef)) if (classRef.get().module == "Std" && fieldRef.get().name == "string"):
						lowerIntText(expression, arguments);
					case TField(receiver, FInstance(classRef, _, fieldRef)) if (isArrayClass(classRef.get()) && fieldRef.get().name == "join"):
						lowerStringArrayJoin(expression, receiver, arguments);
					case _: lowerApplicationStringCall(expression, target, arguments);
				}
			// `condition ? text : other`, or `if ... else ...` used as a value:
			// a PHP conditional expression, which like Haxe evaluates the
			// condition and then only the branch it selects. The printer
			// parenthesizes it inside a concatenation or another conditional,
			// so PHP 8, which rejects unparenthesized nested conditionals,
			// reads it the same way as PHP 7.4. Haxe types each branch as a
			// block; a block of one expression is that expression's value.
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, lowerStringValue);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isHaxeExceptionClass(classRef.get())
				&& fieldRef.get().name == "message"):
				lowerCaughtExceptionMessage(receiver);
			case TField(receiver, FInstance(classRef, _, fieldRef))
				if (PhpHaxeTypes.isRecordClass(classRef.get()) && PhpHaxeTypes.classify(expression.t) == HaxeString):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordString);
			case TField(receiver, FInstance(classRef, _, fieldRef))
				if (sources.owns(classRef.get().pos) && PhpHaxeTypes.classify(fieldRef.get().type) == HaxeString):
				PhpSemanticCapabilities.requireAdmitted(InstanceStringFieldRead);
				PhpObjectProperty(lowerObjectValue(receiver), memberName(fieldRef.get()));
			case TField(receiver, FAnon(fieldRef)) if (PhpHaxeTypes.classify(expression.t) == HaxeString):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordString);
			case TCast(_, null) if (isEnumToUnderlying(expression, HaxeString) != null):
				lowerEnumValue(isEnumToUnderlying(expression, HaxeString));
			case TMeta(_, inner) | TParenthesis(inner): lowerStringValue(inner);
			case TArray(list, index): lowerElement(expression, list, index, HaxeString);
			case _:
				Context.error("reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion"
					+ textAdvice(expression),
					expression.pos);
				PhpString("");
		}
	}

	/**
		`names[index]` where the code before it shows that the list has this
		element (see PhpProvenBounds). `type` is what the code asks for.

		For an index outside the list Haxe gives null, and PHP null and a
		warning. No String, Int or record of the program may be null, so any
		other read is an error; `names[index] ?? ""` says what counts then.
	**/
	function lowerElement(read:TypedExpr, list:TypedExpr, index:TypedExpr, type:PhpHaxeType):PhpExpr {
		if (!bounds.isInside(list, index)) {
			final other = switch (type) {
				case HaxeString: "\"\"";
				case HaxeInt: "0";
				case _: "none";
			}
			Context.error("reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? "
				+ other
				+
				", or check the length first, such as if (names.length > 0) ..., with a list and an index that the method does not assign again, such as final place = index; if (place >= 0 && place < names.length) ...",
				read.pos);
		}
		return elementRead(list, index);
	}

	function elementRead(list:TypedExpr, index:TypedExpr):PhpExpr {
		PhpSemanticCapabilities.requireAdmitted(ListElementRead);
		final base = lowerListValue(list, list.t);
		final back = bounds.fromEnd(list, index);
		// The list surely has this many elements, so the difference needs no 32-bit check.
		return PhpArrayRead(base, back == null ? lowerIntValue(index) : PhpBinop("-", PhpFunctionCall("\\count", [base]), PhpInt(back)));
	}

	/**
		`left ?? right`, as PHP's own `??`, which also asks whether a list has
		an element without a warning. `lower` lowers the right side to the type
		that the code asks for.
	**/
	function lowerCoalesce(value:PhpCoalesce, type:PhpHaxeType, lower:TypedExpr->PhpExpr):PhpExpr {
		PhpSemanticCapabilities.requireAdmitted(NullCoalescing);
		final left = value.left;
		final parsed = type == HaxeInt ? standard.parsedInt(left) : null;
		if (parsed != null) {
			return PhpNullCoalesce(parsed, lower(value.right));
		}
		// `a ?? b ?? c` is `(a ?? b) ?? c` in Haxe, which means the same as `a ?? (b ?? c)`.
		final chained = PhpFunctionShape.coalesce(left);
		if (chained != null) {
			return lowerCoalesce(chained, type, next -> lowerCoalesce({left: next, right: value.right}, type, lower));
		}
		switch (withoutParentheses(left).expr) {
			case TArray(list, index) if (arrayDoc(list.t) != null):
				// A static analyzer refuses ?? after an element that is surely there.
				return bounds.isInside(list, index) ? elementRead(list, index) : PhpNullCoalesce(elementRead(list, index), lower(value.right));
			case _ if (PhpHaxeTypes.classify(left.t) == HaxeNullableString):
				return PhpNullCoalesce(lowerNullableStringValue(left), lower(value.right));
			case _:
		}
		Context.error("reflaxe.php supports ?? only after a Null<String>, an element of a list, such as names[0] ?? \"\", or Std.parseInt(text), because no other value can be null",
			left.pos);
		return PhpNull;
	}

	/** `condition ? value : other` as a PHP conditional expression. **/
	function lowerConditional(condition:TypedExpr, thenBranch:TypedExpr, elseBranch:TypedExpr, lower:TypedExpr->PhpExpr):PhpExpr {
		PhpSemanticCapabilities.requireAdmitted(IfElse);
		final test = lowerCondition(condition).expression;
		return PhpTernary(test, knowing(condition, true, () -> lower(singleExpression(thenBranch))),
			knowing(condition, false, () -> lower(singleExpression(elseBranch))));
	}

	/**
		A switch inside a larger expression, such as an argument, as PHP
		conditional expressions. Its subject must be a local, a constant or a
		record's field, which each comparison may read again, and each case one
		expression. (A switch that a statement returns or stores has no such
		limits, see lowerChosenValue.)
	**/
	function lowerSwitchValue(expression:TypedExpr, lower:TypedExpr->PhpExpr):PhpExpr {
		return switch (expression.expr) {
			case TBlock([inner]): lower(inner);
			case TBlock([{expr: TVar(variable, subject)}, inner])
				if (variable.name == PhpForLoopShape.HAXE_LOCAL && subject != null && recordRead(subject) != null):
				// No expression gives the record's local another value.
				haxeLocals.set(variable.id, lowerSwitchedValue(subject));
				bounds.setSubject(variable, subject);
				lower(inner);
			case TSwitch(subject, cases, defaultBody):
				PhpSemanticCapabilities.requireAdmitted(SwitchStatement);
				final compared = lowerSwitchedValue(subject);
				final branches = cases.map(branch -> {
					test: lowerCaseTest(compared, branch.values),
					value: inScope(() -> {
						learnCase(subject, [branch], true);
						lower(singleExpression(branch.expr));
					})
				});
				var chain = defaultBody == null ? null : inScope(() -> {
					learnCase(subject, cases, false);
					lower(singleExpression(defaultBody));
				});
				branches.reverse();
				for (branch in branches) {
					chain = chain == null ? branch.value : PhpTernary(branch.test, branch.value, chain);
				}
				chain == null ? PhpNull : chain;
			case _ if (PhpFunctionShape.hasFunctionValue(expression)):
				Context.error(ONE_VALUE_LITERAL, expression.pos);
				PhpNull;
			case _:
				Context.error("reflaxe.php supports a block or a switch inside a larger expression only when it switches over a local and each case is one expression; give the value to a local of its own first, such as final label = switch (size) { case 1: \"one\"; case _: \"many\"; }; in map and filter, push each element in a for loop instead",
					expression.pos);
				PhpNull;
		}
	}

	/** The PHP variable of a local, or the value of one that Haxe's typer made (see haxeLocals). **/
	function localValue(variable:TVar):PhpExpr {
		final value = haxeLocals.get(variable.id);
		return value == null ? PhpVar(variable.name) : value;
	}

	/**
		One side of a String `+`: a String, or an Int. PHP's `.` writes an Int
		as Haxe does, in decimal with a leading `-` for a negative one (see
		lowerIntText). Haxe and PHP write Float, Bool, and null differently.
	**/
	function lowerTextOperand(concatenation:TypedExpr, operand:TypedExpr):PhpExpr {
		if (PhpHaxeTypes.classify(operand.t) == HaxeString) {
			return lowerStringValue(operand);
		}
		if (!isIntValue(operand)) {
			Context.error("reflaxe.php String concatenation accepts only String and Int operands" + textAdvice(operand), concatenation.pos);
		}
		PhpSemanticCapabilities.requireAdmitted(IntTextConcatenation);
		final constant = constantIntValue(operand);
		return constant == null ? lowerIntValue(withoutParentheses(operand)) : PhpString(Std.string(constant));
	}

	/** What to write instead of a value that has no text form here, as the end of an error message. **/
	static function textAdvice(value:TypedExpr):String {
		if (isNullLiteral(value)) {
			return "; write the text you want in place of null, such as \"\"";
		}
		switch (PhpHaxeTypes.enumAbstract(value.t)) {
			case ClosedEnumAbstract(RecordIntEnum(_, _)):
				return "; convert the enum abstract value first, such as (size : Int) on an enum abstract declared with to Int";
			case ClosedEnumAbstract(_):
				return "; convert the enum abstract value first, such as (kind : String) on an enum abstract declared with to String";
			case _:
		}
		return switch (PhpHaxeTypes.classify(value.t)) {
			case HaxeBool: "; write a Bool as text yourself, such as (ready ? \"yes\" : \"no\")";
			case HaxeNullableString: "; a Null<String> can be null, so declare the value String";
			case _:
				switch (TypeTools.follow(value.t)) {
					case TDynamic(_) if (withoutParentheses(value).expr.match(TBinop(_, _, _))):
						"; Haxe checks no type here, so give the result to an Int local first, such as final total:Int = first + second;";
					case TDynamic(_): "; this value has no one type, so make each branch a String, such as (ready ? \"none\" : Std.string(count))";
					case TAbstract(_.get() => {module: "StdTypes", name: "Float"},
						_): "; Float is not supported, so compute with Int, such as Std.int(total / 2)";
					case _: "";
				}
		}
	}

	/**
		`left . right`, with two literals next to each other written as one:
		PHP coding standards refuse `'a' . 'b'`. Joining them first gives the
		same text.
	**/
	static function concatenation(left:PhpExpr, right:PhpExpr, rightIsInt:Bool):PhpExpr {
		return switch [left, right] {
			case [PhpString(first), PhpString(second)]: PhpString(first + second);
			case [PhpBinop(".", start, PhpString(first)), PhpString(second)]: PhpBinop(".", start, PhpString(first + second));
			// "" + count and '$count' only write the Int as text.
			case [PhpString(""), _] if (rightIsInt): PhpCastString(right);
			case _: PhpBinop(".", left, right);
		}
	}

	/**
		`Std.string(value)` for an exact Int: the decimal text of the value,
		as PHP's `(string)` conversion of an int writes it. Every admitted Int
		holds a signed 32-bit value (arithmetic wraps through the Int32
		helper), and both write such a value the same way, with a leading `-`
		for a negative one. Other types are rejected: Haxe and PHP write
		Float, Bool, and null differently.
	**/
	function lowerIntText(call:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		if (arguments.length != 1 || !isIntValue(arguments[0])) {
			Context.error("reflaxe.php converts only an exact Int value to String with Std.string"
				+ (arguments.length == 1 ? isExactStringValue(arguments[0]) ? "; this is a String already, so use it as it is" : textAdvice(arguments[0]) : ""),
				call.pos);
			return PhpString("");
		}
		return PhpCastString(lowerIntValue(arguments[0]));
	}

	/**
		`values.join(separator)` for an Array<String> value: PHP `implode`,
		which like Haxe joins the strings in order and returns "" for an
		empty array. PHP evaluates the separator before the array, the
		reverse of Haxe, so the separator must be a String literal or local,
		which has no effects to reorder.
	**/
	function lowerStringArrayJoin(call:TypedExpr, receiver:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		if (PhpHaxeTypes.classify(receiver.t) != HaxeStringArray) {
			Context.error("reflaxe.php joins only Array<String> values", call.pos);
			return PhpString("");
		}
		if (arguments.length != 1 || !isStringLiteralOrLocal(arguments[0])) {
			Context.error("reflaxe.php Array<String>.join requires a String literal or String local separator", call.pos);
			return PhpString("");
		}
		final values = lowerListValue(receiver, receiver.t);
		return PhpFunctionCall("\\implode", [lowerStringValue(arguments[0]), values]);
	}

	/** The one expression of a block that holds only it, or the expression itself. **/
	static function singleExpression(expression:TypedExpr):TypedExpr {
		return switch (expression.expr) {
			case TBlock([inner]): singleExpression(inner);
			case _: expression;
		}
	}

	static function isStringLiteralOrLocal(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TConst(TString(_)): true;
			case TLocal(variable): PhpHaxeTypes.classify(variable.t) == HaxeString;
			case TMeta(_, inner) | TParenthesis(inner): isStringLiteralOrLocal(inner);
			case _: false;
		}
	}

	/**
		A list where the code asks for one of `type`: a local, an array
		literal, an array comprehension (see PhpComprehensionShape), the
		result of a method, a copy, or a choice between such values. PHP
		copies the array wherever Haxe shares it, and PhpListSharing refuses
		every program that could tell. So `copy()` needs no code of its own.

		A literal becomes a PHP list literal in the same order, so PHP
		evaluates the elements in the order Haxe does.
	**/
	function lowerListValue(expression:TypedExpr, type:Type):PhpExpr {
		final element = PhpHaxeTypes.listElement(type);
		if (element == null) {
			return unreachableArgument(expression.pos);
		}
		if (arrayDoc(expression.t) != null && PhpHaxeTypes.sameArrayType(expression.t, type)) {
			final made = standard.madeList(expression);
			if (made != null) {
				PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
				return made;
			}
		}
		return switch (expression.expr) {
			case TMeta(_, inner) | TParenthesis(inner): lowerListValue(inner, type);
			case TArrayDecl(values): listLiteral(values, value -> lowerValueAs(value, element));
			case TBlock(_) if (PhpComprehensionShape.isComprehension(expression)): lowerComprehension(expression, element);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, value -> lowerListValue(value, type));
			case TSwitch(_, _, _) | TBlock(_): lowerSwitchValue(expression, value -> lowerListValue(value, type));
			case TCall(target = {expr: TField(list, _)}, []) if (PhpListSharing.isCopy(target)): lowerListValue(list, type);
			case TLocal(_) | TCall(_, _) if (arrayDoc(expression.t) != null && !PhpHaxeTypes.sameArrayType(expression.t, type)):
				Context.error("reflaxe.php passes a list of records only where a list of records with exactly the same fields is expected", expression.pos);
				PhpNull;
			case TLocal(variable) if (arrayDoc(variable.t) != null): localValue(variable);
			case TCall(target, arguments):
				lowerArrayCall(expression, target, arguments);
			case _:
				Context.error("reflaxe.php supports only a local, an array literal, a comprehension, a copy, or a method's result as a list"
					+ (isNullLiteral(expression) ? ", never null; for no elements, write []" : ""),
					expression.pos);
				PhpNull;
		}
	}

	/** A call of a method of the program that returns a list or a record. **/
	function lowerArrayCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		standard.refuseOther(call);
		final lowered = arrayDoc(call.t) == null ? null : lowerApplicationCall(target, arguments);
		if (lowered == null) {
			Context.error("reflaxe.php supports only a method of the program, or copy(), as a call that gives a list or a record; build another list in a loop, such as for (name in names) if (name != \"\") kept.push(name);",
				call.pos);
			return PhpNull;
		}
		return lowered;
	}

	/**
		`[for (name in values) text]` as PHP `array_map` with a static closure
		that takes `name` and returns `text`. Like the Haxe loop, array_map
		visits the elements in order and keeps the result in that order. The
		closure copies the locals `text` reads (`use (...)`); they cannot
		change during the loop (see PhpComprehensionShape).
	**/
	function lowerComprehension(expression:TypedExpr, element:Type):PhpExpr {
		final plan = PhpComprehensionShape.analyze(expression);
		final resultType = nativeElementType(element);
		if (plan == null || nativeElementType(plan.element.variable.t) == null || resultType == null) {
			Context.error(PhpFunctionShape.hasFunctionValue(expression) ? ONE_VALUE_LITERAL : "reflaxe.php supports only an array comprehension [for (name in values) text] over a range of Int or a list of String, Int, Bool or records, which makes a String, Int, Bool or record from String, Bool, Int, Array<String>, Array<Int>, record, and list-of-records locals, and such a function literal in map and filter; it cannot go over a literal of records, or over a range that is always empty; for such a list, push each element in a for loop",
				expression.pos);
			return PhpLongArray([]);
		}
		var values = switch (plan.source) {
			case OverRange(start, end): lowerRangeList(start, end);
			case OverList(list): lowerLoopList(list);
		}
		return inScope(() -> {
			for (step in [plan.test, plan.element]) {
				switch (plan.source) {
					case OverRange(start, end) if (step != null): bounds.setIndex(step.variable, start, end);
					case _:
				}
			}
			final test = plan.test;
			if (test == null) {
				return mappedList(plan.element, value -> lowerValueAs(value, element), resultType, values, expression);
			}
			final keepsElements = PhpComprehensionShape.isLocal(plan.element.value, plan.element.variable);
			// PHP tests all the elements before it makes the first new one.
			if (runsProgramCode(test.value) && runsProgramCode(plan.element.value)) {
				Context.error("reflaxe.php cannot call methods of the program both in the condition and in the element, because PHP would call them in another order; push each element in a for loop",
					plan.element.value.pos);
			}
			values = PhpFunctionCall("\\array_values", [
				PhpFunctionCall("\\array_filter", [values, lowerStep(test, lowerBoolValue, PhpBoolType, expression)])
			]);
			bounds.learn(test.value, true);
			return keepsElements ? values : mappedList(plan.element, value -> lowerValueAs(value, element), resultType, values, expression);
		});
	}

	function mappedList(step:PhpComprehensionStep, lower:TypedExpr->PhpExpr, resultType:PhpType, values:PhpExpr, comprehension:TypedExpr):PhpExpr {
		return PhpFunctionCall("\\array_map", [lowerStep(step, lower, resultType, comprehension), values]);
	}

	/** What a comprehension does with each element, as a PHP closure. **/
	function lowerStep(step:PhpComprehensionStep, lower:TypedExpr->PhpExpr, resultType:PhpType, comprehension:TypedExpr):PhpExpr {
		requirePhpVariableName(step.variable.name, comprehension.pos);
		for (capture in step.captures) {
			if (capture.name == step.variable.name) {
				Context.error("reflaxe.php cannot name a comprehension variable like a local its text reads, because both would be one PHP variable",
					comprehension.pos);
			}
		}
		final parameterType = nativeElementType(step.variable.t);
		final parameter = PhpParameter.named(PhpIdentifier.named(step.variable.name), parameterType == null ? PhpArrayType : parameterType);
		final captures = step.captures.map(variable -> new PhpClosureCapture(PhpIdentifier.named(variable.name)));
		return PhpClosure([parameter], captures, [PhpReturn(lower(step.value))], true, resultType);
	}

	/** The PHP type of a value that a comprehension takes or makes, or null for one it does not support. **/
	static function nativeElementType(type:Type):Null<PhpType> {
		return switch (PhpHaxeTypes.classify(type)) {
			case HaxeString: PhpStringType;
			case HaxeInt: PhpIntType;
			case HaxeBool: PhpBoolType;
			case HaxeOtherType if (PhpHaxeTypes.record(type).match(Record(_))): PhpArrayType;
			case _: null;
		}
	}

	/**
		The numbers of `start...end` as a PHP list. PHP's `range` includes its
		end and counts down to an end below the start, where Haxe has no
		numbers, so the two are compared first. That evaluates each of them
		twice, which only a call can show.
	**/
	function lowerRangeList(start:TypedExpr, end:TypedExpr):PhpExpr {
		PhpSemanticCapabilities.requireAdmitted(RangeLoop);
		rejectChangedValues(start);
		rejectChangedValues(end);
		for (value in [start, end]) {
			if (PhpForLoopShape.callsCode(value)) {
				Context.error("reflaxe.php supports a call in the range of a comprehension only through a local; give its value to one first, such as final last = lines(text); [for (index in 0...last) \"-\"]",
					value.pos);
			}
		}
		final first = lowerIntValue(withoutParentheses(start));
		final firstNumber = constantIntValue(start);
		final endNumber = constantIntValue(end);
		if (firstNumber != null && endNumber != null) {
			return firstNumber < endNumber ? PhpFunctionCall("\\range", [first, PhpInt(endNumber - 1)]) : PhpLongArray([]);
		}
		// The end is above the start here, so one less is still an Int.
		final limit = lowerIntValue(withoutParentheses(end));
		return PhpTernary(PhpBinop("<", first, limit), PhpFunctionCall("\\range", [first, PhpBinop("-", limit, PhpInt(1))]), PhpLongArray([]));
	}

	function lowerCaughtExceptionMessage(receiver:TypedExpr):PhpExpr {
		PhpSemanticCapabilities.requireAdmitted(CaughtHaxeExceptionMessage);
		return switch (receiver.expr) {
			case TLocal(variable) if (isHaxeExceptionType(variable.t)): PhpMethodCall(PhpVar(variable.name), "getMessage", []);
			case _:
				Context.error("reflaxe.php reads exception messages only from the exact caught haxe.Exception local", receiver.pos);
				PhpString("");
		}
	}

	function lowerStringClosure(expression:TypedExpr):PhpExpr {
		final plan = PhpStringClosureShape.analyze(expression);
		if (plan == null) {
			Context.error("reflaxe.php supports only required unary String closures with read-only String captures", expression.pos);
			return PhpString("");
		}
		for (argument in plan.functionData.args) {
			requirePhpVariableName(argument.v.name, expression.pos);
		}
		// A PHP closure copies the value it captures, and Haxe shares the local.
		for (capture in plan.captures) {
			if (changedLocals.exists(capture.id)) {
				Context.error("reflaxe.php closures read only locals that never change; give the value of "
					+ capture.name
					+ " to a final local of its own and read that",
					expression.pos);
			}
		}
		PhpSemanticCapabilities.requireAdmitted(RequiredStringClosureParameter);
		PhpSemanticCapabilities.requireAdmitted(StringClosureReturn);
		PhpSemanticCapabilities.requireAdmitted(ReadOnlyStringClosureCapture);
		final parameters = plan.functionData.args.map(argument -> PhpParameter.named(PhpIdentifier.named(argument.v.name), PhpStringType));
		final captures = plan.captures.map(variable -> new PhpClosureCapture(PhpIdentifier.named(variable.name)));
		// Returns inside the closure check against the closure's own type
		// (String, as the plan requires); the enclosing method's resume after.
		final enclosingReturn = functionReturn;
		functionReturn = plan.functionData.t;
		// In PHP a local of the body with the parameter's name would replace the
		// parameter, so it is refused. The parameter itself may have the name of
		// a local outside the closure.
		final body = inScope(() -> {
			for (argument in plan.functionData.args) {
				methodLocalNames.set(argument.v.name, true);
			}
			lowerStatementList(plan.functionData.expr, false);
		});
		functionReturn = enclosingReturn;
		return PhpClosure(parameters, captures, body, true, PhpStringType);
	}

	function lowerBoolValue(expression:TypedExpr):PhpExpr {
		final contains = PhpFunctionShape.inlinedContains(expression);
		if (contains != null) {
			return lowerBoolValue(contains);
		}
		return switch (expression.expr) {
			case TConst(TBool(value)):
				PhpSemanticCapabilities.requireAdmitted(BoolLiteral);
				PhpBool(value);
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeBool):
				PhpSemanticCapabilities.requireAdmitted(InitializedBoolLocal);
				localValue(variable);
			case TUnop(OpNot, _, value):
				PhpSemanticCapabilities.requireAdmitted(BoolNot);
				PhpNot(lowerBoolValue(value));
			case TBinop(OpBoolAnd, left, right):
				PhpSemanticCapabilities.requireAdmitted(BoolShortCircuitAnd);
				PhpSemanticCapabilities.requireAdmitted(BoolParenthesizedGrouping);
				PhpParenthesized(PhpBinop("&&", lowerBoolValue(left), knowing(left, true, () -> lowerBoolValue(right))));
			case TBinop(OpBoolOr, left, right):
				PhpSemanticCapabilities.requireAdmitted(BoolShortCircuitOr);
				PhpSemanticCapabilities.requireAdmitted(BoolParenthesizedGrouping);
				PhpParenthesized(PhpBinop("||", lowerBoolValue(left), knowing(left, false, () -> lowerBoolValue(right))));
			case TBinop(OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right) if (isExactIntValue(left) && isExactIntValue(right)):
				lowerIntCondition(expression);
			case TBinop(OpEq, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringEquality);
				stringEquality(expression, "===", left, right);
			case TBinop(OpNotEq, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringInequality);
				stringEquality(expression, "!==", left, right);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, lowerBoolValue);
			case TSwitch(_, _, _) | TBlock(_): lowerSwitchValue(expression, lowerBoolValue);
			case TBinop(OpLt, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringLessThan);
				PhpBinop("<", PhpFunctionCall("\\strcmp", [lowerStringValue(left), lowerStringValue(right)]), PhpInt(0));
			case TBinop(OpLte, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringLessOrEqual);
				PhpBinop("<=", PhpFunctionCall("\\strcmp", [lowerStringValue(left), lowerStringValue(right)]), PhpInt(0));
			case TBinop(OpGt, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringGreaterThan);
				PhpBinop(">", PhpFunctionCall("\\strcmp", [lowerStringValue(left), lowerStringValue(right)]), PhpInt(0));
			case TBinop(OpGte, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				PhpSemanticCapabilities.requireAdmitted(StringGreaterOrEqual);
				PhpBinop(">=", PhpFunctionCall("\\strcmp", [lowerStringValue(left), lowerStringValue(right)]), PhpInt(0));
			case TBinop(OpEq, left, right): lowerBoolEquality(expression, left, right, true);
			case TBinop(OpNotEq, left, right): lowerBoolEquality(expression, left, right, false);
			case TCall(target, arguments):
				final standardBool = standard.bool(expression);
				if (standardBool != null) {
					PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
				}
				standardBool == null ? lowerApplicationBoolCall(expression, target, arguments) : standardBool;
			case TField(receiver, FAnon(fieldRef)) if (PhpHaxeTypes.classify(expression.t) == HaxeBool):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordBool);
			case TField(receiver, FInstance(classRef, _, fieldRef))
				if (PhpHaxeTypes.isRecordClass(classRef.get()) && PhpHaxeTypes.classify(expression.t) == HaxeBool):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordBool);
			case TMeta(_, inner) | TParenthesis(inner): lowerBoolValue(inner);
			case _:
				Context.error("reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls",
					expression.pos);
				PhpBool(false);
		}
	}

	function lowerBoolEquality(expression:TypedExpr, left:TypedExpr, right:TypedExpr, equal:Bool):PhpExpr {
		if (isEnumComparison(left, right)) {
			return equality(equal ? "===" : "!==", lowerEnumValue(left), lowerEnumValue(right));
		}
		if (isExactBoolValue(left) && isExactBoolValue(right)) {
			PhpSemanticCapabilities.requireAdmitted(BoolEquality);
			return equality(equal ? "===" : "!==", lowerBoolValue(left), lowerBoolValue(right));
		}
		if (arrayDoc(left.t) != null || arrayDoc(right.t) != null) {
			if (isNullLiteral(left) || isNullLiteral(right)) {
				Context.error("reflaxe.php does not compare a list or a record with null, because it is never null there; for a list without elements, write names.length == 0",
					expression.pos);
			}
			Context.error("reflaxe.php does not compare lists or records, because Haxe asks whether both are one object, and PHP whether they hold the same; compare a field or the length instead, such as names.length == 0",
				expression.pos);
		}
		if (isNullLiteral(left) && !isNullLiteral(right)) {
			return lowerBoolEquality(expression, right, left, equal);
		}
		if (PhpHaxeTypes.classify(left.t) == HaxeNullableString && !isNullLiteral(left) && isNullLiteral(right)) {
			PhpSemanticCapabilities.requireAdmitted(equal ? NullableStringNullEquality : NullableStringNullInequality);
			return equality(equal ? "===" : "!==", lowerNullableStringValue(left), PhpNull);
		}
		Context.error("reflaxe.php equality requires exact Bool operands, exact Int operands for !=, or a Null<String> value compared with null",
			expression.pos);
		return PhpBool(false);
	}

	function stringEquality(expression:TypedExpr, op:String, left:TypedExpr, right:TypedExpr):PhpExpr {
		final first = lowerStringValue(PhpHaxeTypes.stringReadOperand(expression, left));
		final second = lowerStringValue(PhpHaxeTypes.stringReadOperand(expression, right));
		return equality(op, first, second);
	}

	/**
		`left === right` or `left !== right`, written so that a variable is
		not directly followed by the operator and a value: strict PHP coding
		standards refuse `$name === 'a'`, where a forgotten
		`=` would assign.

		A constant goes first (`'a' === $name`); it runs no code, so the order
		of evaluation stays. So may a local, whose value no admitted code on
		the other side can change. Each other left operand that does not end
		in a call stays first, in parentheses.
	**/
	static function equality(op:String, left:PhpExpr, right:PhpExpr):PhpExpr {
		if (isConstant(left) || endsWithCall(left) || startsWithVariable(right)) {
			return PhpBinop(op, left, right);
		}
		return switch (left) {
			case _ if (isConstant(right)): PhpBinop(op, right, left);
			case PhpVar(_): PhpBinop(op, right, left);
			case _: PhpBinop(op, PhpParenthesized(left), right);
		}
	}

	static function isConstant(value:PhpExpr):Bool {
		return switch (value) {
			case PhpNull | PhpBool(_) | PhpInt(_) | PhpString(_): true;
			case PhpNegate(inner): isConstant(inner);
			case _: false;
		}
	}

	static function endsWithCall(value:PhpExpr):Bool {
		return switch (value) {
			case PhpStaticCall(_, _, _) | PhpFunctionCall(_, _) | PhpMethodCall(_, _, _) | PhpInvoke(_, _) | PhpParenthesized(_): true;
			case PhpCastString(inner): endsWithCall(inner);
			case _: false;
		}
	}

	static function startsWithVariable(value:PhpExpr):Bool {
		return switch (value) {
			case PhpVar(_): true;
			case PhpArrayRead(base, _) | PhpObjectProperty(base, _) | PhpMethodCall(base, _, _) | PhpInvoke(base, _): startsWithVariable(base);
			case PhpBinop(_, left, _) | PhpCastString(left): startsWithVariable(left);
			case _: false;
		}
	}

	function lowerNullableStringValue(expression:TypedExpr):PhpExpr {
		final coalesced = PhpFunctionShape.coalesce(expression);
		if (coalesced != null) {
			return lowerCoalesce(coalesced, HaxeNullableString, lowerNullableStringValue);
		}
		return switch (expression.expr) {
			case TArray(list, index) if (PhpHaxeTypes.classify(list.t) == HaxeStringArray):
				bounds.isInside(list, index) ? elementRead(list, index) : PhpNullCoalesce(elementRead(list, index), PhpNull);
			case TConst(TNull):
				PhpSemanticCapabilities.requireAdmitted(NullLiteral);
				PhpNull;
			case TConst(TString(value)):
				PhpSemanticCapabilities.requireAdmitted(StringLiteral);
				PhpString(value);
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeNullableString):
				PhpSemanticCapabilities.requireAdmitted(InitializedNullableStringLocal);
				PhpVar(variable.name);
			case TMeta(_, inner) | TParenthesis(inner): lowerNullableStringValue(inner);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, lowerNullableStringValue);
			// PHP takes a string where it expects ?string, as Haxe does.
			case _ if (isExactStringValue(expression)): lowerStringValue(expression);
			case TCall(target, arguments): lowerApplicationNullableStringCall(expression, target, arguments);
			case _:
				Context.error("reflaxe.php nullable String values support only null, String literals, and exact Null<String> locals", expression.pos);
				PhpNull;
		}
	}

	function lowerApplicationNullableStringCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		final lowered = PhpHaxeTypes.classify(call.t) == HaxeNullableString ? lowerApplicationCall(target, arguments) : null;
		if (lowered == null) {
			Context.error("reflaxe.php supports only source-owned nullable String return calls in the admitted semantic slice", call.pos);
			return PhpNull;
		}
		PhpSemanticCapabilities.requireAdmitted(StaticApplicationNullableStringReturnCall);
		return lowered;
	}

	function lowerIntValue(expression:TypedExpr):PhpExpr {
		final coalesced = PhpFunctionShape.coalesce(expression);
		if (coalesced != null) {
			return lowerCoalesce(coalesced, HaxeInt, lowerIntValue);
		}
		return switch (expression.expr) {
			case TConst(TInt(value)):
				PhpSemanticCapabilities.requireAdmitted(IntLiteral);
				PhpInt(value);
			case TLocal(variable) if (PhpHaxeTypes.classify(variable.t) == HaxeInt):
				PhpSemanticCapabilities.requireAdmitted(InitializedIntLocal);
				localValue(variable);
			case TBinop(OpAdd, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntAddition);
				lowerIntBinary(expression, left, right, "+", "add");
			case TBinop(OpSub, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntSubtraction);
				lowerIntBinary(expression, left, right, "-", "subtract");
			case TBinop(OpMult, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntMultiplication);
				lowerIntBinary(expression, left, right, "*", "multiply");
			case TBinop(OpMod, left, right):
				if (!isIntType(expression.t) || !isIntType(left.t) || !isIntType(right.t) || !bounds.isNotZero(right)) {
					Context.error(UNPROVEN_DIVISOR, expression.pos);
				}
				PhpSemanticCapabilities.requireAdmitted(IntModulo);
				PhpBinop("%", lowerIntValue(left), lowerIntValue(right));
			case TUnop(OpNeg, false, inner):
				if (!isIntType(expression.t) || !isIntType(inner.t)) {
					Context.error("reflaxe.php Int negation requires an exact Int operand and result", expression.pos);
				}
				PhpSemanticCapabilities.requireAdmitted(IntUnaryNegation);
				final loweredInner = lowerIntValue(inner);
				if (isCompilerProvenInt32(expression)) {
					PhpNegate(loweredInner);
				} else {
					PhpSemanticCapabilities.requireAdmitted(Int32RuntimeHelper);
					useInt32Runtime(expression.pos);
					PhpStaticCall(runtimeClass(PhpRuntimeLibrary.INT32_CLASS), "negate", [loweredInner]);
				}
			case TBinop(operation = OpAnd | OpOr | OpXor, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntBitOperators);
				PhpBinop(operation == OpAnd ? "&" : operation == OpOr ? "|" : "^", lowerIntValue(left), lowerIntValue(right));
			case TBinop(operation = OpShl | OpShr | OpUShr, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntBitOperators);
				lowerShift(expression, operation, left, right);
			case TUnop(OpNegBits, _, inner):
				PhpSemanticCapabilities.requireAdmitted(IntBitOperators);
				PhpBitNot(lowerIntValue(inner));
			case TArray(base, index) if (!bounds.isInside(base, index) && constantIntValue(index) != null && intArrayLengths.exists(localId(base))):
				lowerProvenIntArrayIndex(expression, base, index, ProvenIntArrayRead);
			case TArray(base, index): lowerElement(expression, base, index, HaxeInt);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isStringClass(classRef.get()) && fieldRef.get().name == "length"):
				PhpSemanticCapabilities.requireAdmitted(StringRuntimeHelper);
				PhpSemanticCapabilities.requireAdmitted(UnicodeScalarLength);
				if (memberStringRuntimeUse == null) {
					memberStringRuntimeUse = expression.pos;
				}
				PhpStaticCall(runtimeClass(PhpRuntimeLibrary.STRING_CLASS), "length", [lowerStringValue(PhpHaxeTypes.stringReadOperand(expression, receiver))]);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (isArrayClass(classRef.get()) && fieldRef.get().name == "length"):
				lowerListLength(expression, receiver);
			case TField(receiver, FAnon(fieldRef)) if (isIntType(expression.t)):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordInt);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (PhpHaxeTypes.isRecordClass(classRef.get())
				&& isIntType(expression.t)):
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, RecordInt);
			case TCast(_, null) if (isEnumToUnderlying(expression, HaxeInt) != null):
				lowerEnumValue(isEnumToUnderlying(expression, HaxeInt));
			case TCall(target, arguments):
				if (isArrayMethod(target, "push")) {
					Context.error("reflaxe.php does not support the result of push; write the push as a statement of its own and read the length after it",
						expression.pos);
					PhpInt(0);
				} else if (isStdIntDivisionCall(target, arguments)) {
					lowerTruncatedIntDivision(expression, arguments);
				} else {
					final number = standard.number(expression);
					if (number != null) {
						PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
					}
					number == null ? lowerApplicationIntCall(expression, target, arguments) : number;
				}
			case TMeta(_, inner): lowerIntValue(inner);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, lowerIntValue);
			case TSwitch(_, _, _) | TBlock(_): lowerSwitchValue(expression, lowerIntValue);
			case TUnop(OpIncrement | OpDecrement, _, _):
				PhpSemanticCapabilities.requireAdmitted(IntChangeAsValue);
				final changed = changedLocal(expression);
				final value = changed == null ? null : changeValues.get(changed.id);
				if (value == null) {
					Context.error(CHANGE_AS_VALUE, expression.pos);
				}
				value == null ? PhpInt(0) : value;
			case TBinop(OpAssign | OpAssignOp(_), _, _):
				Context.error("reflaxe.php does not support an assignment as a value; write it as a statement of its own", expression.pos);
				PhpInt(0);
			case TParenthesis(inner):
				PhpSemanticCapabilities.requireAdmitted(IntParenthesizedGrouping);
				PhpParenthesized(lowerIntValue(inner));
			case _:
				Context.error("reflaxe.php supports only admitted Int literals, locals, addition, subtraction, multiplication, division, remainder, negation, grouping, conditionals, proven array reads, and source-owned calls",
					expression.pos);
				PhpInt(0);
		}
	}

	static inline final ONE_VALUE_LITERAL = "reflaxe.php supports map and filter only with a function literal that gives one value, such as names.map(name -> label(name)); for more code than that, push each element in a for loop";

	static inline final MAYBE_NO_NUMBER = "reflaxe.php cannot keep or return the result of Std.parseInt, because it may be null; say what counts for a text without a number, such as Std.parseInt(text) ?? 0";

	static inline final UNPROVEN_DIVISOR = "reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0";

	/** A shift. Haxe counts only the last five bits of the distance, and `<<` and `>>>` give 32 bits again. **/
	function lowerShift(expression:TypedExpr, operation:Binop, left:TypedExpr, right:TypedExpr):PhpExpr {
		final distance = constantIntValue(right);
		final number = constantIntValue(left);
		final isPlain = distance != null
			&& distance >= 0
			&& distance < 32
			&& (operation == OpShr
				|| (operation == OpShl && number != null && number >= 0 && number * Math.pow(2, distance) <= 2147483647.0));
		if (isPlain) {
			return PhpBinop(operation == OpShr ? ">>" : "<<", lowerIntValue(left), lowerIntValue(right));
		}
		final name = operation == OpShl ? ShiftLeft : operation == OpShr ? ShiftRight : ShiftRightUnsigned;
		return libraryCall(name, [lowerIntValue(left), lowerIntValue(right)], expression.pos);
	}

	static function localId(value:TypedExpr):Int {
		return switch (withoutParentheses(value).expr) {
			case TLocal(variable): variable.id;
			case _: -1;
		}
	}

	function lowerIntBinary(expression:TypedExpr, left:TypedExpr, right:TypedExpr, nativeOperator:String, runtimeMethod:String):PhpExpr {
		final loweredLeft = lowerIntValue(left);
		final loweredRight = lowerIntValue(right);
		if (isCompilerProvenInt32(expression)) {
			return PhpBinop(nativeOperator, loweredLeft, loweredRight);
		}
		PhpSemanticCapabilities.requireAdmitted(Int32RuntimeHelper);
		useInt32Runtime(expression.pos);
		return PhpStaticCall(runtimeClass(PhpRuntimeLibrary.INT32_CLASS), runtimeMethod, [loweredLeft, loweredRight]);
	}

	function useInt32Runtime(position:Position):Void {
		if (memberInt32RuntimeUse == null) {
			memberInt32RuntimeUse = position;
		}
	}

	static function isStringClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "String";
	}

	static function isArrayClass(classType:ClassType):Bool {
		return classType.pack.length == 0 && classType.name == "Array";
	}

	static function isArrayMethod(target:TypedExpr, name:String):Bool {
		return switch (target.expr) {
			case TField(_, FInstance(classRef, _, fieldRef)): isArrayClass(classRef.get()) && fieldRef.get().name == name;
			case _: false;
		}
	}

	static function isPopCall(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TCall(target, _): isArrayMethod(target, "pop");
			case _: false;
		}
	}

	/** The number of elements, as PHP's `count`. **/
	function lowerListLength(read:TypedExpr, list:TypedExpr):PhpExpr {
		if (arrayDoc(list.t) == null) {
			Context.error("reflaxe.php reads the length only of a list of String, Int or records", read.pos);
			return PhpInt(0);
		}
		PhpSemanticCapabilities.requireAdmitted(IntArrayLength);
		return PhpFunctionCall("\\count", [lowerListValue(list, list.t)]);
	}

	function lowerProvenIntArrayIndex(access:TypedExpr, base:TypedExpr, index:TypedExpr, capability:PhpSemanticCapabilityId):PhpExpr {
		return switch [base.expr, index.expr] {
			case [TLocal(variable), TConst(TInt(value))] if (intArrayLengths.exists(variable.id)):
				final length = intArrayLengths.get(variable.id);
				if (length == null || value < 0 || value >= length) {
					Context.error("reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant", access.pos);
				}
				PhpSemanticCapabilities.requireAdmitted(capability);
				PhpArrayRead(PhpVar(variable.name), PhpInt(value));
			case _:
				Context.error("reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant", access.pos);
				PhpInt(0);
		}
	}

	function lowerApplicationIntCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		standard.refuseOther(call);
		final lowered = isIntType(call.t) ? lowerApplicationCall(target, arguments) : null;
		if (lowered == null) {
			Context.error("reflaxe.php supports only source-owned Int calls in the admitted semantic slice", call.pos);
			return PhpInt(0);
		}
		PhpSemanticCapabilities.requireAdmitted(StaticApplicationCall);
		return lowered;
	}

	/**
		Lowers `Std.int(left / right)`. The divisor must be a nonzero constant, so
		PHP never divides by zero; a constant quotient must fit in 32 bits.
	**/
	function lowerTruncatedIntDivision(call:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		final operands = arguments.length == 1 ? intDivisionOperands(arguments[0]) : null;
		final divisor = operands == null ? null : constantIntValue(operands.right);
		if (operands == null || !isIntType(operands.left.t) || !isIntType(operands.right.t) || !bounds.isNotZero(operands.right)) {
			Context.error(UNPROVEN_DIVISOR, call.pos);
			return PhpInt(0);
		}
		final proven = isCompilerProvenTruncatedIntDivision(arguments[0]);
		if (!proven && divisor != null && constantIntValue(operands.left) != null) {
			Context.error("reflaxe.php constant Int division must produce a signed 32-bit result", call.pos);
		}
		PhpSemanticCapabilities.requireAdmitted(IntTruncatingDivision);
		final loweredLeft = lowerIntValue(operands.left);
		final loweredRight = lowerIntValue(operands.right);
		if (proven) {
			return PhpFunctionCall("\\intdiv", [loweredLeft, loweredRight]);
		}
		PhpSemanticCapabilities.requireAdmitted(Int32RuntimeHelper);
		useInt32Runtime(call.pos);
		return PhpStaticCall(runtimeClass(PhpRuntimeLibrary.INT32_CLASS), "divide", [loweredLeft, loweredRight]);
	}

	static function intDivisionOperands(expression:TypedExpr):Null<PhpIntDivisionOperands> {
		return switch (expression.expr) {
			case TBinop(OpDiv, left, right): {left: left, right: right};
			case TMeta(_, inner) | TParenthesis(inner): intDivisionOperands(inner);
			case _: null;
		}
	}

	static function isStdIntTarget(target:TypedExpr):Bool {
		return switch (target.expr) {
			case TField(_, FStatic(classRef, fieldRef)): classRef.get().module == "Std" && fieldRef.get().name == "int";
			case _: false;
		}
	}

	static function isStdIntDivisionCall(target:TypedExpr, arguments:Array<TypedExpr>):Bool {
		return isStdIntTarget(target) && arguments.length == 1 && intDivisionOperands(arguments[0]) != null;
	}

	public static function constantIntValue(expression:TypedExpr):Null<Int> {
		return switch (expression.expr) {
			case TConst(TInt(value)): value;
			case TBinop(OpAdd, left, right): constantIntBinaryValue(left, right, Add);
			case TBinop(OpSub, left, right): constantIntBinaryValue(left, right, Subtract);
			case TBinop(OpMult, left, right): constantIntBinaryValue(left, right, Multiply);
			case TBinop(OpMod, left, right): constantIntBinaryValue(left, right, Modulo);
			case TUnop(OpNeg, false, inner): constantIntNegatedValue(inner);
			case TMeta(_, inner) | TParenthesis(inner): constantIntValue(inner);
			case _: null;
		}
	}

	/** True when native PHP arithmetic cannot leave Haxe's signed 32-bit range. **/
	public static function isCompilerProvenInt32(expression:TypedExpr):Bool {
		return constantIntValue(expression) != null;
	}

	static function constantIntNegatedValue(expression:TypedExpr):Null<Int> {
		final value = constantIntValue(expression);
		if (value == null) {
			return null;
		}
		final result = -1.0 * value;
		return result < -2147483648.0 || result > 2147483647.0 ? null : Std.int(result);
	}

	static function constantIntBinaryValue(left:TypedExpr, right:TypedExpr, operation:ConstantIntOperation):Null<Int> {
		final leftValue = constantIntValue(left);
		final rightValue = constantIntValue(right);
		if (leftValue == null || rightValue == null) {
			return null;
		}
		if (operation == Modulo && rightValue == 0) {
			return null;
		}
		final result:Float = switch (operation) {
			case Add: leftValue * 1.0 + rightValue;
			case Subtract: leftValue * 1.0 - rightValue;
			case Multiply: leftValue * 1.0 * rightValue;
			case Modulo: leftValue % rightValue;
		}
		return result < -2147483648.0 || result > 2147483647.0 ? null : Std.int(result);
	}

	/** True when an exact constant division is safe to emit as native PHP `intdiv`. **/
	static function isCompilerProvenTruncatedIntDivision(expression:TypedExpr):Bool {
		final operands = intDivisionOperands(expression);
		if (operands == null || !isIntType(operands.left.t) || !isIntType(operands.right.t)) {
			return false;
		}
		final leftValue = constantIntValue(operands.left);
		final rightValue = constantIntValue(operands.right);
		if (leftValue == null || rightValue == null || rightValue == 0) {
			return false;
		}
		final result = leftValue * 1.0 / rightValue;
		return result >= -2147483648.0 && result <= 2147483647.0;
	}

	function lowerApplicationStringCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		standard.refuseOther(call);
		return switch (target.expr) {
			// A typed native function that returns String, used as a value:
			// `"<" + Native.upper(name) + ">"`. The same annotation rules as a
			// native statement call apply (see nativeGlobalName), and every
			// argument must be an admitted String expression.
			//
			// The declared return must be String itself or a typedef of it. A
			// plain abstract over String is the same PHP string, but returning
			// one would let an ordinary extern declaration create values of a
			// type whose values only its own code may create.
			case TField(_, FStatic(classRef, fieldRef)) if (hasNativeGlobalAnnotation(fieldRef.get())):
				final nativeName = nativeGlobalName(classRef.get(), fieldRef.get());
				final declaredReturn = declaredReturnType(fieldRef.get());
				if (nativeName == null || declaredReturn == null || !PhpHaxeTypes.isStringOrTypedefOfString(declaredReturn)) {
					Context.error("reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not "
						+ (declaredReturn == null ? "a non-function type" : TypeTools.toString(declaredReturn)),
						call.pos);
					PhpString("");
				} else {
					PhpFunctionCall(nativeName, lowerNativeGlobalArguments(fieldRef.get(), arguments));
				}
			case TLocal(variable) if (PhpStringClosureShape.isType(target.t) && PhpHaxeTypes.classify(call.t) == HaxeString):
				if (arguments.length != 1) {
					Context.error("reflaxe.php String closures require exactly one String argument", call.pos);
				}
				PhpSemanticCapabilities.requireAdmitted(StringClosureInvoke);
				PhpInvoke(PhpVar(variable.name), arguments.map(lowerStringValue));
			case _:
				final lowered = PhpHaxeTypes.classify(call.t) == HaxeString ? lowerApplicationCall(target, arguments) : null;
				if (lowered == null) {
					Context.error(PhpHaxeTypes.classify(call.t) == HaxeNullableString ? "reflaxe.php needs a String here, and this call returns Null<String>, which can be null; return a String from the method, or take Null<String> here" : "reflaxe.php supports only source-owned String calls in the admitted semantic slice",
						call.pos);
					PhpString("");
				} else {
					PhpSemanticCapabilities.requireAdmitted(StaticApplicationStringCall);
					lowered;
				}
		}
	}

	/**
		A record where the code asks for one of `type`: an object literal, a
		local or the result of a method whose type has exactly the same
		fields, or a choice between such values.

		An object literal becomes a PHP array literal with its entries in the
		literal's order, so PHP evaluates the values in the order Haxe does.
		Each value is lowered by the type of its field, so a null or coerced
		value is rejected as in any other position of that type.

		A record class's `@:structInit` literal is a call of its generated
		constructor, with one argument per field in declaration order and
		null for each field the literal leaves out; it becomes a PHP array
		literal with the entries in that order. The constructor gives a field
		its initializer when the argument is null, so a null argument becomes
		the initializer, a constant, and a field without one must be given.

		Haxe also accepts a record with more fields, or a class instance with
		the same public fields, where a record is expected. A class instance
		that is not a record class is not a PHP array, so it is rejected, and
		a record class value goes only where its own class is expected: Haxe
		types it by its class, and nothing needs it passed as a structure
		yet. A record with more fields would work in PHP (the reads find
		their keys, and PHPStan accepts extra keys), but it is rejected as
		well, conservatively: nothing needs it yet, and it keeps each
		record's PHP array to exactly the keys its declared type names, for
		later code that passes records on to PHP that iterates or stores
		them.
	**/
	function lowerRecordValue(expression:TypedExpr, type:Type):PhpExpr {
		final fields = recordFields(type, expression.pos);
		final recordClass = PhpHaxeTypes.recordClassOf(type);
		final coalesced = PhpFunctionShape.coalesce(expression);
		if (coalesced != null) {
			requireSameRecord(coalesced.left, type);
			return lowerCoalesce(coalesced, HaxeOtherType, value -> lowerRecordValue(value, type));
		}
		return switch (expression.expr) {
			case TArray(list, index) if (arrayDoc(list.t) != null):
				requireSameRecord(expression, type);
				lowerElement(expression, list, index, HaxeOtherType);
			case TNew(classRef, _, arguments) if (PhpHaxeTypes.isRecordClass(classRef.get())):
				if (recordClass == null || classKey(classRef.get()) != classKey(recordClass)) {
					Context.error("reflaxe.php passes a record class value only where that class is expected", expression.pos);
					return PhpNull;
				}
				PhpSemanticCapabilities.requireAdmitted(ReadOnlyRecordClass);
				lowerRecordClassLiteral(expression, classRef.get(), arguments, fields);
			case TObjectDecl(_) if (recordClass != null):
				Context.error("reflaxe.php builds a record class value only with its @:structInit literal", expression.pos);
				PhpNull;
			case TObjectDecl(values):
				if (values.length != fields.length) {
					Context.error("reflaxe.php record literals must give each field of the record exactly once", expression.pos);
				}
				final entries:Array<PhpArrayEntry> = [];
				for (value in values) {
					final matching = fields.filter(field -> field.name == value.name);
					if (matching.length != 1) {
						Context.error("reflaxe.php record literals must give each field of the record exactly once", expression.pos);
						return PhpLongArray([]);
					}
					entries.push({key: PhpString(value.name), value: lowerRecordFieldValue(value.expr, matching[0].type)});
				}
				PhpLongArray(entries);
			case TLocal(_) | TCall(_, _) if (arrayDoc(expression.t) != null && !PhpHaxeTypes.sameArrayType(expression.t, type)):
				Context.error(recordClass != null
					|| PhpHaxeTypes.recordClassOf(expression.t) != null ? "reflaxe.php passes a record class value only where that class is expected" : "reflaxe.php passes a record only where a record with exactly the same fields is expected",
					expression.pos);
				PhpNull;
			case TLocal(variable) if (arrayDoc(variable.t) != null): localValue(variable);
			case TCall(target, arguments): lowerArrayCall(expression, target, arguments);
			case TIf(condition, thenBranch, elseBranch) if (elseBranch != null):
				lowerConditional(condition, thenBranch, elseBranch, value -> lowerRecordValue(value, type));
			// Haxe types a @:structInit literal as a block holding the constructor call.
			case TMeta(_, inner) | TParenthesis(inner) | TBlock([inner]): lowerRecordValue(inner, type);
			case TBlock(statements) if (statements.length > 1 && isRecordClassConstruction(statements[statements.length - 1])):
				lowerRecordValue(withoutOrderLocals(expression, statements), type);
			case TSwitch(_, _, _) | TBlock(_): lowerSwitchValue(expression, value -> lowerRecordValue(value, type));
			case _:
				Context.error(NO_RECORD, expression.pos);
				PhpNull;
		}
	}

	static function requireSameRecord(value:TypedExpr, type:Type):Void {
		final coalesced = PhpFunctionShape.coalesce(value);
		if (coalesced != null) {
			requireSameRecord(coalesced.left, type);
			requireSameRecord(coalesced.right, type);
			return;
		}
		if (!PhpHaxeTypes.sameArrayType(value.t, type)) {
			Context.error("reflaxe.php passes a record only where a record with exactly the same fields is expected", value.pos);
		}
	}

	/**
		The PHP array of a record class's `@:structInit` literal: one entry
		per constructor argument, which Haxe names after the field it sets,
		in that order. Haxe passes an optional argument as `Null<T>`, so a
		given value may arrive wrapped in an unchecked conversion to
		`Null<T>` that changes nothing at run time; the conversion is dropped
		and the value lowered by the field's type.
	**/
	function lowerRecordClassLiteral(expression:TypedExpr, classType:ClassType, arguments:Array<TypedExpr>, fields:Array<PhpRecordField>):PhpExpr {
		final parameters = switch (TypeTools.follow(classType.constructor.get().type)) {
			case TFun(declared, _): declared;
			case _: [];
		};
		if (parameters.length != arguments.length || parameters.length != fields.length) {
			Context.error("reflaxe.php internal error: a @:structInit literal does not give one argument per field", expression.pos);
			return PhpNull;
		}
		final entries:Array<PhpArrayEntry> = [];
		for (index in 0...arguments.length) {
			final matching = fields.filter(field -> field.name == parameters[index].name);
			if (matching.length != 1) {
				Context.error("reflaxe.php internal error: a @:structInit constructor argument names no field", expression.pos);
				return PhpNull;
			}
			final field = matching[0];
			final argument = withoutNullCast(arguments[index], field.type);
			final value = switch (argument.expr) {
				case TConst(TNull):
					final initializer = field.initializer;
					if (initializer == null) {
						Context.error("reflaxe.php record class field " + field.name + " has no initializer, so its literal must give it a value",
							argument.pos);
						PhpNull;
					} else {
						lowerRecordFieldValue(initializer, field.type);
					}
				case _:
					lowerRecordFieldValue(argument, field.type);
			};
			entries.push({key: PhpString(field.name), value: value});
		}
		return PhpLongArray(entries);
	}

	/**
		A `@:structInit` literal whose values call code. Haxe keeps the order
		the literal is written in by computing some values into locals
		before the constructor call (`{var a = f(); new Card(a, g(), null)}`),
		and passes each local as its argument. A PHP array literal evaluates
		its entries in argument order, so each local's value is put back in
		its argument when that keeps Haxe's order: the locals are used in the
		order they are computed, once each, and every other argument that can
		run code comes after the last of them. Otherwise the literal names
		its fields in another order than the class declares them, which a PHP
		array literal cannot evaluate in Haxe's order.
	**/
	static function withoutOrderLocals(expression:TypedExpr, statements:Array<TypedExpr>):TypedExpr {
		final construction = statements[statements.length - 1];
		final values = new Map<Int, TypedExpr>();
		final order:Array<Int> = [];
		for (index in 0...statements.length - 1) {
			switch (statements[index].expr) {
				case TVar(variable, initial) if (initial != null && !values.exists(variable.id)):
					values.set(variable.id, initial);
					order.push(variable.id);
				case _:
					Context.error(NO_RECORD, expression.pos);
					return construction;
			}
		}
		return switch (construction.expr) {
			case TNew(classRef, parameters, arguments):
				var next = 0;
				var lastLocal = -1;
				final rewritten:Array<TypedExpr> = [];
				for (index in 0...arguments.length) {
					final local = orderLocal(arguments[index], values);
					if (local != null) {
						if (next >= order.length || order[next] != local) {
							Context.error(REORDERED_LITERAL, expression.pos);
						}
						next++;
						lastLocal = index;
						rewritten.push(values.get(local));
					} else {
						rewritten.push(arguments[index]);
					}
				}
				if (next != order.length) {
					Context.error(REORDERED_LITERAL, expression.pos);
				}
				for (index in 0...arguments.length) {
					if (index < lastLocal && orderLocal(arguments[index], values) == null && !isWithoutEffects(arguments[index])) {
						Context.error(REORDERED_LITERAL, expression.pos);
					}
				}
				{expr: TNew(classRef, parameters, rewritten), pos: construction.pos, t: construction.t};
			case _:
				construction;
		}
	}

	static inline final NO_RECORD = "reflaxe.php supports only an object literal, a local, or a method's result as a record value, never null";
	static inline final REORDERED_LITERAL = "reflaxe.php lowers a record class literal whose values call code only when it names the fields in the class's declaration order";

	/** The id of the order local an argument passes, or null when it passes another value. **/
	static function orderLocal(argument:TypedExpr, values:Map<Int, TypedExpr>):Null<Int> {
		return switch (argument.expr) {
			case TLocal(variable) if (values.exists(variable.id)): variable.id;
			case TCast(inner, null) | TParenthesis(inner) | TMeta(_, inner): orderLocal(inner, values);
			case _: null;
		}
	}

	/** A constant or a local: an argument whose evaluation runs no code, so its place in the evaluation order does not matter. **/
	static function isWithoutEffects(argument:TypedExpr):Bool {
		return switch (argument.expr) {
			case TConst(_) | TLocal(_): true;
			case TCast(inner, null) | TParenthesis(inner) | TMeta(_, inner): isWithoutEffects(inner);
			case _: false;
		}
	}

	static function isRecordClassConstruction(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TNew(classRef, _, _): PhpHaxeTypes.isRecordClass(classRef.get());
			case _: false;
		}
	}

	/**
		An argument without the conversion to `Null<T>` that Haxe adds for an
		optional parameter, when the value inside is the field's type in PHP.
		PhpTypeConversions has already refused one from a type that Haxe
		does not take for the field's.
	**/
	static function withoutNullCast(argument:TypedExpr, type:PhpRecordFieldType):TypedExpr {
		return switch (argument.expr) {
			case TCast(inner, null) if (sameRecordFieldType(inner.t, type)): inner;
			case _: argument;
		}
	}

	static function sameRecordFieldType(type:Type, expected:PhpRecordFieldType):Bool {
		return switch [PhpHaxeTypes.classify(type), expected] {
			case [HaxeString, RecordString] | [HaxeInt, RecordInt] | [HaxeBool, RecordBool]: true;
			case [_, RecordStringEnum(_, _) | RecordIntEnum(_, _)]:
				switch (PhpHaxeTypes.enumAbstract(type)) {
					case ClosedEnumAbstract(actual): PhpHaxeTypes.sameFieldType(actual, expected);
					case NotEnumAbstract | OpenEnumAbstract(_): false;
				}
			case _: false;
		}
	}

	function lowerRecordFieldValue(expression:TypedExpr, type:PhpRecordFieldType):PhpExpr {
		return switch (type) {
			case RecordString: lowerStringValue(expression);
			case RecordInt: lowerIntValue(expression);
			case RecordBool: lowerBoolValue(expression);
			case RecordStringEnum(_, _) | RecordIntEnum(_, _):
				if (!sameRecordFieldType(expression.t, type)) {
					Context.error("reflaxe.php gives an enum abstract field only a value of that enum abstract", expression.pos);
				}
				lowerEnumValue(expression);
		}
	}

	/**
		A value of a closed enum abstract (PhpHaxeTypes.enumAbstract): a
		record field of that type, or one of the abstract's constants. Haxe
		4.3.7 inlines a constant such as `Status.Draft` as a TCast of `"draft"`, an
		unchecked conversion of the literal; it is admitted only when the
		literal is one of the abstract's constants, so no other value can
		become one. The value is the PHP string or int itself.
	**/
	function lowerEnumValue(expression:TypedExpr):PhpExpr {
		final type = switch (PhpHaxeTypes.enumAbstract(expression.t)) {
			case ClosedEnumAbstract(closed): closed;
			case NotEnumAbstract | OpenEnumAbstract(_):
				Context.error("reflaxe.php supports enum abstract values only of an enum abstract over String or Int whose values are its constants",
					expression.pos);
				return PhpNull;
		};
		return switch (expression.expr) {
			case TLocal(variable) if (haxeLocals.exists(variable.id)): localValue(variable);
			case TField(receiver, FAnon(fieldRef)):
				PhpSemanticCapabilities.requireAdmitted(ClosedEnumRecordField);
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, type);
			case TField(receiver, FInstance(classRef, _, fieldRef)) if (PhpHaxeTypes.isRecordClass(classRef.get())):
				PhpSemanticCapabilities.requireAdmitted(ClosedEnumRecordField);
				lowerRecordFieldRead(expression, receiver, fieldRef.get().name, type);
			case TCast(_, null):
				final text = PhpHaxeTypes.enumStringConstant(expression);
				final number = PhpHaxeTypes.enumIntConstant(expression);
				switch (type) {
					case RecordStringEnum(_, values) if (text != null && values.contains(text)):
						PhpSemanticCapabilities.requireAdmitted(ClosedEnumRecordField);
						PhpString(text);
					case RecordIntEnum(_, values) if (number != null && values.contains(number)):
						PhpSemanticCapabilities.requireAdmitted(ClosedEnumRecordField);
						PhpInt(number);
					case _:
						Context.error("reflaxe.php converts a value to an enum abstract only when it is one of the abstract's constants", expression.pos);
						PhpNull;
				}
			case TMeta(_, inner) | TParenthesis(inner): lowerEnumValue(inner);
			case _:
				Context.error("reflaxe.php supports only a record field or a constant of an enum abstract as its value", expression.pos);
				PhpNull;
		}
	}

	/** Whether two values have the same closed enum abstract type, so `==` compares their PHP strings or ints. **/
	static function isEnumComparison(left:TypedExpr, right:TypedExpr):Bool {
		return switch [PhpHaxeTypes.enumAbstract(left.t), PhpHaxeTypes.enumAbstract(right.t)] {
			case [ClosedEnumAbstract(leftType), ClosedEnumAbstract(rightType)]: PhpHaxeTypes.sameFieldType(leftType, rightType);
			case _: false;
		}
	}

	/**
		A closed enum abstract value converted to its underlying String or
		Int, as Haxe 4.3.7 inlines the abstract's `toString() return this;`
		(a TCast of the value): the value itself.
	**/
	static function isEnumToUnderlying(expression:TypedExpr, underlying:PhpHaxeType):Null<TypedExpr> {
		return switch (expression.expr) {
			// The target is String or Int itself, never an abstract over it such as ServerMarkup.
			case TCast(inner, null) if (PhpHaxeTypes.exactCoreType(expression.t) == underlying):
				switch (PhpHaxeTypes.enumAbstract(inner.t)) {
					case ClosedEnumAbstract(RecordStringEnum(_, _)) if (underlying == HaxeString): inner;
					case ClosedEnumAbstract(RecordIntEnum(_, _)) if (underlying == HaxeInt): inner;
					case _: null;
				}
			case _: null;
		}
	}

	/**
		`record.field`, read from a local or from the result of a method: the PHP array entry under the field's name. Every
		record value has every field (PhpHaxeTypes.record admits no optional
		field), so the entry exists.
	**/
	static inline final RECORD_READ = "reflaxe.php reads record fields only from a local or from a method's result; an element of a list is such a local in a loop, such as for (card in cards)";

	function lowerRecordFieldRead(read:TypedExpr, receiver:TypedExpr, name:String, type:PhpRecordFieldType):PhpExpr {
		return switch (receiver.expr) {
			case TLocal(variable):
				switch (PhpHaxeTypes.record(variable.t)) {
					case Record(fields) if (fields.filter(field -> field.name == name
						&& PhpHaxeTypes.sameFieldType(field.type, type)).length == 1):
						PhpArrayRead(PhpVar(variable.name), PhpString(name));
					case _:
						Context.error(RECORD_READ, read.pos);
						PhpNull;
				}
			case TCall(target, arguments) if (PhpHaxeTypes.record(receiver.t).match(Record(_))):
				PhpArrayRead(lowerArrayCall(receiver, target, arguments), PhpString(name));
			case TArray(list, index) if (PhpHaxeTypes.record(receiver.t).match(Record(_)) && arrayDoc(list.t) != null):
				PhpArrayRead(lowerElement(receiver, list, index, HaxeOtherType), PhpString(name));
			case _ if (PhpFunctionShape.coalesce(receiver) != null && PhpHaxeTypes.record(receiver.t).match(Record(_))):
				PhpArrayRead(PhpParenthesized(lowerRecordValue(receiver, receiver.t)), PhpString(name));
			case TMeta(_, inner) | TParenthesis(inner): lowerRecordFieldRead(read, inner, name, type);
			case _:
				Context.error(RECORD_READ, read.pos);
				PhpNull;
		}
	}

	function lowerObjectValue(expression:TypedExpr):PhpExpr {
		return switch (expression.expr) {
			case TConst(TThis): PhpVar("this");
			case TLocal(variable) if (ownedClass(variable.t) != null): PhpVar(variable.name);
			case TNew(classRef, _, _) if (PhpHaxeTypes.isRecordClass(classRef.get())):
				Context.error("reflaxe.php builds a record class value only where the code asks for that class", expression.pos);
				PhpNull;
			case TNew(classRef, _, arguments) if (sources.owns(classRef.get().pos)):
				PhpSemanticCapabilities.requireAdmitted(SourceOwnedConstructorCall);
				PhpNew(className(classRef.get()), arguments.map(lowerStringValue));
			case TMeta(_, inner) | TParenthesis(inner): lowerObjectValue(inner);
			case _:
				Context.error("reflaxe.php supports only this, source-owned object locals, and source-owned construction", expression.pos);
				PhpNull;
		}
	}

	/**
		A record, or an anonymous structure that is not one: a type whose
		values reflaxe.php could only lower as records. A `@:structInit` class
		that breaks the record class rules is an ordinary class instead.
	**/
	static function isRecordType(type:Type):Bool {
		return switch (PhpHaxeTypes.record(type)) {
			case NotRecord: false;
			case RejectedRecord(_, _): !PhpHaxeTypes.isStructInitInstance(type);
			case Record(_): true;
		}
	}

	/** The source-owned class of an object type; null for any other type, a record class among them, whose values are PHP arrays. **/
	function ownedClass(type:Type):Null<ClassType> {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): final classType = classRef.get(); sources.owns(classType.pos) && !PhpHaxeTypes.isRecordClass(classType) ? classType : null;
			case _: null;
		}
	}

	static function isHaxeExceptionType(type:Type):Bool {
		return switch (TypeTools.follow(type)) {
			case TInst(classRef, _): isHaxeExceptionClass(classRef.get());
			case _: false;
		}
	}

	static function isHaxeExceptionClass(classType:ClassType):Bool {
		return classType.pack.join(".") == "haxe" && classType.name == "Exception";
	}

	function lowerApplicationBoolCall(call:TypedExpr, target:TypedExpr, arguments:Array<TypedExpr>):PhpExpr {
		standard.refuseOther(call);
		final lowered = PhpHaxeTypes.classify(call.t) == HaxeBool ? lowerApplicationCall(target, arguments) : null;
		if (lowered == null) {
			Context.error("reflaxe.php supports only source-owned Bool calls in the admitted semantic slice", call.pos);
			return PhpBool(false);
		}
		PhpSemanticCapabilities.requireAdmitted(StaticApplicationBoolCall);
		return lowered;
	}

	static function isNullLiteral(expression:TypedExpr):Bool {
		return switch (expression.expr) {
			case TConst(TNull): true;
			case TMeta(_, inner) | TParenthesis(inner): isNullLiteral(inner);
			case _: false;
		}
	}

	static function isIntType(type:Type):Bool {
		return PhpHaxeTypes.classify(type) == HaxeInt;
	}

	static function isExactBoolValue(expression:TypedExpr):Bool {
		return PhpHaxeTypes.classify(expression.t) == HaxeBool && !isNullLiteral(expression);
	}

	static function isExactIntValue(expression:TypedExpr):Bool {
		return isIntType(expression.t) && !isNullLiteral(expression);
	}

	static function isExactStringValue(expression:TypedExpr):Bool {
		return PhpHaxeTypes.classify(expression.t) == HaxeString && !isNullLiteral(expression);
	}

	function lowerIntCondition(expression:TypedExpr):PhpExpr {
		final found = standard.isThere(expression);
		if (found != null) {
			PhpSemanticCapabilities.requireAdmitted(StandardLibraryCall);
			return found;
		}
		return switch (expression.expr) {
			case TBinop(OpEq, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntEquality);
				equality("===", lowerIntValue(left), lowerIntValue(right));
			case TBinop(OpNotEq, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntInequality);
				equality("!==", lowerIntValue(left), lowerIntValue(right));
			case TBinop(OpLte, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntLessOrEqual);
				PhpBinop("<=", lowerIntValue(left), lowerIntValue(right));
			case TBinop(OpLt, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntLessThan);
				PhpBinop("<", lowerIntValue(left), lowerIntValue(right));
			case TBinop(OpGt, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntGreaterThan);
				PhpBinop(">", lowerIntValue(left), lowerIntValue(right));
			case TBinop(OpGte, left, right):
				PhpSemanticCapabilities.requireAdmitted(IntGreaterOrEqual);
				PhpBinop(">=", lowerIntValue(left), lowerIntValue(right));
			case TMeta(_, inner) | TParenthesis(inner): lowerIntCondition(inner);
			case _:
				Context.error("reflaxe.php supports only exact Int equality, inequality, and ordering conditions in the admitted semantic slice",
					expression.pos);
				PhpBool(false);
		}
	}

	function lowerCondition(expression:TypedExpr):{expression:PhpExpr, mappingKind:String} {
		return switch (expression.expr) {
			// Unwrap first. On a warm `haxe --wait` server, Haxe can hand back the
			// cached tree of an unchanged module, which has already been through
			// its filters and gains TParenthesis around `if` conditions. The Bool
			// catch-all below must not see the wrapper.
			case TMeta(_, inner) | TParenthesis(inner): lowerCondition(inner);
			case TBinop(OpEq | OpNotEq, left, right) if (isExactStringValue(left) && isExactStringValue(right)):
				final equal = switch (expression.expr) {
					case TBinop(OpEq, _, _): true;
					case _: false;
				};
				PhpSemanticCapabilities.requireAdmitted(equal ? StringEquality : StringInequality);
				{
					expression: stringEquality(expression, equal ? "===" : "!==", left, right),
					mappingKind: equal ? "if-string-equality" : "if-string-inequality"
				};
			case TBinop(OpEq | OpNotEq, left, right) if (isEnumComparison(left, right)):
				final equal = switch (expression.expr) {
					case TBinop(OpEq, _, _): true;
					case _: false;
				};
				{
					expression: equality(equal ? "===" : "!==", lowerEnumValue(left), lowerEnumValue(right)),
					mappingKind: equal ? "if-enum-equality" : "if-enum-inequality"
				};
			case TBinop(OpEq | OpNotEq | OpLt | OpLte | OpGt | OpGte, left, right) if (isIntType(left.t) && isIntType(right.t)):
				{
					expression: lowerIntCondition(expression),
					mappingKind: switch (expression.expr) {
						case TBinop(OpEq, _, _): "if-int-equality";
						case TBinop(OpNotEq, _, _): "if-int-inequality";
						case _: "if-int-ordering";
					}
				};
			case _ if (PhpHaxeTypes.classify(expression.t) == HaxeBool):
				PhpSemanticCapabilities.requireAdmitted(BoolCondition);
				{
					expression: lowerBoolValue(expression),
					mappingKind: "if-bool"
				};
			case _:
				Context.error("reflaxe.php supports only admitted Int, String, and Bool conditions", expression.pos);
				{expression: PhpBool(false), mappingKind: "if-unsupported"};
		}
	}

	function mapped(statement:PhpStmt, expression:TypedExpr, kind:String):PhpStmt {
		final info = Context.getPosInfos(expression.pos);
		final place = ":" + info.min + ":" + info.max;
		final earlier = statementIds.get(kind + place);
		final count = earlier == null ? 1 : earlier + 1;
		statementIds.set(kind + place, count);
		return PhpMapped(statement, range(expression.pos), "stmt:" + kind + (count == 1 ? "" : "-" + count) + place, true);
	}

	function mappedSpan(statement:PhpStmt, startExpression:TypedExpr, endExpression:TypedExpr, kind:String):PhpStmt {
		final start = Context.getPosInfos(startExpression.pos);
		final end = Context.getPosInfos(endExpression.pos);
		if (start.file != end.file || end.max < start.min) {
			Context.error("reflaxe.php cannot combine unrelated Haxe source positions", startExpression.pos);
		}
		final position = Context.makePosition({file: start.file, min: start.min, max: end.max});
		return PhpMapped(statement, range(position), "stmt:" + kind + ":" + start.min + ":" + end.max, true);
	}

	function unsupportedCall(expression:TypedExpr):PhpStmt {
		standard.refuseOther(expression);
		Context.error("reflaxe.php tracer supports a call as a statement only for a method of the program, Sys.println, or a typed @:phpGlobalFunction extern call with String or Int arguments",
			expression.pos);
		return PhpReturnVoid;
	}

	function unreachableMethod(functionData:ClassFuncData):PhpMethod {
		return new PhpMethod(memberVisibility, functionData.isStatic, false, PhpIdentifier.named(memberName(functionData.field)), [],
			range(functionData.field.pos), PhpVoidType, [], "method:unreachable:" + memberName(functionData.field));
	}

	function range(position:Position):PhpSourceRange {
		return mapSources ? sources.range(position) : sources.unmappedRange(position);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
	#end
}
