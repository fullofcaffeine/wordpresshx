package reflaxe.php.compiler;

enum abstract PhpSemanticCapabilityId(String) to String {
	var ApplicationSourceRoot = "module.application-source-root";
	var StaticClass = "module.static-class";
	var PhpNamespace = "module.php-namespace";
	var LibraryBuild = "module.library-build";
	var VoidMethod = "declaration.void-method";
	var StringLiteral = "value.string-literal";
	var InitializedStringLocal = "value.initialized-string-local";
	var SysPrintlnString = "call.sys-println-string";
	var UnsupportedAstDiagnostic = "diagnostic.unsupported-ast";
	var ExactHaxeRangeMap = "source-map.exact-haxe-ranges";
	var IntLiteral = "numeric.int-literal";
	var BoolLiteral = "value.bool-literal";
	var IntAddition = "numeric.int-addition";
	var IntSubtraction = "numeric.int-subtraction";
	var IntMultiplication = "numeric.int-multiplication";
	var IntModulo = "numeric.int-modulo";
	var IntTruncatingDivision = "numeric.int-truncating-division";
	var IntUnaryNegation = "numeric.int-unary-negation";
	var IntParenthesizedGrouping = "numeric.int-parenthesized-grouping";
	var InitializedIntLocal = "value.initialized-int-local";
	var InitializedBoolLocal = "value.initialized-bool-local";
	var InitializedStringClosureLocal = "value.initialized-string-closure-local";
	var IntEquality = "control.int-equality";
	var IntInequality = "control.int-inequality";
	var BoolEquality = "control.bool-equality";
	var IntLessThan = "control.int-less-than";
	var BoolCondition = "control.bool-condition";
	var BoolParenthesizedGrouping = "control.bool-parenthesized-grouping";
	var BoolShortCircuitAnd = "control.bool-short-circuit-and";
	var BoolShortCircuitOr = "control.bool-short-circuit-or";
	var BoolNot = "control.bool-not";
	var IfElse = "control.if-else";
	var IntAssignment = "control.int-assignment";
	var IntLessOrEqual = "control.int-less-or-equal";
	var IntGreaterThan = "control.int-greater-than";
	var IntGreaterOrEqual = "control.int-greater-or-equal";
	var WhileLoop = "control.while";
	var RangeLoop = "control.for-int-range";
	var ListLoop = "control.for-list";
	var DoWhileLoop = "control.do-while";
	var SwitchStatement = "control.switch";
	var LocalAssignment = "control.string-and-bool-assignment";
	var LocalAssignedLater = "control.local-assigned-later";
	var IntChangeAsValue = "numeric.int-increment-value";
	var IntBitOperators = "numeric.int-bit-operators";
	var InstanceLayout = "module.instance-layout";
	var PrivateInstanceStringField = "module.private-instance-string-field";
	var RequiredStringConstructor = "declaration.required-string-constructor";
	var SourceOwnedInstanceMethod = "declaration.source-owned-instance-method";
	var InitializedObjectLocal = "value.initialized-source-owned-object-local";
	var ReadOnlyRecordParameter = "value.read-only-record-parameter";
	var ReadOnlyRecordClass = "value.read-only-record-class";
	var ReadOnlyRecordList = "value.read-only-record-list-parameter";
	var RecordReturn = "value.read-only-record-return";
	var RecordLocal = "value.record-local";
	var ClosedEnumRecordField = "value.closed-enum-record-field";
	var AnonymousStructure = "value.anonymous-structure";
	var SourceOwnedConstructorCall = "call.source-owned-constructor";
	var SourceOwnedInstanceCall = "call.source-owned-instance-call";
	var RequiredStringClosureParameter = "call.required-non-null-string-closure-parameter";
	var StringClosureReturn = "call.non-null-string-closure-return";
	var ReadOnlyStringClosureCapture = "call.read-only-string-closure-capture";
	var StringClosureInvoke = "call.string-closure-invoke";
	var NativeGlobalIntArgument = "call.native-global-int-argument";
	var InstanceStringFieldRead = "value.instance-string-field-read";
	var InstanceStringFieldConstructorAssignment = "control.instance-string-field-constructor-assignment";
	var IntArrayLiteral = "collection.int-array-literal";
	var IntArrayLength = "collection.int-array-length";
	var IntArrayPushDiscarded = "collection.int-array-push-discarded";
	var IntArrayPopDiscarded = "collection.int-array-pop-discarded";
	var ProvenIntArrayRead = "collection.proven-int-array-read";
	var ProvenIntArrayWrite = "collection.proven-int-array-write";
	var ListReturn = "collection.list-return";
	var ListLocal = "collection.list-local";
	var ListElementRead = "collection.list-element-read";
	var ArrayCollection = "collection.array";
	var RequiredIntParameters = "call.required-int-parameters";
	var RequiredBoolParameters = "call.required-non-null-bool-parameters";
	var RequiredStringParameters = "call.required-non-null-string-parameters";
	var IntReturn = "call.int-return";
	var BoolReturn = "call.non-null-bool-return";
	var StringReturn = "call.non-null-string-return";
	var StaticApplicationCall = "call.static-application-int-call";
	var StaticApplicationBoolCall = "call.static-application-bool-call";
	var StaticApplicationStringCall = "call.static-application-string-call";
	var ApplicationCallStatement = "call.application-call-statement";
	var Closure = "call.closure";
	var ThrowHaxeException = "exception.throw-haxe-exception";
	var CatchHaxeException = "exception.catch-haxe-exception";
	var CaughtHaxeExceptionMessage = "exception.caught-haxe-exception-message";
	var TryThrowCatch = "exception.try-throw-catch";
	var NullLiteral = "null.null-literal";
	var NullCoalescing = "null.coalescing";
	var InitializedNullableStringLocal = "null.initialized-nullable-string-local";
	var RequiredNullableStringParameter = "call.required-nullable-string-parameter";
	var NullableStringReturn = "call.nullable-string-return";
	var StaticApplicationNullableStringReturnCall = "call.static-application-nullable-string-return-call";
	var NullableStringNullEquality = "null.nullable-string-equality";
	var NullableStringNullInequality = "null.nullable-string-inequality";
	var NullableValue = "null.nullable-value";
	var HaxeStdlib = "runtime.haxe-stdlib";
	var StandardLibraryCall = "runtime.standard-library-call";
	var StringRuntimeHelper = "runtime.string-length-helper";
	var Int32RuntimeHelper = "runtime.int32-arithmetic-helper";
	var NumericEdgeSemantics = "numeric.overflow-division-modulo";
	var StringConcatenation = "string.concat-exact-operands";
	var IntTextConcatenation = "string.concat-int";
	var StringEquality = "string.equality";
	var StringInequality = "string.inequality";
	var StringLessThan = "ordering.string-less-than";
	var StringLessOrEqual = "ordering.string-less-or-equal";
	var StringGreaterThan = "ordering.string-greater-than";
	var StringGreaterOrEqual = "ordering.string-greater-or-equal";
	var Utf8StringLiteralRoundTrip = "string.utf8-literal-round-trip";
	var UnicodeRuntime = "string.unicode-runtime";
	var UnicodeScalarLength = "string.unicode-scalar-length";
	var CollectionOrdering = "ordering.collection-and-object";
	var PathEnvironment = "environment.path";
	var FileSystem = "environment.filesystem";
	var Network = "environment.network";
	var Timezone = "environment.timezone";

	public inline function value():String {
		return this;
	}
}

enum abstract PhpSemanticCategory(String) to String {
	var ModuleTypeLayout = "module-type-layout";
	var ValuesCollections = "values-collections";
	var ControlFlow = "control-flow";
	var CallsClosures = "calls-closures";
	var Exceptions = "exceptions";
	var NullBehavior = "null-behavior";
	var RuntimeStdlib = "runtime-stdlib";
	var Diagnostics = "diagnostics";
	var SourceMaps = "source-maps";
	var Numeric = "numeric";
	var StringUnicode = "string-unicode";
	var Ordering = "ordering";
	var PathEnvironmentFileSystemNetworkTimezone = "path-environment-filesystem-network-timezone";

	public inline function value():String {
		return this;
	}
}

enum abstract PhpSemanticCapabilityState(String) to String {
	var Admitted = "admitted";
	var UnsupportedOwned = "unsupported-owned";
	var UnverifiedOwned = "unverified-owned";

	public inline function value():String {
		return this;
	}
}

typedef PhpSemanticCapabilityRecord = {
	final id:PhpSemanticCapabilityId;
	final category:PhpSemanticCategory;
	final state:PhpSemanticCapabilityState;
	final evidence:String;
	final owner:String;
}

/** Single typed authority for admitted, unsupported, and unverified compiler semantics. **/
class PhpSemanticCapabilities {
	public static function records():Array<PhpSemanticCapabilityRecord> {
		final tracer = "bash compiler/reflaxe.php/scripts/test-compiler-tracer.sh";
		final semantic = "bash compiler/reflaxe.php/scripts/test-semantic-matrix.sh";
		final owner = "reflaxe.php-runtime-semantics";
		return [
			record(ApplicationSourceRoot, ModuleTypeLayout, Admitted, tracer, owner),
			record(StaticClass, ModuleTypeLayout, Admitted, tracer, owner),
			record(PhpNamespace, ModuleTypeLayout, Admitted, "bash compiler/reflaxe.php/scripts/test-library.sh", owner),
			record(LibraryBuild, ModuleTypeLayout, Admitted, "bash compiler/reflaxe.php/scripts/test-library.sh", owner),
			record(VoidMethod, ModuleTypeLayout, Admitted, tracer, owner),
			record(RequiredStringConstructor, ModuleTypeLayout, Admitted, semantic, owner),
			record(SourceOwnedInstanceMethod, ModuleTypeLayout, Admitted, semantic, owner),
			record(PrivateInstanceStringField, ModuleTypeLayout, Admitted, semantic, owner),
			record(StringLiteral, ValuesCollections, Admitted, semantic, owner),
			record(InitializedStringLocal, ValuesCollections, Admitted, semantic, owner),
			record(SysPrintlnString, CallsClosures, Admitted, semantic, owner),
			record(UnsupportedAstDiagnostic, Diagnostics, Admitted, tracer, owner),
			record(ExactHaxeRangeMap, SourceMaps, Admitted, tracer, owner),
			record(IntLiteral, Numeric, Admitted, semantic, owner),
			record(BoolLiteral, ValuesCollections, Admitted, semantic, owner),
			record(IntAddition, Numeric, Admitted, semantic, owner),
			record(IntSubtraction, Numeric, Admitted, semantic, owner),
			record(IntMultiplication, Numeric, Admitted, semantic, owner),
			record(IntModulo, Numeric, Admitted, semantic, owner),
			record(IntTruncatingDivision, Numeric, Admitted, semantic, owner),
			record(IntUnaryNegation, Numeric, Admitted, semantic, owner),
			record(IntParenthesizedGrouping, Numeric, Admitted, semantic, owner),
			record(InitializedIntLocal, ValuesCollections, Admitted, semantic, owner),
			record(InitializedBoolLocal, ValuesCollections, Admitted, semantic, owner),
			record(InitializedStringClosureLocal, ValuesCollections, Admitted, semantic, owner),
			record(InitializedObjectLocal, ValuesCollections, Admitted, semantic, owner),
			record(ReadOnlyRecordParameter, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ReadOnlyRecordClass, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ReadOnlyRecordList, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(RecordReturn, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(RecordLocal, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ClosedEnumRecordField, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(InstanceStringFieldRead, ValuesCollections, Admitted, semantic, owner),
			record(IntEquality, ControlFlow, Admitted, semantic, owner),
			record(IntInequality, ControlFlow, Admitted, semantic, owner),
			record(BoolEquality, ControlFlow, Admitted, semantic, owner),
			record(IntLessThan, ControlFlow, Admitted, semantic, owner),
			record(BoolCondition, ControlFlow, Admitted, semantic, owner),
			record(BoolParenthesizedGrouping, ControlFlow, Admitted, semantic, owner),
			record(BoolShortCircuitAnd, ControlFlow, Admitted, semantic, owner),
			record(BoolShortCircuitOr, ControlFlow, Admitted, semantic, owner),
			record(BoolNot, ControlFlow, Admitted, semantic, owner),
			record(IfElse, ControlFlow, Admitted, semantic, owner),
			record(IntAssignment, ControlFlow, Admitted, semantic, owner),
			record(InstanceStringFieldConstructorAssignment, ControlFlow, Admitted, semantic, owner),
			record(IntLessOrEqual, ControlFlow, Admitted, semantic, owner),
			record(IntGreaterThan, ControlFlow, Admitted, semantic, owner),
			record(IntGreaterOrEqual, ControlFlow, Admitted, semantic, owner),
			record(WhileLoop, ControlFlow, Admitted, semantic, owner),
			record(RangeLoop, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ListLoop, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(DoWhileLoop, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(SwitchStatement, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(LocalAssignment, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(LocalAssignedLater, ControlFlow, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(IntChangeAsValue, Numeric, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(IntBitOperators, Numeric, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(IntArrayLiteral, ValuesCollections, Admitted, semantic, owner),
			record(IntArrayLength, ValuesCollections, Admitted, semantic, owner),
			record(IntArrayPushDiscarded, ValuesCollections, Admitted, semantic, owner),
			record(IntArrayPopDiscarded, ValuesCollections, Admitted, semantic, owner),
			record(ProvenIntArrayRead, ValuesCollections, Admitted, semantic, owner),
			record(ProvenIntArrayWrite, ValuesCollections, Admitted, semantic, owner),
			record(ListReturn, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ListLocal, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ListElementRead, ValuesCollections, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(RequiredIntParameters, CallsClosures, Admitted, semantic, owner),
			record(RequiredBoolParameters, CallsClosures, Admitted, semantic, owner),
			record(RequiredStringParameters, CallsClosures, Admitted, semantic, owner),
			record(IntReturn, CallsClosures, Admitted, semantic, owner),
			record(BoolReturn, CallsClosures, Admitted, semantic, owner),
			record(StringReturn, CallsClosures, Admitted, semantic, owner),
			record(StaticApplicationCall, CallsClosures, Admitted, semantic, owner),
			record(StaticApplicationBoolCall, CallsClosures, Admitted, semantic, owner),
			record(StaticApplicationStringCall, CallsClosures, Admitted, semantic, owner),
			record(ApplicationCallStatement, CallsClosures, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(SourceOwnedConstructorCall, CallsClosures, Admitted, semantic, owner),
			record(SourceOwnedInstanceCall, CallsClosures, Admitted, semantic, owner),
			record(RequiredStringClosureParameter, CallsClosures, Admitted, semantic, owner),
			record(StringClosureReturn, CallsClosures, Admitted, semantic, owner),
			record(ReadOnlyStringClosureCapture, CallsClosures, Admitted, semantic, owner),
			record(StringClosureInvoke, CallsClosures, Admitted, semantic, owner),
			record(NativeGlobalIntArgument, CallsClosures, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(ThrowHaxeException, Exceptions, Admitted, semantic, owner),
			record(CatchHaxeException, Exceptions, Admitted, semantic, owner),
			record(CaughtHaxeExceptionMessage, Exceptions, Admitted, semantic, owner),
			record(NullLiteral, NullBehavior, Admitted, semantic, owner),
			record(NullCoalescing, NullBehavior, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(InitializedNullableStringLocal, NullBehavior, Admitted, semantic, owner),
			record(RequiredNullableStringParameter, CallsClosures, Admitted, semantic, owner),
			record(NullableStringReturn, CallsClosures, Admitted, semantic, owner),
			record(StaticApplicationNullableStringReturnCall, CallsClosures, Admitted, semantic, owner),
			record(NullableStringNullEquality, NullBehavior, Admitted, semantic, owner),
			record(NullableStringNullInequality, NullBehavior, Admitted, semantic, owner),
			record(StringConcatenation, StringUnicode, Admitted, semantic, owner),
			record(IntTextConcatenation, StringUnicode, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(StringEquality, StringUnicode, Admitted, semantic, owner),
			record(StringInequality, StringUnicode, Admitted, semantic, owner),
			record(StringLessThan, Ordering, Admitted, semantic, owner),
			record(StringLessOrEqual, Ordering, Admitted, semantic, owner),
			record(StringGreaterThan, Ordering, Admitted, semantic, owner),
			record(StringGreaterOrEqual, Ordering, Admitted, semantic, owner),
			record(Utf8StringLiteralRoundTrip, StringUnicode, Admitted, semantic, owner),
			record(StringRuntimeHelper, RuntimeStdlib, Admitted, semantic, owner),
			record(Int32RuntimeHelper, RuntimeStdlib, Admitted, semantic, owner),
			record(UnicodeScalarLength, StringUnicode, Admitted, semantic, owner),
			record(AnonymousStructure, ValuesCollections, UnsupportedOwned,
				"only read-only record parameters, returns and locals (final, required String, Int, and Bool fields, and in a structure closed enum abstracts over String or Int), lists of them, their field reads, enum comparisons with constants, object and array literals, comprehensions over and into lists, and forwarding to a record with the same fields are admitted; nested or optional fields, record equality, wider records, and other structures are rejected",
				owner),
			record(InstanceLayout, ModuleTypeLayout, UnsupportedOwned,
				"only a non-inherited private-String-field constructor and instance-method slice is admitted", owner),
			record(ArrayCollection, ValuesCollections, UnsupportedOwned,
				"general Array runtime behavior is rejected beyond lists of String, Int, or records as parameters, returns, locals, literals, and comprehensions with length, copy, loops, element reads that are proven or have a ?? default, join, contains, indexOf, concat, slice, map, filter, and a push, reverse or sort of a list its method owns, and beyond proven writes and pop of Array<Int>",
				owner),
			record(Closure, CallsClosures, UnsupportedOwned, "validator rejects closure expressions", owner),
			record(TryThrowCatch, Exceptions, UnsupportedOwned,
				"only one immediate new haxe.Exception throw, exact catch, and caught-message read are admitted", owner),
			record(NullableValue, NullBehavior, UnsupportedOwned,
				"only explicit Null<String> locals, required parameters/returns, source-owned calls, local ==/!= null checks, and ?? after a Null<String>, a list element or Std.parseInt are admitted",
				owner),
			record(StandardLibraryCall, RuntimeStdlib, Admitted, "bash compiler/reflaxe.php/scripts/test-differential.sh", owner),
			record(HaxeStdlib, RuntimeStdlib, UnsupportedOwned,
				"only the functions of String, StringTools, Array, Std, Math and haxe.ds.ArraySort that PhpStandardLibrary lowers exist", owner),
			record(NumericEdgeSemantics, Numeric, UnverifiedOwned, "plain Float values and division by a number that may be 0 are not classified", owner),
			record(UnicodeRuntime, StringUnicode, UnverifiedOwned,
				"only length, substr, substring, charAt, indexOf, split and simple case mapping are classified, all by Unicode scalar", owner),
			record(CollectionOrdering, Ordering, UnverifiedOwned, "collection and object ordering are not classified", owner),
			record(PathEnvironment, PathEnvironmentFileSystemNetworkTimezone, UnverifiedOwned, "path and environment semantics are not classified", owner),
			record(FileSystem, PathEnvironmentFileSystemNetworkTimezone, UnverifiedOwned, "filesystem semantics are not classified", owner),
			record(Network, PathEnvironmentFileSystemNetworkTimezone, UnverifiedOwned, "network semantics are not classified", owner),
			record(Timezone, PathEnvironmentFileSystemNetworkTimezone, UnverifiedOwned, "timezone semantics are not classified", owner)
		];
	}

	public static function requireAdmitted(id:PhpSemanticCapabilityId):Void {
		for (entry in records()) {
			if (entry.id == id) {
				if (entry.state != Admitted) {
					throw "reflaxe.php internal capability is not admitted: " + id.value();
				}
				return;
			}
		}
		throw "reflaxe.php internal capability is not inventoried: " + id.value();
	}

	static function record(id:PhpSemanticCapabilityId, category:PhpSemanticCategory, state:PhpSemanticCapabilityState, evidence:String,
			owner:String):PhpSemanticCapabilityRecord {
		return {
			id: id,
			category: category,
			state: state,
			evidence: evidence,
			owner: owner
		};
	}
}
