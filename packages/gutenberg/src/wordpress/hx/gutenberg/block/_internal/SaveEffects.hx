package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;
import wordpress.hx.gutenberg.block._internal.InlineNumberTest;
import wordpress.hx.gutenberg.block._internal.LocalMembershipMap;

/** The code of a save view that the check reads after typing. */
private enum SaveCode {
	/** A static function named in the registration: its body after typing, inlined calls included. */
	StaticFunction(owner:Ref<ClassType>, field:Ref<ClassField>);

	/** A function written in the registration, typed where it is written. */
	Literal(code:TypedExpr);
}

/** The callbacks of a static block that the check reads. */
private enum Role {
	/** A save view, current or deprecated (`WPX6122`). */
	Save;

	/** A deprecation's `migrate` (`WPX6123`). */
	Migrate;

	/** A deprecation's `isEligible` (`WPX6123`). */
	Eligible;
}

/** One callback of a block: a save view, or a deprecation's `migrate` or `isEligible`. */
private typedef SaveRoot = {
	final label:String;
	final role:Role;
	final attributes:Array<BlockAttribute>;
	final code:SaveCode;
}

/** What a save view does besides reading its props and building markup. */
private enum Effect {
	WritesStatic(name:String);
	WritesOuterVariable(name:String);
	ReadsOuterVariable(name:String);
	WritesSharedField(name:String);
	ChangesShared(action:String);
	ReadsMutableStatic(name:String);
	ReadsChangeableStatic(name:String, type:String);
	ReadsStaticFunction(name:String);
	Random;
	Clock;
	Approximate(name:String);
	Hook(name:String);
	EditBlockProps(name:String);
	Store(name:String);
	Translation;
	Trace;
	Hidden(name:String);
	JavaScript;
	UnknownField(name:String);
	DynamicFunction(name:String);
	Interface(name:String);
	FunctionFromValue(name:String);
	OpaqueIterator(type:String);
	StringArrayMembership;
	OpaqueEither;
	UnprovedNumber;
	TextConversion(type:String);
	EnumText(type:String);
	EditorComponent(name:String);
	ClassValue(name:String);
	UncheckedConversion(from:String, to:String);
	Catch;
}

/** Where a value that the call made comes from. */
private enum Origin {
	/** An object literal, whose function fields are checked where they are written. */
	Literal;

	/** `new C(...)`: its methods are those of the class. */
	Made(owner:ClassType);
}

/** The state of one function being checked. */
private typedef Scope = {
	/** Locals declared in the function, in the functions written inside it included. */
	final declared:Map<Int, Bool>;

	/** Locals that only ever hold a value made during the call. */
	final fresh:Map<Int, Bool>;

	/** Local arrays of new records with no array aliases or element replacements. */
	final recordArrays:Map<Int, Bool>;

	/** Local string maps used only for membership tests and insertions. */
	final membershipMaps:Map<Int, Bool>;

	/** Every value assigned to each local. The function itself stands for an unknown parameter. */
	final values:Map<Int, Array<TypedExpr>>;

	/** The original WordPress callback parameter. Helpers receive arbitrary arguments. */
	final blockInput:Null<Int>;

	/** Whether `this` was made during the call: in a constructor run by `new`, or a method called on such a value. */
	final thisFresh:Bool;

	/** The class whose method this is, for `super`. */
	final owner:Null<ClassType>;

	/** How the save view reaches this function, as `calls \`Format.label\``. */
	final hops:Array<String>;
}

/**
	Refuses a save view that does more than read its props and build markup
	(`WPX6122`), and a deprecation's `migrate` that does more than read the
	old attributes, or `isEligible` that does more than read the attributes of
	the block comment (`WPX6123`).

	Why: WordPress stores the markup a static block's `save` returns, and
	checks each stored block by running `save` again and comparing. A save
	view that writes state, or reads anything but its props and values that
	cannot change, can return other markup the next time, and WordPress then
	reports the block as invalid. WordPress runs `migrate` each time it loads
	a block stored in a deprecated form, and `isEligible` each time it loads
	the block, so their results must depend only on their input too: the old
	attributes, and the attributes of the block comment
	(`CommentAttributes`). Gutenberg documents these
	callbacks as pure functions of their attributes; Haxe has no effect
	system to say so. One check covers the three.

	What: after typing, every function the save view can run is checked:
	the functions it calls, the components it renders, the functions it
	passes as values, the constructors of what it makes with `new` and the
	initializers of their fields, the initializers of the static fields it
	reads, the overrides of the methods it calls, the methods of a class
	instance it calls through a structure, the `hasNext` and `next` of the
	loops it runs, and the `toString` of the objects it turns into text,
	also the elements that `Array.join` joins. Property accessors,
	operator overloads, implicit conversions and `using` extensions are
	calls in the typed tree, and inline functions and macros are already
	expanded there, so they are checked as written. A function may write its
	own locals and the objects it made during the call (array and object
	literals, `new`, and the copies Array and String methods return), read
	its arguments, its locals and `static final` fields whose type cannot
	change, and call the project's Haxe functions that do the same, plus a
	fixed list of String, Array, Math, Std, StringTools and EReg functions
	of Haxe 4.3.7 and the save-side props of `@wordpress/block-editor`. Every
	other extern, JavaScript written as text, `trace`, a `dynamic`
	function, a call through an interface, a function held in a value the
	call did not make, and a loop over an iterator type is refused.

	How: one walk of the typed tree per function, memoized by function, by
	whether `this` was made during the call, and by which arguments were. A
	local is fresh when every value assigned to it is fresh (a greatest
	fixed point over the function's assignments). The builder types each
	save view once and registers the code it recorded here, so the check
	reads what runs. The first finding stops the compile, at the expression
	that has the effect, with the calls that lead there.

	Not covered: termination, exceptions, what the listed functions do
	beyond their specification, and code elsewhere that changes a value
	`save` reads through an unchecked conversion or reflection.
**/
class SaveEffects {
	/** Functions of a class that change nothing and return the same result for the same arguments, by class path. */
	static final PURE_STATIC = [
		"Std.string",
		"Std.int",
		"Std.parseInt",
		"String.fromCharCode",
		"StringTools.htmlEscape",
		"StringTools.htmlUnescape",
		"StringTools.trim",
		"StringTools.ltrim",
		"StringTools.rtrim",
		"StringTools.startsWith",
		"StringTools.endsWith",
		"StringTools.replace",
		"StringTools.lpad",
		"StringTools.rpad",
		"StringTools.isSpace",
		"StringTools.hex",
		"StringTools.fastCodeAt",
		"StringTools.unsafeCodeAt",
		"StringTools.isEof",
		"HxOverrides.substr",
		"HxOverrides.cca",
		"HxOverrides.indexOf",
		"HxOverrides.lastIndexOf",
		"HxOverrides.iter",
		"HxOverrides.keyValueIter",
		"Math.abs",
		"Math.ceil",
		"Math.floor",
		"Math.round",
		"Math.min",
		"Math.max",
		"Math.sqrt",
		"Math.fceil",
		"Math.ffloor",
		"Math.fround",
		"genes.react.internal.Jsx.__jsx",
		"genes.react.internal.Jsx.__frag",
		"genes.react.internal.Jsx.__hxxJsx",
		"genes.react.internal.Jsx.__hxxFrag",
		"genes.react.internal.Jsx.__hxxChildJsx",
		"genes.react.internal.Jsx.__hxxChildFrag",
		"wordpress.hx.gutenberg.block._internal.NativeUseBlockProps.save",
		"wordpress.hx.gutenberg.block._internal.NativeUseInnerBlocksProps.save",
		// The reads that `comment.name` of a `CommentAttributes` compiles to, in `isEligible`.
		"wordpress.hx.gutenberg.block._internal.CommentValues.string",
		"wordpress.hx.gutenberg.block._internal.CommentValues.int",
		"wordpress.hx.gutenberg.block._internal.CommentValues.float",
		"wordpress.hx.gutenberg.block._internal.CommentValues.bool",
		"wordpress.hx.gutenberg.block._internal.CommentValues.choice",
		"wordpress.hx.gutenberg.block._internal.CommentValues.choices",
		"wordpress.hx.gutenberg.block._internal.CommentValues.strings",
		"wordpress.hx.gutenberg.block._internal.CommentValues.ints",
		"wordpress.hx.gutenberg.block._internal.CommentValues.floats",
		"wordpress.hx.gutenberg.block._internal.CommentValues.bools"
	];

	/** Constants of an extern class that a save view may read. */
	static final CONSTANTS = ["Math.PI", "Math.NaN", "Math.POSITIVE_INFINITY", "Math.NEGATIVE_INFINITY"];

	/** Math functions whose results ECMAScript lets browsers approximate differently. */
	static final APPROXIMATE = [
		"Math.pow",
		"Math.exp",
		"Math.log",
		"Math.sin",
		"Math.cos",
		"Math.tan",
		"Math.asin",
		"Math.acos",
		"Math.atan",
		"Math.atan2"
	];

	/** Methods of the String and Array externs that change nothing, by class path and name. */
	static final PURE_METHODS = [
		"String.charAt",
		"String.charCodeAt",
		"String.indexOf",
		"String.lastIndexOf",
		"String.split",
		"String.substr",
		"String.substring",
		"String.toLowerCase",
		"String.toUpperCase",
		"String.toString",
		"String.startsWith",
		"String.endsWith",
		"String.includes",
		"String.replace",
		"Array.concat",
		"Array.copy",
		"Array.filter",
		"Array.indexOf",
		"Array.lastIndexOf",
		"Array.contains",
		"Array.includes",
		"Array.join",
		"Array.map",
		"Array.slice",
		"Array.toString",
		"Array.iterator",
		"Array.keyValueIterator"
	];

	/** Methods that change the array or regular expression they are called on: only one the call made. */
	static final CHANGING_METHODS = [
		"Array.push",
		"Array.pop",
		"Array.shift",
		"Array.unshift",
		"Array.sort",
		"Array.reverse",
		"Array.splice",
		"Array.insert",
		"Array.remove",
		"Array.resize",
		"EReg.match",
		"EReg.matched",
		"EReg.matchedLeft",
		"EReg.matchedRight",
		"EReg.matchedPos",
		"EReg.matchSub",
		"EReg.split",
		"EReg.replace",
		"EReg.map"
	];

	/** Functions whose result is a new array or string list. */
	static final FRESH_RESULTS = [
		"Array.concat",
		"Array.copy",
		"Array.filter",
		"Array.map",
		"Array.slice",
		"String.split",
		"EReg.split",
		"wordpress.hx.gutenberg.block._internal.CommentValues.choices",
		"wordpress.hx.gutenberg.block._internal.CommentValues.strings",
		"wordpress.hx.gutenberg.block._internal.CommentValues.ints",
		"wordpress.hx.gutenberg.block._internal.CommentValues.floats",
		"wordpress.hx.gutenberg.block._internal.CommentValues.bools"
	];

	/*
		One compile's state. A compile server resets only the statics that
		have an initializer, so each has one.
	 */
	static var roots:Array<SaveRoot> = [];
	static var classes:Array<ClassType> = [];
	static var checked:Map<String, Bool> = [];
	static var freshReturns:Map<String, Bool> = [];
	static var current:Null<SaveRoot> = null;

	/** Translations found, reported when the compile generates its output (`defer`). */
	static var deferred:Array<{final message:String; final position:Position;}> = [];

	/**
		Records the save view `view`, typed once by the builder, for the check
		after typing, and returns the expression to register: that same typed
		code, so that what runs is what the check reads. It must name a static
		Haxe function or be a function written in place: other expressions run
		once, when the block is registered, and may return a function that keeps
		state between saves.
	**/
	public static function record(view:TypedExpr, position:Position, block:String, deprecation:Null<String>, attributes:Array<BlockAttribute>):Expr {
		return add(view, position, Save, block, deprecation == null ? "" : ' of deprecation ${deprecation}', attributes);
	}

	/** Records the `migrate` of deprecation `version`, as `record` does a save view. */
	public static function recordMigration(view:TypedExpr, position:Position, block:String, version:String, attributes:Array<BlockAttribute>):Expr {
		return add(view, position, Migrate, block, ' of deprecation ${version}', attributes);
	}

	/** Records the `isEligible` of deprecation `version`, as `record` does a save view. */
	public static function recordEligibility(view:TypedExpr, position:Position, block:String, version:String):Expr {
		return add(view, position, Eligible, block, ' of deprecation ${version}', []);
	}

	static function add(view:TypedExpr, position:Position, role:Role, block:String, of:String, attributes:Array<BlockAttribute>):Expr {
		// The builder checked the visible signature. A conversion could hide
		// a different parameter type on the function WordPress actually calls.
		final typed = unwrap(view, false);
		final expression = {pos: position};
		final noun = callback(role);
		final example = switch role {
			case Save: "save: Views.save";
			case Migrate: "migrate: Views.migrate";
			case Eligible: "isEligible: Views.isEligible";
		};
		switch typed.expr {
			case TCast(_, _):
				fail(code(role),
					'The ${noun}${of} of `${block}` has a conversion that can hide its parameter type. Fix: Pass the function directly, as `${example}`.',
					expression.pos);
			case TField(_, FStatic(owner, field)) if (owner.get().isExtern || field.get().isExtern):
				fail(code(role),
					'The ${noun} `${path(owner.get())}.${field.get().name}`${of} is an extern function, whose code the compiler cannot see. Fix: Write the ${noun} as a Haxe function.',
					expression.pos);
			case TField(_, FStatic(owner, field)):
				final name = '${path(owner.get())}.${field.get().name}';
				switch field.get().kind {
					case FMethod(MethDynamic):
						fail(code(role),
							'The ${noun} `${name}`${of} is a `dynamic` function, which other code can replace. Fix: Remove `dynamic` from the function.',
							expression.pos);
					case FMethod(_):
						roots.push({
							label: 'The ${noun} `${name}`${of}',
							role: role,
							attributes: attributes,
							code: StaticFunction(owner, field)
						});
					case FVar(_, _):
						fail(code(role),
							'The ${noun}${of} of `${block}` is the static field `${name}`, whose function may keep state between ${calls(role)}. Fix: Pass a static function by name, as `${example}`.',
							expression.pos);
				}
			case TFunction(_):
				roots.push({
					label: 'The ${noun}${of} of `${block}`',
					role: role,
					attributes: attributes,
					code: Literal(typed)
				});
			case _:
				fail(code(role),
					'The ${noun}${of} of `${block}` is not a static function or a function written in place, so the compiler cannot see the code that runs. Fix: Pass a static function by name, as `${example}`.',
					expression.pos);
		}
		return Context.storeTypedExpr(view);
	}

	static function code(role:Role):String {
		return switch role {
			case Save: "WPX6122";
			case Migrate | Eligible: "WPX6123";
		};
	}

	/** The callback as the errors name it. */
	static function callback(role:Role):String {
		return switch role {
			case Save: "save view";
			case Migrate: "migration";
			case Eligible: "`isEligible` function";
		};
	}

	/** How often WordPress runs the callback, for state kept between runs. */
	static function calls(role:Role):String {
		return switch role {
			case Save: "saves";
			case Migrate | Eligible: "calls";
		};
	}

	/** Why the callback may only read its input. */
	static function reason(role:Role):String {
		return switch role {
			case Save: "WordPress runs a save view again to check each stored block, so it may only read its props and build markup.";
			case Migrate: "WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes.";
			case Eligible: "WordPress runs it each time it loads the block, so its answer may depend only on the attributes of the block comment.";
		};
	}

	/** After typing: checks every recorded save view, in registration order. */
	public static function check(types:Array<ModuleType>):Void {
		classes = [];
		for (type in types) {
			switch type {
				case TClassDecl(reference):
					classes.push(reference.get());
				case _:
			}
		}
		for (root in roots) {
			current = root;
			switch root.code {
				case StaticFunction(owner, field):
					final body = field.get().expr();
					if (body == null) {
						fail(code(root.role),
							'${root.label} has no code that the compiler can see. ${reason(root.role)} Fix: Write the ${callback(root.role)} as a Haxe function.',
							field.get().pos);
					} else {
						walkFunction(body, false, owner.get(), [], []);
					}
				case Literal(code):
					walkFunction(code, false, null, [], []);
			}
		}
		current = null;
		if (deferred.length > 0) {
			final first = deferred[0];
			Context.onGenerate(_ -> Context.error(first.message, first.position));
		}
	}

	static function walkFunction(body:TypedExpr, thisFresh:Bool, owner:Null<ClassType>, hops:Array<String>, freshParameters:Array<Bool>):Void {
		walk(body, scopeOf(body, thisFresh, owner, hops, freshParameters));
	}

	static function report(effect:Effect, scope:Scope, position:Position):Void {
		fail(code(current == null ? Save : current.role), message(effect, scope), position);
	}

	/**
		A translation, reported after every check that runs after typing. In a
		`WordPress.plugin` build, the project API refuses a translation written
		in a save view itself with its own code and fix (`WPHX7864`); Haxe runs
		the callbacks after typing in the reverse order of their registration,
		so this check would otherwise speak first. A translation that only this
		check finds, in a function that the save view calls, still fails the
		compile, before any output is written.
	**/
	static function defer(effect:Effect, scope:Scope, position:Position):Void {
		deferred.push({message: code(current == null ? Save : current.role) + ": " + message(effect, scope), position: position});
	}

	static function message(effect:Effect, scope:Scope):String {
		final root = current;
		final role = root == null ? Save : root.role;
		final label = root == null ? "A save view" : root.label;
		final chain = scope.hops.join("");
		final found = describe(effect, role);
		// What a save view keeps in an attribute that the edit view sets, a migration or isEligible derives from the old attributes.
		final fix = switch [role, effect] {
			case [
				Migrate,
				WritesStatic(_) | Random | Clock | Approximate(_) | Hook(_) | Store(_) | Hidden(_) | JavaScript
			]:
				"Compute the result from the old attributes only.";
			case [
				Eligible,
				WritesStatic(_) | Random | Clock | Approximate(_) | Hook(_) | Store(_) | Hidden(_) | JavaScript
			]:
				"Decide from the attributes of the block comment only.";
			case _: found.fix;
		};
		return '${label} ${chain}${found.what}. ${reason(role)} Fix: ${fix}';
	}

	static function describe(effect:Effect, role:Role):{final what:String; final fix:String;} {
		return switch effect {
			case WritesStatic(name):
				{what: 'writes the static field `${name}`', fix: "Keep the value in a block attribute that the edit view sets."};
			case WritesOuterVariable(name):
				{what: 'writes the variable `${name}`, which lives outside the function', fix: "Declare the variable inside the function."};
			case ReadsOuterVariable(name):
				{
					what: 'reads the variable `${name}`, which code outside the function can change',
					fix: switch role {
						case Save: "Write the save view as a static function, and read the value from `props.attributes`.";
						case Migrate: "Write it as a static function, and read the value from the old attributes.";
						case Eligible: "Write it as a static function, and read the value from the block comment.";
					}
				};
			case WritesSharedField(name):
				{
					what: 'writes the field `${name}` of an object that it did not make',
					fix: "Build a new object with the fields you need. An array copy still shares the original objects."
				};
			case ChangesShared(action):
				{what: '${action} that it did not make', fix: "Change a copy made in the function, such as `values.copy()`."};
			case ReadsMutableStatic(name):
				{
					what: 'reads the static variable `${name}`, which other code can change',
					fix: "Make it a `static final` of a type that cannot change, or a block attribute."
				};
			case ReadsChangeableStatic(name, type):
				{
					what: 'reads `${name}`, whose type `${type}` lets other code change it',
					fix: "Give it a type that cannot change, such as `haxe.ds.ReadOnlyArray<String>` for an array."
				};
			case ReadsStaticFunction(name):
				{
					what: 'calls the function that the static field `${name}` holds, which may keep state between ${calls(role)}',
					fix: "Call a static function by name."
				};
			case Random:
				{what: "calls `Math.random`", fix: "Choose the value in the edit view and keep it in a block attribute."};
			case Clock:
				{what: "reads the clock or the time zone (`Date`)", fix: "Store the date in a block attribute from the edit view."};
			case Approximate(name):
				{
					what: 'calls `${name}`, whose result can differ between browsers',
					fix: "Compute the value in the edit view and keep it in a block attribute."
				};
			case Hook(name):
				{what: 'calls the React hook `${name}`', fix: "Call hooks in the edit view; a save view only reads `props.attributes`."};
			case EditBlockProps(name):
				{what: 'calls `${name}`, a hook of the edit view', fix: "Use `BlockProps.save` or `InnerBlocksProps.save` in a save view."};
			case Store(name):
				{what: 'uses the data store function `${name}`', fix: "Read the store in the edit view and keep the value in a block attribute."};
			case Translation:
				{what: "translates its text", fix: "Make the text the default of a block attribute, and print that attribute in the save view."};
			case Trace:
				{what: "calls `trace`", fix: "Remove the `trace` call."};
			case Hidden(name):
				{what: 'calls `${name}`, whose code the compiler cannot see', fix: "Call it in the edit view and keep the result in a block attribute."};
			case JavaScript:
				{
					what: "runs JavaScript that the compiler cannot see, such as `js.Browser` or `js.Syntax`",
					fix: "Do it in the edit view, and keep the result in a block attribute."
				};
			case UnknownField(name):
				{what: 'uses the field `${name}` of a value whose type the compiler does not know', fix: "Give the value a type."};
			case DynamicFunction(name):
				{what: 'calls `${name}`, a `dynamic` function that other code can replace', fix: "Remove `dynamic` from the function."};
			case Interface(name):
				{what: 'calls `${name}` through an interface, so the compiler cannot tell which method runs', fix: "Call the method on a class type."};
			case FunctionFromValue(name):
				{
					what: 'uses the function `${name}` of a value that it did not make, so the compiler cannot tell which code runs',
					fix: "Call a named function instead."
				};
			case StringArrayMembership:
				{
					what: "calls `Lambda.has`, whose iterator the compiler cannot verify",
					fix: "Use `values.contains(text)` for an exact match in an `Array<String>`."
				};
			case OpaqueIterator(type):
				{what: 'loops over `${type}`, whose `next` the compiler cannot see', fix: "Loop over an `Array`."};
			case UnprovedNumber:
				{
					what: "tests a number whose conversion could run user code",
					fix: "Read a numeric attribute directly from the callback input, or use arithmetic on those numbers and literals."
				};
			case OpaqueEither:
				{
					what: "uses an `EitherType` that can hide an object behind a different type",
					fix: "Use a concrete type or handle each case of an enum with a `switch`."
				};
			case TextConversion(type):
				{what: 'turns a `${type}` into text, which runs code the compiler cannot follow', fix: "Build the text from its fields."};
			case EnumText(type):
				{
					what: 'turns a `${type}` into text, which runs code the compiler cannot follow',
					fix: "Write a `switch` that gives the text of each constructor."
				};
			case EditorComponent(name):
				{what: 'renders the editor component `<${name}>`', fix: "Use HTML elements and your own components in a save view."};
			case ClassValue(name):
				{
					what: 'uses the class `${name}` as a value, through which code can reach its fields by name',
					fix: "Call the class's functions by name."
				};
			case UncheckedConversion(from, to):
				{
					what: 'converts a `${from}` to `${to}` without a check, so the methods that run are not the ones the compiler reads',
					fix: "Remove the conversion, and use a value of the type."
				};
			case Catch:
				{
					what: "catches an exception, whose message and moment can differ between browsers",
					fix: "Check the value before using it, instead of catching the error."
				};
		};
	}

	/**
		The builder checked the callback parameter against the current or
		deprecated schema. Only trust a direct field of that input. An alias
		of the container can change its type arguments, and a private field
		of the class is absent from the object WordPress supplies. Genes
		reads the native property name while the schema keeps the Haxe name.
	**/
	static function inputAttribute(receiver:TypedExpr, field:ClassField, scope:Scope):Null<BlockAttribute> {
		if (current == null || scope.blockInput == null || !field.isPublic || emittedName(field) != field.name) {
			return null;
		}
		final input = switch [current.role, receiver.expr] {
			case [Save, TField({expr: TLocal(v)}, FInstance(owner, _, prop))]
				if (owner.get().module == "wordpress.hx.gutenberg.block.SaveProps" && prop.get().name == "attributes"): v;
			case [Migrate, TLocal(v)]: v;
			case _: return null;
		};
		if (input.id != scope.blockInput || scope.values.get(input.id).length != 1) {
			return null;
		}
		for (attribute in current.attributes) {
			if (attribute.name == field.name) {
				return attribute;
			}
		}
		return null;
	}

	static function numericAttribute(receiver:TypedExpr, field:ClassField, scope:Scope):Bool {
		final attribute = inputAttribute(receiver, field, scope);
		return attribute != null && (attribute.typeName == "integer" || attribute.typeName == "number");
	}

	/**
		Haxe inlines Lambda.map by assigning its input to an Iterable local.
		Genes uses an ArrayIterator when the actual value is an array. Only
		trust that dispatch for a single binding to a registered string array.
		The binding and loop body still go through the ordinary effect checks.
	**/
	static function iteratesInputArray(iterator:TypedExpr, scope:Scope):Bool {
		final local = switch iterator.expr {
			case TCall({expr: TField({expr: TLocal(v)}, FAnon(field))},
				[]) if (field.get().name == "iterator" && !v.isStatic && scope.declared.exists(v.id)): v;
			case _: return false;
		};
		switch local.t {
			case TType(owner, [item]) if (owner.get().module == "StdTypes" && owner.get().name == "Iterable" && isString(item)):
			case _:
				return false;
		}
		final attribute = switch scope.values.get(local.id) {
			case [{expr: TField(receiver, FInstance(_, _, field))}]: inputAttribute(receiver, field.get(), scope);
			case _: null;
		};
		return attribute != null && attribute.typeName == "array" && isStringArray(attribute.fieldType);
	}

	static function walk(expression:TypedExpr, scope:Scope):Void {
		if (opaqueEither(expression.t)) {
			report(OpaqueEither, scope, expression.pos);
		}
		switch expression.expr {
			case TIdent(name):
				report(name == "`trace" ? Trace : JavaScript, scope, expression.pos);
			case TLocal(v):
				// A static local is stored on the class and can retain a previous save's array.
				if (v.isStatic) {
					report(ReadsMutableStatic(v.name), scope, expression.pos);
				} else if (!scope.declared.exists(v.id)) {
					report(ReadsOuterVariable(StringTools.replace(v.name, "`", "")), scope, expression.pos);
				}
			case TBinop(OpAssign, target, value):
				write(target, scope, expression.pos);
				walk(value, scope);
			case TBinop(OpAssignOp(assigned), target, value):
				write(target, scope, expression.pos);
				walk(value, scope);
				if (assigned == OpAdd && isString(expression.t)) {
					text(value, scope);
				}
			case TUnop(OpIncrement | OpDecrement, _, target):
				write(target, scope, expression.pos);
			case TBinop(OpAdd, left, right) if (isString(expression.t)):
				walk(left, scope);
				walk(right, scope);
				text(left, scope);
				text(right, scope);
			case TField(receiver, access):
				switch receiver.expr {
					// A static field read through its class: the class itself is not a value here.
					case TTypeExpr(_):
					case _: walk(receiver, scope);
				}
				read(expression, receiver, access, scope);
			case TTypeExpr(module):
				report(ClassValue(switch module {
					case TClassDecl(reference): display(reference.get());
					case TEnumDecl(reference): path(reference.get());
					case TTypeDecl(reference): path(reference.get());
					case TAbstract(reference): path(reference.get());
				}), scope, expression.pos);
			case TArray(receiver, index) if (unknown(receiver.t)):
				report(UnknownField("[]"), scope, expression.pos);
			case TMeta(_, _) | TBlock(_):
				final input = numberTestInput(expression);
				if (input == null) {
					TypedExprTools.iter(expression, child -> walk(child, scope));
				} else {
					walk(input, scope);
					if (!blockNumber(input, scope.values, (receiver, field) -> numericAttribute(receiver, field, scope))) {
						report(UnprovedNumber, scope, input.pos);
					}
				}
			case TCast(inner, null) if (lies(inner, expression.t)):
				report(UncheckedConversion(TypeTools.toString(inner.t), TypeTools.toString(expression.t)), scope, expression.pos);
			case TTry(_, _):
				report(Catch, scope, expression.pos);
			case TCall(callee, arguments):
				call(expression, callee, arguments, scope);
			case TNew(owner, _, arguments):
				for (argument in arguments) {
					walk(argument, scope);
				}
				construct(owner.get(), arguments, scope, expression.pos);
			case TFor(_, iterator, body) if (iteratesInputArray(iterator, scope)):
				walk(body, scope);
			case TFor(_, iterator, body):
				walk(iterator, scope);
				walk(body, scope);
				loop(iterator, scope);
			case TFunction(code):
				// A function written here runs with the locals of the function around it.
				walk(code.expr, scope);
			case _:
				TypedExprTools.iter(expression, child -> walk(child, scope));
		}
	}

	/** A write: allowed to the function's own locals and to what the call made. */
	static function write(target:TypedExpr, scope:Scope, position:Position):Void {
		switch target.expr {
			case TLocal(v):
				if (v.isStatic) {
					report(WritesStatic(v.name), scope, position);
				} else if (!scope.declared.exists(v.id)) {
					report(WritesOuterVariable(StringTools.replace(v.name, "`", "")), scope, position);
				}
			case TField(_, FStatic(owner, field)):
				report(WritesStatic('${display(owner.get())}.${field.get().name}'), scope, position);
			case TField(receiver = {expr: TArray({expr: TLocal(list)}, _)}, FAnon(_)) if (scope.recordArrays.exists(list.id)):
				// Only the record itself is ours. Its fields may still refer to attributes.
				walk(receiver, scope);
			case TField(receiver, FInstance(_, _, field) | FAnon(field)):
				walk(receiver, scope);
				if (!madeHere(receiver, scope)) {
					report(WritesSharedField(field.get().name), scope, position);
				}
			case TArray(receiver, _) if (unknown(receiver.t)):
				report(UnknownField("[]"), scope, position);
			case TArray(receiver, index):
				walk(receiver, scope);
				walk(index, scope);
				if (!madeHere(receiver, scope)) {
					report(ChangesShared("writes an element of an array"), scope, position);
				}
			case TField(receiver, FDynamic(name)):
				walk(receiver, scope);
				report(UnknownField(name), scope, position);
			case TMeta(_, inner) | TParenthesis(inner):
				write(inner, scope, position);
			case _:
				report(UnknownField("written"), scope, position);
		}
	}

	static function read(expression:TypedExpr, receiver:TypedExpr, access:FieldAccess, scope:Scope):Void {
		switch access {
			case FStatic(owner, field):
				final c = owner.get();
				final f = field.get();
				final name = '${path(c)}.${f.name}';
				final shown = '${display(c)}.${f.name}';
				switch f.kind {
					case FMethod(_):
						// A function passed as a value, such as a callback: it may run, with any arguments.
						method(c, f, false, scope, 'passes `${display(c)}.${f.name}`', expression.pos, []);
					case FVar(readAccess, writeAccess):
						if (c.isExtern) {
							if (CONSTANTS.indexOf(name) < 0) {
								report(Hidden(shown), scope, expression.pos);
							}
						} else if (!f.isFinal && readAccess != AccInline && writeAccess != AccNever) {
							report(ReadsMutableStatic(shown), scope, expression.pos);
						} else {
							if (isFunction(f.type)) {
								report(ReadsStaticFunction(shown), scope, expression.pos);
							}
							if (!immutable(f.type, [])) {
								report(ReadsChangeableStatic(shown, TypeTools.toString(f.type)), scope, expression.pos);
							}
							final key = "init " + name;
							if (!checked.exists(key)) {
								checked.set(key, true);
								final initializer = f.expr();
								if (initializer != null) {
									walk(initializer, scopeOf(initializer, false, c, scope.hops.concat(['reads `${shown}`, whose initializer ']), []));
								}
							}
						}
				}
			case FInstance(_, _, field):
				if (isFunction(field.get().type) && !madeHere(receiver, scope)) {
					switch field.get().kind {
						case FVar(_, _):
							report(FunctionFromValue(field.get().name), scope, expression.pos);
						case FMethod(_):
					}
				}
			case FAnon(field):
				if (isFunction(field.get().type)) {
					member(receiver, field.get().name, scope, expression.pos);
				}
			case FClosure(owner, field):
				// A bound method passed as a value: it may run.
				if (owner != null) {
					instanceMethod(owner.c.get(), field.get(), madeHere(receiver, scope), scope, expression.pos, []);
				} else {
					// The method of a structure: of whichever value the structure is.
					member(receiver, field.get().name, scope, expression.pos);
				}
			case FDynamic("_hx_index") if (enumIndex(expression, receiver, scope)):
			case FDynamic(name):
				report(UnknownField(name), scope, expression.pos);
			case FEnum(_, _):
		}
	}

	/**
		Haxe 4.3.7 inlines `getIndex()` as an Int read of `_hx_index`, the
		discriminant Genes emits for Haxe enums. A nontrivial receiver can
		first be stored in an `EnumValue` temporary. Recover its concrete type
		only from a single known assignment. The walk still checks the receiver
		and initializer for effects. Externs have no guaranteed representation.
	**/
	static function enumIndex(expression:TypedExpr, receiver:TypedExpr, scope:Scope):Bool {
		switch Context.follow(expression.t) {
			case TAbstract(_.get() => {pack: [], name: "Int"}, []):
			case _:
				return false;
		}
		final value = switch [Context.follow(receiver.t), receiver.expr] {
			case [TAbstract(_.get() => {pack: [], name: "EnumValue"}, []), TLocal(v)]:
				final assigned = scope.values.get(v.id);
				if (assigned == null || assigned.length != 1) {
					return false;
				}
				assigned[0];
			case _: receiver;
		};
		return switch Context.follow(unwrap(value).t) {
			case TEnum(owner, _): !owner.get().isExtern;
			case _: false;
		};
	}

	static function call(expression:TypedExpr, callee:TypedExpr, arguments:Array<TypedExpr>, scope:Scope):Void {
		switch callee.expr {
			case TField(_, FStatic(owner, field)):
				final c = owner.get();
				final f = field.get();
				final name = '${path(c)}.${f.name}';
				if (StringTools.startsWith(name, "genes.react.internal.Jsx.") && arguments.length > 0) {
					markup(f.name, arguments, scope);
					return;
				}
				for (index => argument in arguments) {
					// `js.Syntax.construct(Array, n)`, which Haxe's inline Array code writes, names its class as a value.
					if (!(name == "js.Syntax.construct" && index == 0)) {
						walk(argument, scope);
					}
				}
				switch f.kind {
					case FVar(_, _):
						// A function held in a static field: the field is read, then its function runs.
						read(callee, callee, FStatic(owner, field), scope);
						report(ReadsStaticFunction('${display(c)}.${f.name}'), scope, expression.pos);
					case FMethod(_):
						staticCall(c, f, name, arguments, scope, expression.pos);
				}
			case TField(receiver, FInstance(owner, _, field)) | TField(receiver, FClosure({c: owner}, field)):
				walk(receiver, scope);
				for (argument in arguments) {
					walk(argument, scope);
				}
				final f = field.get();
				switch f.kind {
					case FVar(_, _):
						if (!madeHere(receiver, scope)) {
							report(FunctionFromValue(f.name), scope, expression.pos);
						}
					case FMethod(_):
						instanceCall(owner.get(), f, receiver, arguments, scope, expression.pos);
				}
			case TField(receiver, FAnon(field)):
				walk(receiver, scope);
				for (argument in arguments) {
					walk(argument, scope);
				}
				viaStructure(receiver, field.get().name, scope, expression.pos);
			case TField(receiver, FDynamic(name)):
				walk(receiver, scope);
				for (argument in arguments) {
					walk(argument, scope);
				}
				viaStructure(receiver, name, scope, expression.pos);
			case TConst(TSuper):
				for (argument in arguments) {
					walk(argument, scope);
				}
				final owner = scope.owner;
				final parent = owner == null || owner.superClass == null ? null : owner.superClass.t.get();
				if (parent != null) {
					construct(parent, arguments, scope, expression.pos);
				}
			case TIdent(name):
				report(name == "`trace" ? Trace : JavaScript, scope, callee.pos);
			case _:
				// A function in a local or an element: every function value is checked where it is written.
				if (!isFunction(callee.t)) {
					report(UnknownField("()"), scope, expression.pos);
				}
				walk(callee, scope);
				for (argument in arguments) {
					walk(argument, scope);
				}
		}
	}

	/** A JSX element: the tag runs as a component when it is a function; an extern class is an editor component. */
	static function markup(marker:String, arguments:Array<TypedExpr>, scope:Scope):Void {
		// `__hxxJsx` and `__hxxFrag` take a compile-time candidate first, which Genes drops from the output.
		final first = marker == "__hxxJsx" || marker == "__hxxFrag" ? 1 : 0;
		if (marker == "__frag" || marker == "__hxxFrag" || marker == "__hxxChildFrag" || arguments.length <= first) {
			for (index in first...arguments.length) {
				walk(arguments[index], scope);
			}
			return;
		}
		final tag = unwrap(arguments[first]);
		switch tag.expr {
			case TTypeExpr(TClassDecl(component)):
				report(EditorComponent(component.get().name), scope, tag.pos);
			case TField(_, FStatic(owner, field)):
				switch field.get().kind {
					case FVar(_, _):
						// A component held in a static field: read it, then refuse running what it holds.
						read(tag, tag, FStatic(owner, field), scope);
						report(ReadsStaticFunction('${display(owner.get())}.${field.get().name}'), scope, tag.pos);
					case FMethod(_):
						method(owner.get(), field.get(), false, scope, 'renders `<${field.get().name}>`', tag.pos, []);
				}
			case TConst(TString(_)):
				// An HTML element.
			case _:
				walk(arguments[first], scope);
		}
		for (index in first + 1...arguments.length) {
			walk(arguments[index], scope);
		}
	}

	/**
		Only suggest Array.contains for the standard Lambda.has call with
		a string array and a string. Other iterables may have no such method.
		A project can also declare its own Lambda on the class path.
	**/
	static function stringArraySearch(field:ClassField, arguments:Array<TypedExpr>):Bool {
		if (arguments.length != 2 || !isString(arguments[1].t) || !isStringArray(arguments[0].t)) {
			return false;
		}
		final root = Path.directory(Context.resolvePath("StdTypes.hx"));
		return Path.normalize(Context.getPosInfos(field.pos).file) == Path.join([root, "Lambda.hx"]);
	}

	static function isStringArray(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(owner, [item]): path(owner.get()) == "Array" && isString(item);
			case _: false;
		};
	}

	static function staticCall(c:ClassType, f:ClassField, name:String, arguments:Array<TypedExpr>, scope:Scope, position:Position):Void {
		// Arguments have already been checked. Report at the call, before following the iterator into Lambda.hx.
		if (name == "Lambda.has" && c.module == "Lambda" && stringArraySearch(f, arguments)) {
			report(StringArrayMembership, scope, position);
		}
		if (name == "js.Syntax.construct") {
			switch arguments.length == 0 ? null : unwrap(arguments[0]).expr {
				case TTypeExpr(TClassDecl(made)) if (path(made.get()) == "Array"):
					return;
				case TTypeExpr(TClassDecl(made)) if (path(made.get()) == "Date"):
					report(Clock, scope, position);
				case _:
					report(JavaScript, scope, position);
			}
		}
		if (name == "Math.random") {
			report(Random, scope, position);
		}
		if (APPROXIMATE.indexOf(name) >= 0) {
			report(Approximate(name), scope, position);
		}
		if (c.module == "wordpress.hx.gutenberg.react.Hooks") {
			report(Hook(f.name), scope, position);
		}
		if (name == "wordpress.hx.gutenberg.block._internal.NativeUseBlockProps.edit") {
			report(EditBlockProps("BlockProps.edit"), scope, position);
		}
		if (name == "wordpress.hx.gutenberg.block._internal.NativeUseInnerBlocksProps.edit") {
			report(EditBlockProps("InnerBlocksProps.edit"), scope, position);
		}
		if (StringTools.startsWith(c.module, "wordpress.hx.gutenberg.data.")) {
			report(Store(f.name), scope, position);
		}
		if (c.module == "wordpress.hx.gutenberg.i18n.I18n" && ["__", "_x", "_n", "_nx"].indexOf(f.name) >= 0) {
			defer(Translation, scope, position);
			return;
		}
		if (path(c) == "Date"
			|| StringTools.startsWith(name, "HxOverrides.date")
			|| name == "HxOverrides.strDate"
			|| name == "HxOverrides.now") {
			report(Clock, scope, position);
		}
		if (name == "haxe.Log.trace") {
			report(Trace, scope, position);
		}
		if (c.module == "js.Syntax") {
			report(JavaScript, scope, position);
		}
		if (name == "HxOverrides.remove") {
			if (arguments.length == 0 || !madeHere(arguments[0], scope)) {
				report(ChangesShared("removes an element from an array"), scope, position);
			}
			return;
		}
		if (PURE_STATIC.indexOf(name) >= 0 && c.module == path(c)) {
			if (name == "Std.string" && arguments.length == 1) {
				text(arguments[0], scope);
			}
			return;
		}
		switch f.kind {
			case FMethod(MethDynamic):
				report(DynamicFunction('${display(c)}.${f.name}'), scope, position);
			case _:
				method(c, f, false, scope, 'calls `${display(c)}.${f.name}`', position, freshness(arguments, scope));
		}
	}

	static function instanceCall(c:ClassType, f:ClassField, receiver:TypedExpr, arguments:Array<TypedExpr>, scope:Scope, position:Position):Void {
		final name = '${path(c)}.${f.name}';
		if (c.isInterface) {
			// The receiver and arguments have already been checked. Only these
			// locals have every use accounted for by localMembershipMap.
			switch receiver.expr {
				case TCast({expr: TLocal(v)}, null) if (scope.membershipMaps.exists(v.id)):
					return;
				case _:
			}
			report(Interface('${display(c)}.${f.name}'), scope, position);
		}
		if (path(c) == "Date") {
			report(Clock, scope, position);
		}
		if (CHANGING_METHODS.indexOf(name) >= 0) {
			if (!madeHere(receiver, scope)) {
				report(ChangesShared('calls `${name}` on ${path(c) == "EReg" ? "a regular expression" : "an array"}'), scope, position);
			}
			return;
		}
		if (name == "Array.join" || name == "Array.toString") {
			// JavaScript turns each element into text.
			textOfType(elementType(receiver.t), false, scope, position);
		}
		if (PURE_METHODS.indexOf(name) >= 0) {
			return;
		}
		switch f.kind {
			case FMethod(MethDynamic):
				report(DynamicFunction(name), scope, position);
			case _:
		}
		instanceMethod(c, f, madeHere(receiver, scope), scope, position, freshness(arguments, scope));
	}

	/** A method run on an instance: its own code, and that of every override in the program, since the instance may be of a subclass. */
	static function instanceMethod(c:ClassType, f:ClassField, receiverFresh:Bool, scope:Scope, position:Position, freshParameters:Array<Bool>):Void {
		if (c.isInterface) {
			report(Interface('${display(c)}.${f.name}'), scope, position);
		}
		method(c, f, receiverFresh, scope, 'calls `${display(c)}.${f.name}`', position, freshParameters);
		if (c.isFinal || f.isFinal) {
			return;
		}
		for (candidate in classes) {
			if (inherits(candidate, c)) {
				for (overriding in candidate.fields.get()) {
					if (overriding.name == f.name || emittedName(overriding) == emittedName(f)) {
						method(candidate, overriding, receiverFresh, scope, 'calls `${display(candidate)}.${f.name}`', position, freshParameters);
					}
				}
			}
		}
	}

	/** A call through a structure: a method of the value's own class after an unchecked conversion, or a function of an object the call made. */
	static function viaStructure(receiver:TypedExpr, name:String, scope:Scope, position:Position):Void {
		final underlying = convertedFrom(receiver);
		if (underlying != null) {
			final id = '${path(underlying.owner)}.${name}';
			if (CHANGING_METHODS.indexOf(id) >= 0) {
				if (!madeHere(underlying.value, scope)) {
					report(ChangesShared('calls `${id}` on an array'), scope, position);
				}
				return;
			}
			if (id == "Array.join" || id == "Array.toString") {
				textOfType(elementType(underlying.value.t), false, scope, position);
			}
			if (PURE_METHODS.indexOf(id) >= 0) {
				return;
			}
			report(Hidden(id), scope, position);
		}
		member(receiver, name, scope, position);
	}

	/**
		The function `name` of a value seen through a structure, read or called.
		The value must be one the call made: an object literal, whose function
		fields are checked where they are written, or `new C(...)`, whose method
		of that name is checked.
	**/
	static function member(receiver:TypedExpr, name:String, scope:Scope, position:Position):Void {
		final found = origins(receiver, scope, []);
		if (found == null) {
			report(FunctionFromValue(name), scope, position);
			return;
		}
		for (origin in found) {
			switch origin {
				case Literal:
				case Made(owner):
					final field = findField(owner, name);
					if (field == null) {
						report(FunctionFromValue(name), scope, position);
					} else {
						switch field.field.kind {
							case FMethod(_):
								instanceMethod(field.owner, field.field, true, scope, position, []);
							case FVar(_, _):
								// A function field of an object the call made: written by its constructor or by the call, which are checked.
						}
					}
			}
		}
	}

	/** Where every value of `value` comes from, or null when one is not an object the call made. */
	static function origins(value:TypedExpr, scope:Scope, seen:Array<Int>):Null<Array<Origin>> {
		return switch value.expr {
			case TObjectDecl(_): [Literal];
			case TNew(owner, _, _): [Made(owner.get())];
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null): origins(inner, scope, seen);
			case TBlock(values) if (values.length > 0): origins(values[values.length - 1], scope, seen);
			case TIf(_, yes, no) if (no != null): final first = origins(yes, scope,
					seen); final second = origins(no, scope, seen); first == null || second == null ? null : first.concat(second);
			case TLocal(v):
				if (seen.indexOf(v.id) >= 0) {
					[];
				} else {
					final assigned = scope.values.get(v.id);
					if (assigned == null || assigned.length == 0) {
						null;
					} else {
						var all:Null<Array<Origin>> = [];
						for (entry in assigned) {
							final found = origins(entry, scope, seen.concat([v.id]));
							all = all == null || found == null ? null : all.concat(found);
						}
						all;
					}
				}
			case _: null;
		};
	}

	/** For each argument, whether the call made it: the callee may then change it. */
	static function freshness(arguments:Array<TypedExpr>, scope:Scope):Array<Bool> {
		return [for (argument in arguments) madeHere(argument, scope)];
	}

	static function elementType(type:Type):Type {
		return switch Context.follow(type) {
			case TInst(_, [element]): element;
			case _: type;
		};
	}

	/**
		`new C(...)`: the constructor runs with a `this` the call made, after the
		initializers of the instance fields of `C` and of the classes it
		extends, which Haxe moves into the constructor after typing.
	**/
	static function construct(c:ClassType, arguments:Array<TypedExpr>, scope:Scope, position:Position):Void {
		final name = path(c);
		if (name == "Array" || name == "EReg") {
			return;
		}
		if (name == "Date") {
			report(Clock, scope, position);
		}
		if (c.isExtern) {
			report(Hidden('new ${name}'), scope, position);
		}
		var owner:Null<ClassType> = c;
		while (owner != null) {
			final declaring = owner;
			for (field in declaring.fields.get()) {
				switch field.kind {
					case FVar(_, _):
						final key = 'field ${path(declaring)}.${field.name}';
						final initializer = field.expr();
						if (initializer != null && !checked.exists(key)) {
							checked.set(key, true);
							walk(initializer,
								scopeOf(initializer, true, declaring,
									scope.hops.concat(['makes a `${name}`, whose field `${field.name}` starts with code that ']), []));
						}
					case FMethod(_):
				}
			}
			owner = owner.superClass == null ? null : owner.superClass.t.get();
		}
		owner = c;
		while (owner != null) {
			final constructor = owner.constructor;
			if (constructor != null) {
				method(owner, constructor.get(), true, scope, 'makes a `${name}`, whose constructor', position, freshness(arguments, scope));
				return;
			}
			owner = owner.superClass == null ? null : owner.superClass.t.get();
		}
	}

	/** `for (x in iterator)` calls `iterator.hasNext()` and `iterator.next()`, which the typed tree does not show. */
	static function loop(iterator:TypedExpr, scope:Scope):Void {
		switch Context.follow(iterator.t) {
			case TInst(reference, _) if (!reference.get().isExtern && !reference.get().isInterface && !isTypeParameter(reference.get())):
				final c = reference.get();
				for (name in ["hasNext", "next"]) {
					final f = findField(c, name);
					if (f == null) {
						report(OpaqueIterator(TypeTools.toString(iterator.t)), scope, iterator.pos);
					} else {
						instanceMethod(f.owner, f.field, madeHere(iterator, scope), scope, iterator.pos, []);
					}
				}
			case _:
				report(OpaqueIterator(TypeTools.toString(iterator.t)), scope, iterator.pos);
		}
	}

	/** A value joined to a string, or passed to `Std.string`: an object's conversion runs its `toString`. */
	static function text(value:TypedExpr, scope:Scope):Void {
		textOfType(value.t, madeHere(value, scope), scope, value.pos);
	}

	/** Text of a value of `type`: basic values as they are, an array by its elements, an object by its `toString`. */
	static function textOfType(type:Type, fresh:Bool, scope:Scope, position:Position):Void {
		final followed = Context.followWithAbstracts(type);
		if (basic(followed)) {
			return;
		}
		switch followed {
			case TAbstract(reference, [inner]) if (path(reference.get()) == "Null"):
				textOfType(inner, fresh, scope, position);
				return;
			case TInst(reference, [element]) if (path(reference.get()) == "Array"):
				textOfType(element, false, scope, position);
				return;
			case TInst(reference, _) if (!reference.get().isExtern && !reference.get().isInterface && !isTypeParameter(reference.get())):
				final found = findField(reference.get(), "toString");
				if (found != null) {
					instanceMethod(found.owner, found.field, fresh, scope, position, []);
					return;
				}
			case TEnum(_, _):
				report(EnumText(TypeTools.toString(type)), scope, position);
				return;
			case _:
		}
		report(TextConversion(TypeTools.toString(type)), scope, position);
	}

	static function isTypeParameter(c:ClassType):Bool {
		return switch c.kind {
			case KTypeParameter(_): true;
			case _: false;
		};
	}

	/** Checks one function, once per function and kind of `this`. */
	static function method(c:ClassType, f:ClassField, thisFresh:Bool, scope:Scope, hop:String, position:Position, freshParameters:Array<Bool>):Void {
		final name = '${path(c)}.${f.name}';
		final shown = '${display(c)}.${f.name}';
		if ((PURE_STATIC.indexOf(name) >= 0 || PURE_METHODS.indexOf(name) >= 0) && c.module == path(c)) {
			return;
		}
		if (c.isExtern) {
			report(Hidden(shown), scope, position);
		}
		switch f.kind {
			case FMethod(MethDynamic):
				report(DynamicFunction(shown), scope, position);
			case _:
		}
		final key = name + (thisFresh ? " new" : "") + " " + [for (fresh in freshParameters) fresh ? "1" : "0"].join("");
		if (checked.exists(key)) {
			return;
		}
		checked.set(key, true);
		final body = f.expr();
		if (body == null) {
			if (f.isAbstract) {
				// An abstract method has no code of its own: instanceMethod reads every override.
				return;
			}
			report(Hidden(shown), scope, position);
			return;
		}
		walkFunction(body, thisFresh, c, scope.hops.concat([StringTools.endsWith(hop, "constructor") ? hop + " " : hop + ", which "]), freshParameters);
	}

	/** A literal whose only parameter always comes from one explicit array argument. */
	static function arrayFunction(value:TypedExpr):Null<TFunc> {
		return switch value.expr {
			case TParenthesis(inner): arrayFunction(inner);
			case TFunction(code) if (code.args.length == 1 && code.args[0].value == null):
				switch Context.follow(value.t) {
					case TFun([{opt: false, t: Context.follow(_) => TInst(owner, [_])}], _) if (path(owner.get()) == "Array"): code;
					case _: null;
				}
			case _: null;
		};
	}

	/**
		Only direct calls in the enclosing function account for all inputs.
		A write, alias or capture leaves the literal with unknown callers.
		Inspect the arguments too, even in a direct call.
	**/
	static function localArrayInputs(body:TypedExpr, local:TVar):Array<TypedExpr> {
		final inputs = [];
		var directOnly = true;
		function visit(expression:TypedExpr, nested:Bool):Void {
			if (!directOnly) {
				return;
			}
			switch expression.expr {
				case TCall({expr: TLocal(v)}, [input]) if (!nested && v.id == local.id):
					inputs.push(input);
					visit(input, false);
				case TLocal(v) if (v.id == local.id):
					directOnly = false;
				case TFunction(code):
					visit(code.expr, true);
				case _:
					TypedExprTools.iter(expression, child -> visit(child, nested));
			}
		}
		visit(body, false);
		return directOnly ? inputs : [];
	}

	/**
		Haxe lowers a comprehension to an empty array, the code filling it,
		and that same array. Require every use during construction to push a
		record literal. Neither a shallow copy nor a borrowed record qualifies.
	**/
	static function buildsRecords(value:TypedExpr):Bool {
		return switch value.expr {
			case TBlock([{expr: TVar(list, {expr: TArrayDecl([])})}, fill, {expr: TLocal(result)}]) if (!list.isStatic && list.id == result.id):
				var pushed = false;
				var safe = true;
				function visit(expression:TypedExpr):Void {
					switch expression.expr {
						case TCall({expr: TField({expr: TLocal(v)}, FInstance(owner, _, field))}, [record = {expr: TObjectDecl(_)}])
							if (v.id == list.id && path(owner.get()) == "Array" && field.get().name == "push"):
							pushed = true;
							visit(record);
						case TLocal(v) if (v.id == list.id):
							safe = false;
						case _:
							TypedExprTools.iter(expression, visit);
					}
				}
				visit(fill);
				safe && pushed;
			case _: false;
		};
	}

	/** The finished list may be indexed or measured, never passed on or used to replace an element. */
	static function onlyReadsSlots(body:TypedExpr, list:TVar):Bool {
		var safe = true;
		function slot(target:TypedExpr):Bool {
			return switch unwrap(target).expr {
				case TArray({expr: TLocal(v)}, _): v.id == list.id;
				case _: false;
			};
		}
		function visit(expression:TypedExpr):Void {
			if (!safe) {
				return;
			}
			switch expression.expr {
				case TBinop(OpAssign | OpAssignOp(_), target, _) | TUnop(OpIncrement | OpDecrement, _, target) if (slot(target)):
					safe = false;
				case TArray({expr: TLocal(v)}, index) if (v.id == list.id):
					visit(index);
				case TField({expr: TLocal(v)}, FInstance(owner, _, _.get() => {name: "length"})) if (v.id == list.id && path(owner.get()) == "Array"):
					// Reading the length does not expose the array.
				case TLocal(v) if (v.id == list.id):
					safe = false;
				case _:
					TypedExprTools.iter(expression, visit);
			}
		}
		visit(body);
		return safe;
	}

	static function scopeOf(body:TypedExpr, thisFresh:Bool, owner:Null<ClassType>, hops:Array<String>, freshParameters:Array<Bool>):Scope {
		final declared:Map<Int, Bool> = [];
		final membershipMaps:Map<Int, Bool> = [];
		final recordArrays:Map<Int, Bool> = [];
		final values:Map<Int, Array<TypedExpr>> = [];
		function assign(v:TVar, value:Null<TypedExpr>):Void {
			if (!values.exists(v.id)) {
				values.set(v.id, []);
			}
			if (value != null) {
				values.get(v.id).push(value);
			}
		}
		// Keep each literal's body as the search boundary for helpers declared inside it.
		function collect(expression:TypedExpr, enclosing:TypedExpr):Void {
			switch expression.expr {
				case TVar(v, value):
					declared.set(v.id, true);
					assign(v, value);
					if (value != null && !v.isStatic && localMembershipMap(enclosing, v, value)) {
						membershipMaps.set(v.id, true);
					}
					if (value != null && !v.isStatic && buildsRecords(value) && onlyReadsSlots(enclosing, v)) {
						recordArrays.set(v.id, true);
					}
					final literal = value == null || v.isStatic ? null : arrayFunction(value);
					if (literal != null) {
						final inputs = localArrayInputs(enclosing, v);
						if (inputs.length > 0) {
							final parameter = literal.args[0].v;
							declared.set(parameter.id, true);
							for (input in inputs) {
								assign(parameter, input);
							}
							// The ordinary traversal still collects each argument at its call.
							collect(literal.expr, literal.expr);
							return;
						}
					}
				case TCall(callee, [input]):
					final literal = arrayFunction(callee);
					if (literal != null) {
						// Seed the same assignment analysis as a local initialized with input.
						// Collect both sides so any later assignment can still revoke freshness.
						final parameter = literal.args[0].v;
						declared.set(parameter.id, true);
						assign(parameter, input);
						collect(input, enclosing);
						collect(literal.expr, literal.expr);
						return;
					}
				case TFunction(code):
					for (argument in code.args) {
						declared.set(argument.v.id, true);
						// Other literals can run with arguments we did not see.
						assign(argument.v, expression);
					}
					collect(code.expr, code.expr);
					return;
				case TFor(v, _, _):
					declared.set(v.id, true);
					assign(v, expression);
				case TTry(_, catches):
					for (entry in catches) {
						declared.set(entry.v.id, true);
						assign(entry.v, expression);
					}
				case TBinop(OpAssign, {expr: TLocal(v)}, value):
					assign(v, value);
				case TBinop(OpAssignOp(_), {expr: TLocal(v)}, _) | TUnop(OpIncrement | OpDecrement, _, {expr: TLocal(v)}):
					assign(v, expression);
				case _:
			}
			TypedExprTools.iter(expression, child -> collect(child, enclosing));
		}
		switch body.expr {
			case TFunction(code):
				// The function's own parameters: one holds what the caller made when the caller says so.
				for (index => argument in code.args) {
					declared.set(argument.v.id, true);
					final made = index < freshParameters.length && freshParameters[index];
					assign(argument.v, made ? {expr: TArrayDecl([]), pos: body.pos, t: argument.v.t} : body);
				}
				collect(code.expr, code.expr);
			case _:
				collect(body, body);
		}
		final fresh:Map<Int, Bool> = [];
		for (id => assigned in values) {
			fresh.set(id, assigned.length > 0);
		}
		// Greatest fixed point: a local stops being fresh while one of its values is not.
		var changed = true;
		while (changed) {
			changed = false;
			for (id => assigned in values) {
				if (fresh.get(id)) {
					for (value in assigned) {
						if (!isFresh(value, fresh)) {
							fresh.set(id, false);
							changed = true;
							break;
						}
					}
				}
			}
		}
		return {
			declared: declared,
			membershipMaps: membershipMaps,
			recordArrays: recordArrays,
			fresh: fresh,
			values: values,
			blockInput: switch body.expr {
				case TFunction({args: [argument]}) if (hops.length == 0): argument.v.id;
				case _: null;
			},
			thisFresh: thisFresh,
			owner: owner,
			hops: hops
		};
	}

	/** Whether `value` is always made during the call. */
	static function isFresh(value:TypedExpr, fresh:Map<Int, Bool>):Bool {
		return switch value.expr {
			case TArrayDecl(_) | TObjectDecl(_) | TNew(_, _, _): true;
			// A static local keeps its initializer across saves, even when it starts as [].
			case TLocal(v): !v.isStatic && fresh.get(v.id) == true;
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null): isFresh(inner, fresh);
			case TBlock(values): values.length > 0 && isFresh(values[values.length - 1], fresh);
			case TIf(_, yes, no): no != null && isFresh(yes, fresh) && isFresh(no, fresh);
			case TCall({expr: TField(_, FStatic(owner, field))}, arguments):
				final name = '${path(owner.get())}.${field.get().name}';
				if (name == "js.Syntax.construct") {
					arguments.length > 0
					&& switch unwrap(arguments[0]).expr {
						case TTypeExpr(TClassDecl(made)): path(made.get()) == "Array";
						case _: false;
					};
				} else {
					FRESH_RESULTS.indexOf(name) >= 0 || returnsFresh(owner.get(), field.get())
					;
				}
			case TCall({expr: TField(_, FInstance(owner, _, field))}, _):
				FRESH_RESULTS.indexOf('${path(owner.get())}.${field.get().name}') >= 0;
			case TCall({expr: TField(receiver, FAnon(field))}, _): final underlying = convertedFrom(receiver); underlying != null && FRESH_RESULTS.indexOf('${path(underlying.owner)}.${field.get().name}') >= 0;
			case _: false;
		};
	}

	/** Whether every value a project function returns is made during the call. */
	static function returnsFresh(c:ClassType, f:ClassField):Bool {
		final key = '${path(c)}.${f.name}';
		final known = freshReturns.get(key);
		if (known != null) {
			return known;
		}
		// While the function is being read, as for a recursive call: not fresh.
		freshReturns.set(key, false);
		final body = c.isExtern ? null : f.expr();
		if (body == null) {
			return false;
		}
		final scope = scopeOf(body, false, c, [], []);
		var all = true;
		var any = false;
		function returns(expression:TypedExpr):Void {
			switch expression.expr {
				case TReturn(value):
					any = true;
					if (value == null || !isFresh(value, scope.fresh)) {
						all = false;
					} else {
						// A block or condition can return early before producing its final value.
						returns(value);
					}
				case TFunction(_):
					// A function written inside returns its own values.
				case _:
					TypedExprTools.iter(expression, returns);
			}
		}
		switch body.expr {
			case TFunction(code):
				returns(code.expr);
			case _:
				all = false;
		}
		final result = all && any;
		freshReturns.set(key, result);
		return result;
	}

	/** Whether `value`, as the object a write or a changing method applies to, was made during the call. */
	static function madeHere(value:TypedExpr, scope:Scope):Bool {
		return switch value.expr {
			case TConst(TThis | TSuper): scope.thisFresh;
			case TMeta(_, inner) | TParenthesis(inner) | TCast(inner, null): madeHere(inner, scope);
			case _: isFresh(value, scope.fresh);
		};
	}

	/** The extern class of a value that an unchecked conversion presents as a structure, as Haxe's inline Array and String code does. */
	static function convertedFrom(value:TypedExpr):Null<{final owner:ClassType; final value:TypedExpr;}> {
		return switch value.expr {
			case TCast(inner, null) | TParenthesis(inner) | TMeta(_, inner):
				switch Context.follow(inner.t) {
					case TInst(reference, _) if (reference.get().isExtern): {owner: reference.get(), value: inner};
					case _: convertedFrom(inner);
				}
			case _: null;
		};
	}

	/** Types whose values no code can change: text, numbers, booleans, enums and final structures and classes of them. */
	static function immutable(type:Type, seen:Array<String>):Bool {
		if (seen.length > 24) {
			// Types that keep growing as they nest, such as `T<Array<T>>`: refused rather than followed for ever.
			return false;
		}
		return switch type {
			case TType(reference,
				parameters): // A typedef may name itself, as a list does through its `next` field: a type seen on the way is taken as it is checked.
				final key = 'typedef ${path(reference.get())}<${[for (parameter in parameters) TypeTools.toString(parameter)].join(",")}>';
				seen.indexOf(key) >= 0
				|| immutable(Context.follow(type, true), seen.concat([key]));
			case TMono(reference): final bound = reference.get(); bound != null && immutable(bound, seen);
			case TLazy(resolve):
				immutable(resolve(), seen);
			case TInst(reference, parameters):
				final c = reference.get();
				final name = path(c);
				if (name == "String") {
					true;
				} else if (c.isExtern || c.isInterface || seen.indexOf(name) >= 0) {
					!c.isExtern
					&& !c.isInterface;
				} else {
					switch c.kind {
						case KTypeParameter(_): false;
						case _:
							final inner = seen.concat([name]);
							var all = true;
							var owner:Null<ClassType> = c;
							while (owner != null && all) {
								for (field in owner.fields.get()) {
									switch field.kind {
										case FVar(_, _):
											if (!field.isFinal
												|| !immutable(TypeTools.applyTypeParameters(field.type, c.params, parameters), inner)) {
												all = false;
											}
										case FMethod(_):
									}
								}
								owner = owner.superClass == null ? null : owner.superClass.t.get();
							}
							// A value of the class may be of a subclass, with fields of its own.
							if (all && !c.isFinal) {
								for (candidate in classes) {
									if (inherits(candidate, c)) {
										for (field in candidate.fields.get()) {
											switch field.kind {
												case FVar(_, _):
													if (!field.isFinal || !immutable(field.type, inner)) {
														all = false;
													}
												case FMethod(_):
											}
										}
									}
								}
							}
							all;
					}
				}
			case TAbstract(reference, parameters)
				if (seen.indexOf('abstract ${path(reference.get())}<${[for (parameter in parameters) TypeTools.toString(parameter)].join(",")}>') >= 0):
				true;
			case TAbstract(reference, parameters):
				final a = reference.get();
				final key = 'abstract ${path(a)}<${[for (parameter in parameters) TypeTools.toString(parameter)].join(",")}>';
				switch path(a) {
					case "Int" | "Float" | "Bool": true;
					case "Null": immutable(parameters[0], seen);
					case "haxe.ds.ReadOnlyArray": immutable(parameters[0], seen);
					case _ if (a.meta.has(":coreType")): false;
					case _: immutable(TypeTools.applyTypeParameters(a.type, a.params, parameters), seen.concat([key]));
				}
			case TEnum(reference, parameters):
				final e = reference.get();
				final name = path(e);
				if (seen.indexOf(name) >= 0) {
					true;
				} else {
					final inner = seen.concat([name]);
					var all = true;
					for (constructor in e.constructs) {
						switch constructor.type {
							case TFun(arguments, _):
								for (argument in arguments) {
									if (!immutable(TypeTools.applyTypeParameters(argument.t, e.params, parameters), inner)) {
										all = false;
									}
								}
							case _:
						}
					}
					all;
				}
			case TAnonymous(fields):
				var all = true;
				for (field in fields.get().fields) {
					if (!field.isFinal || !immutable(field.type, seen)) {
						all = false;
					}
				}
				all;
			case _: false;
		};
	}

	/**
		Haxe can pass either alternative as the other without a conversion node.
		Check the value while its union is visible. By the time a String local
		or parameter is read, an object's `toString` can be invisible to `text`.
	**/
	static function opaqueEither(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, [inner]) if (path(reference.get()) == "Null"): opaqueEither(inner);
			case TAbstract(reference, [left, right]) if (path(reference.get()) == "haxe.extern.EitherType"): !basic(Context.followWithAbstracts(left)) || !basic(Context.followWithAbstracts(right));
			case _: false;
		};
	}

	/** Values whose text JavaScript writes without calling code: strings, numbers and booleans. */
	static function basic(type:Type):Bool {
		return switch type {
			case TInst(reference, _): path(reference.get()) == "String";
			case TAbstract(reference, parameters):
				switch path(reference.get()) {
					case "Int" | "Float" | "Bool": true;
					case "Null": basic(Context.followWithAbstracts(parameters[0]));
					case _: false;
				}
			case _: false;
		};
	}

	/** The name JavaScript uses for a field or method: its `@:native` name, or its own. */
	static function emittedName(field:ClassField):String {
		for (entry in field.meta.extract(":native")) {
			if (entry.params != null && entry.params.length == 1) {
				switch entry.params[0].expr {
					case EConst(CString(native, _)):
						return native;
					case _:
				}
			}
		}
		return field.name;
	}

	/** A type whose fields and elements the compiler does not know. */
	static function unknown(type:Type):Bool {
		return switch Context.follow(type) {
			case TDynamic(_) | TMono(_): true;
			case _: false;
		};
	}

	/**
		An unchecked conversion to a class whose methods would then be read for
		a value that is not of it. An abstract converted to the type it wraps,
		as `@:forward` writes, is the value it wraps.
	**/
	static function lies(value:TypedExpr, target:Type):Bool {
		return switch Context.follow(target) {
			case TInst(reference, _) if (!isTypeParameter(reference.get())): !Context.unify(value.t,
					target) && !Context.unify(Context.followWithAbstracts(value.t), target);
			case _: false;
		};
	}

	static function isString(type:Type):Bool {
		return switch Context.follow(type) {
			case TInst(reference, _): path(reference.get()) == "String";
			case _: false;
		};
	}

	static function isFunction(type:Type):Bool {
		return switch Context.follow(type) {
			case TFun(_, _): true;
			case _: false;
		};
	}

	/** The field `name` of `c` or of the nearest class it extends that declares it. */
	static function findField(c:ClassType, name:String):Null<{final owner:ClassType; final field:ClassField;}> {
		var owner:Null<ClassType> = c;
		while (owner != null) {
			for (field in owner.fields.get()) {
				if (field.name == name) {
					return {owner: owner, field: field};
				}
			}
			owner = owner.superClass == null ? null : owner.superClass.t.get();
		}
		return null;
	}

	static function inherits(c:ClassType, ancestor:ClassType):Bool {
		final target = path(ancestor);
		var parent = c.superClass;
		while (parent != null) {
			final p = parent.t.get();
			if (path(p) == target) {
				return true;
			}
			parent = p.superClass;
		}
		return false;
	}

	static function unwrap(expression:TypedExpr, conversions:Bool = true):TypedExpr {
		return switch expression.expr {
			case TMeta(_, inner) | TParenthesis(inner): unwrap(inner, conversions);
			case TCast(inner, null) if (conversions): unwrap(inner);
			case _: expression;
		};
	}

	/** A class as its author knows it: an abstract or a module's fields by their own name, not the class Haxe makes for them. */
	static function display(c:ClassType):String {
		return switch c.kind {
			case KAbstractImpl(a): path(a.get());
			case KModuleFields(module): module;
			case _: path(c);
		};
	}

	static function path(type:BaseType):String {
		return type.pack.concat([type.name]).join(".");
	}
}
#end
