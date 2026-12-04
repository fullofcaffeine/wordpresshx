package reflaxe.php.compiler;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr.Binop;
import haxe.macro.Expr.Position;
import haxe.macro.Expr.Unop;
import haxe.macro.Type;
import haxe.macro.TypeTools;

/** The Haxe types that reflaxe.php lowers. **/
enum PhpHaxeType {
	HaxeVoid;
	HaxeInt;
	HaxeBool;
	HaxeString;
	HaxeNullableString;
	HaxeIntArray;
	HaxeStringArray;
	HaxeOtherType;
}

/** The type of a record field. **/
enum PhpRecordFieldType {
	RecordString;
	RecordInt;
	RecordBool;
}

/**
	One field of a record: its name and its type. A field of a record class
	may also have an initializer, a constant of the field's type, which is
	the field's value when a `@:structInit` literal leaves it out.
**/
typedef PhpRecordField = {
	final name:String;
	final type:PhpRecordFieldType;
	final initializer:Null<TypedExpr>;
}

/** What a type is as a record (see PhpHaxeTypes.record). **/
enum PhpRecordType {
	/** Neither an anonymous structure nor an instance of a `@:structInit` class. **/
	NotRecord;

	/** A record, with its fields in name order. **/
	Record(fields:Array<PhpRecordField>);

	/**
		An anonymous structure or `@:structInit` class that is not a record
		reflaxe.php admits, why, and the declaration at fault (null when none
		is more precise than the use).
	**/
	RejectedRecord(reason:String, field:Null<Position>);
}
#end

/**
	Recognizes the Haxe types that reflaxe.php lowers by their module and type
	path, never by their printed name.

	A typedef is followed to the type it names, so `typedef Count = Int` is an
	Int. A plain abstract is followed to its underlying type: one that is not a
	core type and declares nothing that runs code, so it has no methods, enum
	values, operator overloads (with or without a body), `@:from` or `@:to`
	functions, array access, or field resolution. Each value of a plain abstract
	is the underlying value at run time, and its `from` and `to` conversions are
	checks the typer makes without adding code. Every other abstract keeps its
	own identity, so `haxe.Int32`, `UInt`, enum abstracts, and abstracts with
	operators or methods are not treated as Int.
**/
class PhpHaxeTypes {
	#if macro
	/**
		Classifies a type without recursing into itself: the element of an
		`Array` and the inner type of `Null` are followed once and compared with
		`Int` and `String` directly. A recursive type such as
		`typedef Rec = Array<Rec>` therefore classifies as unsupported instead of
		looping. (`underlying` always ends: Haxe rejects typedef cycles and
		recursive abstract underlying types.)
	**/
	public static function classify(type:Type):PhpHaxeType {
		final followed = underlying(type);
		return if (isStdType(followed, "Void")) {
			HaxeVoid;
		} else if (isStdType(followed, "Int")) {
			HaxeInt;
		} else if (isStdType(followed, "Bool")) {
			HaxeBool;
		} else if (isString(followed)) {
			HaxeString;
		} else {
			switch (followed) {
				case TAbstract(_.get() => abstractType, [inner]) if (isTopLevel(abstractType, "StdTypes", "Null")
					&& isString(underlying(inner))):
					HaxeNullableString;
				case TInst(_.get() => classType, [element]) if (isTopLevel(classType, "Array", "Array")
					&& isStdType(underlying(element), "Int")):
					HaxeIntArray;
				case TInst(_.get() => classType, [element]) if (isTopLevel(classType, "Array", "Array") && isString(underlying(element))):
					HaxeStringArray;
				case _: HaxeOtherType;
			}
		}
	}

	/**
		Reads a type as a record: an anonymous structure, reached directly or
		through typedefs and plain abstracts, whose fields are all `final`,
		required, and `String`, `Int`, or `Bool` (each also through typedefs
		and plain abstracts), such as
		`typedef Card = {final title:String; final count:Int;}`. A structure
		that extends another (`{> Base, final count:Int;}` or
		`Base & {final count:Int;}`) is a record too: Haxe has already merged
		the fields, and each keeps the declaration it came from, so every
		field is checked the same way.

		An instance of a record class (see recordClass) is a record too. Haxe
		types it by its class, not by its fields.

		Fields are checked and returned in name order, so the first problem
		reported does not depend on the order Haxe keeps them in. A record is
		never `Null<T>`: like `Null<Int>`, `Null<Card>` is not followed, so it
		is not a record.
	**/
	public static function record(type:Type):PhpRecordType {
		final anonymous = switch (underlying(type)) {
			case TAnonymous(_.get() => value) if (isRecordStatus(value.status)): value;
			case TInst(_.get() => classType, _) if (classType.meta.has(":structInit")): return recordClass(classType);
			case _: return NotRecord;
		}
		if (anonymous.fields.length == 0) {
			return RejectedRecord("it has no fields", null);
		}
		final declared = anonymous.fields.copy();
		declared.sort((left, right) -> compareText(left.name, right.name));
		final fields:Array<PhpRecordField> = [];
		for (field in declared) {
			final problem = recordFieldProblem(field);
			final fieldType = recordFieldType(field.type);
			if (problem != null || fieldType == null) {
				return RejectedRecord(problem == null ? "field " + field.name + " has an unsupported type" : problem, field.pos);
			}
			fields.push({name: field.name, type: fieldType, initializer: null});
		}
		return Record(fields);
	}

	/**
		Reads a `@:structInit` class as a record class: a value that holds
		only final scalar fields, which reflaxe.php lowers like a record, to
		a PHP array keyed by field name, and never emits as a PHP class.

		The class is final, extends and implements nothing, has no type
		parameters and no static members, and keeps the constructor that
		`@:structInit` generates, which only sets the fields. Each field is
		public, final, and `String`, `Int`, or `Bool` (also through typedefs
		and plain abstracts), and its initializer, when it has one, is a
		constant: the value a literal that leaves the field out gives it.

		NotRecord for any other class, and a reason for a `@:structInit`
		class that breaks these rules. Only a record class gets this lowering;
		any other class, `@:structInit` or not, keeps the rules of ordinary
		classes, and is refused with the reason only where a method takes it
		as a parameter (PhpCompiler.rejectRecordParameterClasses).
	**/
	public static function recordClass(classType:ClassType):PhpRecordType {
		if (!classType.meta.has(":structInit")) {
			return NotRecord;
		}
		// Keyed by the declaration, which @:native does not rename.
		final declaration = Context.getPosInfos(classType.pos);
		final key = declaration.file + ":" + declaration.min;
		final known = recordClasses.get(key);
		if (known != null) {
			return known;
		}
		final read = readRecordClass(classType);
		recordClasses.set(key, read);
		return read;
	}

	/**
		What each `@:structInit` class is as a record class, read once per
		compilation. The constructor check reads the typed constructor body,
		which Haxe's filters later rewrite (they add the field initializers),
		so the classes are read while the program is lowered and the later
		phases (shouldGenerateClass, dependencies) reuse that answer.
	**/
	static var recordClasses:Map<String, PhpRecordType> = [];

	/** Whether a declaration is in the compilation's source root; every class counts until the compiler says. **/
	static var inSourceRoot:Position->Bool = _ -> true;

	/**
		Forgets what the previous compilation read, since a compilation server
		keeps macro statics between builds, and takes the source root of this
		one: a compilation server types a module outside it only once, so its
		constructor body is already filtered in later builds, and a record
		class declared there could read differently warm and cold.
	**/
	public static function forgetRecordClasses(owns:Position->Bool):Void {
		recordClasses = [];
		inSourceRoot = owns;
	}

	static function readRecordClass(classType:ClassType):PhpRecordType {
		final name = classType.name;
		final problem = if (!inSourceRoot(classType.pos)) {
			"class " + name + " is declared outside the source root; declare a record class in the source root, so every build reads it alike";
		} else if (classType.meta.has(":native")) {
			"class " + name + " is renamed with @:native, but a record class has no PHP class to rename";
		} else if (classType.isExtern || classType.isInterface) {
			"class " + name + " is extern";
		} else if (!classType.isFinal) {
			"class " + name + " is not final; declare it final, because a record class has no subclasses";
		} else if (classType.superClass != null || classType.interfaces.length != 0) {
			"class " + name + " extends or implements another type";
		} else if (classType.params.length != 0) {
			"class " + name + " has type parameters";
		} else if (!keepsGeneratedConstructor(classType)) {
			"class " + name + " declares its own constructor; a record class keeps the one @:structInit generates, which only sets its fields";
		} else if (classType.statics.get().length != 0) {"class "
			+ name
			+ " has the static member "
			+ classType.statics.get()[0].name + ", and a record class holds only final fields";
		} else {
			null;
		}
		if (problem != null) {
			return RejectedRecord(problem, classType.pos);
		}
		final declared = classType.fields.get().copy();
		if (declared.length == 0) {
			return RejectedRecord("class " + name + " has no fields", classType.pos);
		}
		declared.sort((left, right) -> compareText(left.name, right.name));
		final fields:Array<PhpRecordField> = [];
		for (field in declared) {
			final fieldProblem = recordClassFieldProblem(field);
			final fieldType = recordFieldType(field.type);
			if (fieldProblem != null || fieldType == null) {
				return RejectedRecord(fieldProblem == null ? "field " + field.name + " has an unsupported type" : fieldProblem, field.pos);
			}
			final initializer = field.expr();
			if (initializer != null && !isConstant(initializer, fieldType)) {
				return RejectedRecord("field "
					+ field.name
					+ " is initialized with an expression that is not a constant of its type; "
					+ "a record class field's initializer is its default, written as a literal",
					initializer.pos);
			}
			fields.push({name: field.name, type: fieldType, initializer: initializer});
		}
		return Record(fields);
	}

	/**
		Whether a `@:structInit` class keeps the constructor Haxe generates
		for it: one parameter per field, named after it, in declaration
		order, optional exactly for a field with an initializer, and a body
		that only stores each parameter in its field, in that order (behind
		`if (parameter != null)` for an optional one, so the initializer
		stays). reflaxe.php lowers a literal without running the constructor,
		so a body that does anything else, even one tagged
		`@:compilerGenerated`, would be dropped.
	**/
	static function keepsGeneratedConstructor(classType:ClassType):Bool {
		final constructor = classType.constructor;
		if (constructor == null || !constructor.get().meta.has(":compilerGenerated")) {
			return false;
		}
		// A method is no field the constructor sets; recordClass refuses it on its own.
		final fields = classType.fields.get().filter(field -> !field.kind.match(FMethod(_)));
		fields.sort((left, right) -> Context.getPosInfos(left.pos).min - Context.getPosInfos(right.pos).min);
		final body = constructor.get().expr();
		final generated = body == null ? null : switch (body.expr) {
			case TFunction(value): value;
			case _: null;
		}
		if (generated == null || generated.args.length != fields.length) {
			return false;
		}
		final statements = switch (generated.expr.expr) {
			case TBlock(values): values;
			case _: [generated.expr];
		}
		if (statements.length != fields.length) {
			return false;
		}
		for (index in 0...fields.length) {
			final field = fields[index];
			final argument = generated.args[index];
			final optional = field.expr() != null;
			if (argument.v.name != field.name || argument.value != null) {
				return false;
			}
			final stored = switch (statements[index].expr) {
				case TIf({expr: TBinop(OpNotEq, {expr: TLocal(checked)}, {expr: TConst(TNull)})}, assignment, null)
					if (optional && checked.id == argument.v.id):
					assignment;
				case _ if (!optional): statements[index];
				case _: return false;
			}
			if (!storesArgument(stored, field.name, argument.v.id)) {
				return false;
			}
		}
		return true;
	}

	/** `this.<field> = <argument>`, alone in a block or not. **/
	static function storesArgument(expression:TypedExpr, field:String, argument:Int):Bool {
		return switch (expression.expr) {
			case TBinop(OpAssign, {expr: TField({expr: TConst(TThis)}, FInstance(_, _, target))}, {expr: TLocal(value)}): target.get()
					.name == field && value.id == argument;
			case TBlock([inner]) | TParenthesis(inner): storesArgument(inner, field, argument);
			case _: false;
		}
	}

	/** True for an instance of a `@:structInit` class, through typedefs and plain abstracts but not `Null`. **/
	public static function isStructInitInstance(type:Type):Bool {
		return switch (underlying(type)) {
			case TInst(_.get() => classType, _): classType.meta.has(":structInit");
			case _: false;
		}
	}

	/** True for an instance of a record class that reflaxe.php admits. **/
	public static function isRecordClass(classType:ClassType):Bool {
		return recordClass(classType).match(Record(_));
	}

	/** The record class of a type, or null when it is not an instance of one (an anonymous structure, for one). **/
	public static function recordClassOf(type:Type):Null<ClassType> {
		return switch (underlying(type)) {
			case TInst(_.get() => classType, _) if (isRecordClass(classType)): classType;
			case _: null;
		}
	}

	/** Why a field of a `@:structInit` class cannot be a record class field, or null when it can. **/
	static function recordClassFieldProblem(field:ClassField):Null<String> {
		final name = field.name;
		return switch (field.kind) {
			case FMethod(_):
				"field " + name + " is a method, and a record class holds only final fields";
			case _ if (!field.isPublic):
				"field " + name + " is private, and every field of a record class is public";
			case FVar(AccNormal, AccCtor | AccNever) if (field.isFinal):
				recordFieldProblem(field);
			case FVar(AccNormal, _):
				"field " + name + " is not final; declare it final, because a record is read-only";
			case FVar(_, _):
				"field " + name + " has accessors, and a record holds only final fields";
		}
	}

	/** A literal of the record field type, as Haxe types a constant initializer (a negative Int is negated). **/
	static function isConstant(expression:TypedExpr, type:PhpRecordFieldType):Bool {
		return switch [expression.expr, type] {
			case [TParenthesis(inner) | TMeta(_, inner), _]: isConstant(inner, type);
			case [TConst(TString(_)), RecordString]: true;
			case [TConst(TInt(_)), RecordInt]: true;
			case [TUnop(OpNeg, false, {expr: TConst(TInt(_))}), RecordInt]: true;
			case [TConst(TBool(_)), RecordBool]: true;
			case _: false;
		}
	}

	/** The record field type of an admitted scalar, or null for any other type. **/
	static function recordFieldType(type:Type):Null<PhpRecordFieldType> {
		return switch (classify(type)) {
			case HaxeString: RecordString;
			case HaxeInt: RecordInt;
			case HaxeBool: RecordBool;
			case HaxeVoid | HaxeNullableString | HaxeIntArray | HaxeStringArray | HaxeOtherType: null;
		}
	}

	/**
		A structure written as a type: closed, an object literal's type, or
		one extending others. Not the statics of a class, enum, or abstract,
		and not an open structure still being inferred.
	**/
	static function isRecordStatus(status:AnonStatus):Bool {
		return switch (status) {
			case AClosed | AConst | AExtend(_): true;
			case _: false;
		}
	}

	/** True when two records have the same field names with the same types. **/
	public static function sameRecordFields(left:Array<PhpRecordField>, right:Array<PhpRecordField>):Bool {
		if (left.length != right.length) {
			return false;
		}
		for (index in 0...left.length) {
			if (left[index].name != right[index].name || left[index].type != right[index].type) {
				return false;
			}
		}
		return true;
	}

	static final RECORD_FIELD_NAME = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	/** Why a field cannot be a record field, or null when it can. A final class field is written in its constructor. **/
	static function recordFieldProblem(field:ClassField):Null<String> {
		final name = field.name;
		if (!RECORD_FIELD_NAME.match(name)) {
			return "field " + name + " is not named by a plain identifier";
		}
		if (field.meta.has(":optional")) {
			return "field " + name + " is optional, and a record field must always be present";
		}
		if (field.meta.has(":native")) {
			return "field " + name + " is renamed with @:native, and a record field's name is its key in the PHP array";
		}
		return switch (field.kind) {
			case FMethod(_):
				"field " + name + " is a method, and a record holds only final fields";
			case FVar(AccNormal, AccNever | AccCtor) if (field.isFinal):
				if (recordFieldType(field.type) != null) {
					null;
				} else if (classify(field.type) == HaxeNullableString) {
					"field " + name + " is Null<String>, and a record field cannot hold null";
				} else {
					"field " + name + " has type " + TypeTools.toString(field.type) + ", and a record field must be String, Int, or Bool";
				}
			case FVar(AccNormal, _):
				"field " + name + " is not final; declare it final, because a record is read-only";
			case FVar(_, _):
				"field " + name + " has accessors, and a record holds only final fields";
		}
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	/**
		True for `String` itself or a typedef of it. Unlike `classify`, this
		does not follow abstracts, even plain ones: an abstract over String is a
		distinct type whose values only its own code (or a macro) may create.
	**/
	public static function isStringOrTypedefOfString(type:Type):Bool {
		return switch (type) {
			case TMono(_.get() => bound) if (bound != null): isStringOrTypedefOfString(bound);
			case TLazy(resolve): isStringOrTypedefOfString(resolve());
			case TType(_.get() => definition, parameters):
				isStringOrTypedefOfString(TypeTools.applyTypeParameters(definition.type, definition.params, parameters));
			case _: isString(type);
		}
	}

	/** True for the parameterless core type `name` from StdTypes (Void, Int, Bool). **/
	static function isStdType(type:Type, name:String):Bool {
		return switch (type) {
			case TAbstract(_.get() => abstractType, []): isTopLevel(abstractType, "StdTypes", name);
			case _: false;
		}
	}

	static function isString(type:Type):Bool {
		return switch (type) {
			case TInst(_.get() => classType, []): isTopLevel(classType, "String", "String");
			case _: false;
		}
	}

	/** The Haxe spelling of an admitted type, for diagnostics. **/
	public static function describe(type:PhpHaxeType):String {
		return switch (type) {
			case HaxeVoid: "Void";
			case HaxeInt: "Int";
			case HaxeBool: "Bool";
			case HaxeString: "String";
			case HaxeNullableString: "Null<String>";
			case HaxeIntArray: "Array<Int>";
			case HaxeStringArray: "Array<String>";
			case HaxeOtherType: "unsupported type";
		}
	}

	/**
		Follows bound monomorphs, typedefs, and plain abstracts to the type a
		value has at run time. `TypeTools.follow` is not used because it also
		drops `Null<T>`, and `Null<String>` must stay distinct from `String`.
	**/
	static function underlying(type:Type):Type {
		return switch (type) {
			case TMono(_.get() => bound) if (bound != null): underlying(bound);
			case TLazy(resolve): underlying(resolve());
			case TType(_.get() => definition, parameters):
				underlying(TypeTools.applyTypeParameters(definition.type, definition.params, parameters));
			case TAbstract(_.get() => abstractType, parameters) if (isPlainAbstract(abstractType)):
				underlying(TypeTools.applyTypeParameters(abstractType.type, abstractType.params, parameters));
			case _: type;
		}
	}

	/**
		An abstract that adds no code of its own. Operators and array access are
		checked apart from the implementation class: an `@:op` declared without a
		body forwards to the underlying operator and does not appear among its
		fields. `@:from` and `@:to` functions always have a body, so they are
		statics of the implementation class and need no separate check.
	**/
	static function isPlainAbstract(abstractType:AbstractType):Bool {
		if (abstractType.meta.has(":coreType") || abstractType.binops.length != 0 || abstractType.unops.length != 0 || abstractType.array.length != 0
			|| abstractType.resolve != null || abstractType.resolveWrite != null) {
			return false;
		}
		if (abstractType.impl == null) {
			return true;
		}
		final implementation = abstractType.impl.get();
		return implementation.statics.get().length == 0 && implementation.fields.get().length == 0;
	}

	static function isTopLevel(type:BaseType, module:String, name:String):Bool {
		return type.pack.length == 0 && type.module == module && type.name == name;
	}
	#end
}
