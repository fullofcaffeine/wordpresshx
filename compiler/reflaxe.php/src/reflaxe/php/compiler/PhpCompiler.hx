package reflaxe.php.compiler;

#if macro
import haxe.crypto.Sha256;
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import haxe.macro.TypedExprTools;
import reflaxe.GenericCompiler;
import reflaxe.data.ClassFuncData;
import reflaxe.data.ClassVarData;
import reflaxe.data.EnumOptionData;
import reflaxe.output.DataAndFileInfo;
import reflaxe.output.StringOrBytes;
import reflaxe.php.compiler.PhpArtifactManifestWriter.PhpCompilationArtifactKind;
import reflaxe.php.compiler.PhpArtifactManifestWriter.PhpCompilationArtifactRecord;
import reflaxe.php.compiler.PhpGeneratedOutputOwner.PhpOwnedGeneratedFile;
import reflaxe.php.compiler.PhpHaxeTypes.PhpEnumAbstract;
import reflaxe.php.compiler.PhpModulePlan.PhpModuleNode;
import reflaxe.php.ir.PhpClass;
import reflaxe.php.ir.PhpDeclaration;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.map.PhpRangeMapConfig;
import reflaxe.php.map.PhpRangeMapWriter;
import reflaxe.php.print.PhpPrinter;
import reflaxe.php.print.PhpRenderedFile;
import sys.FileSystem;
import sys.io.File;
import reflaxe.php.ir.PhpSha256;
#end

#if macro
enum PhpStagedOutput {
	StagedOutput;
}

private typedef PhpLoweredTypeArtifact = {
	final identity:String;
	final path:String;
	final declaration:PhpClass;
	final dependencies:Array<String>;
	final position:Position;
}
#end

/** A staged compiler: callbacks collect typed classes, then a deterministic artifact graph is published. **/
class PhpCompiler extends GenericCompiler<PhpStagedOutput, PhpStagedOutput, PhpStagedOutput, PhpStagedOutput, PhpStagedOutput> {
	#if macro
	var config:PhpCompilerConfig;
	var sources:PhpSourceRegistry;
	var lowerer:PhpTypedAstLowerer;
	final applicationTypes:Array<ModuleType> = [];
	var loweredTypes:Array<PhpLoweredTypeArtifact> = [];
	var generatedFiles:Array<PhpOwnedGeneratedFile> = [];

	public function new(config:PhpCompilerConfig) {
		super();
		this.config = config;
		sources = new PhpSourceRegistry(config);
		lowerer = new PhpTypedAstLowerer(sources, config.namespace);
		PhpHaxeTypes.forgetRecordClasses(position -> sources.owns(position));
	}

	/**
		Lowers every source-owned class as soon as Haxe has typed the program.

		Lowering is the one pass that decides what reflaxe.php admits (see
		PhpTypedAstLowerer), so an unsupported shape stops the build here, before
		Reflaxe runs and before any PHP is written.

		It must run now, not when Reflaxe calls compileClassImpl. Haxe's own
		filters run in between and rewrite function bodies (`false && f()`
		becomes `false`, `if` conditions gain parentheses), and reflaxe.php
		translates the program as written. Reflaxe's findFuncData caches the
		function data read here, so the data Reflaxe later passes to
		compileClassImpl carries these same bodies.
	**/
	public function lowerApplication(moduleTypes:Array<ModuleType>):Void {
		PhpSemanticCapabilities.requireAdmitted(UnsupportedAstDiagnostic);
		// Haxe delivers only the additional types on subsequent calls. Keep
		// the earlier declarations, source ranges and record information.
		for (moduleType in moduleTypes) {
			applicationTypes.push(moduleType);
			switch (moduleType) {
				// Read every source-owned @:structInit class now, before Haxe's filters
				// rewrite constructor bodies (PhpHaxeTypes.recordClass), and every
				// enum abstract, before dead-code removal deletes the constants that
				// Haxe inlined (PhpHaxeTypes.enumAbstract).
				case TClassDecl(classRef) if (sources.owns(classRef.get().pos)):
					// Here, because a record class and an enum abstract get no PHP class.
					final startCode = classRef.get().init;
					if (startCode != null) {
						Context.error("reflaxe.php does not support __init__, because the PHP file of a class only declares it; call a static method from the code that needs it",
							startCode.pos);
					}
					if (classRef.get().meta.has(":structInit")) {
						lowerer.checkRecordDefaults(classRef.get());
					}
					PhpHaxeTypes.recordClass(classRef.get());
					switch (PhpHaxeTypes.enumImplementation(classRef.get())) {
						case OpenEnumAbstract(reason):
							final owner = switch (classRef.get().kind) {
								case KAbstractImpl(abstractRef): abstractRef.get().pos;
								case _: classRef.get().pos;
							};
							Context.error("reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): "
								+ reason,
								owner);
						case NotEnumAbstract | ClosedEnumAbstract(_):
					}
				case _:
			}
		}
		// Every signature first, so that one reflaxe.php does not accept is
		// reported at its declaration, not at a call in a class lowered earlier.
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef) if (hasPhpClass(classRef.get())):
					lowerer.checkSignatures(classRef.get());
				case _:
			}
		}
		for (moduleType in moduleTypes) {
			switch (moduleType) {
				case TClassDecl(classRef) if (hasPhpClass(classRef.get())):
					// Reflaxe later compiles exactly the classes for which
					// shouldGenerateClass is true; extern classes are checked but
					// never emitted.
					lowerer.lowerClass(classRef.get(), shouldGenerateClass(classRef.get()));
				case TEnumDecl(enumRef):
					final enumType = enumRef.get();
					if (sources.owns(enumType.pos)) {
						Context.error("reflaxe.php tracer does not yet support application enums", enumType.pos);
					}
				case _:
			}
		}
	}

	/**
		Whether a class is lowered as a class. A record class is not: each use
		lowers its values to PHP arrays (PhpTypedAstLowerer.lowerRecordValue).
		Nor is a closed enum abstract, whose constants and inline methods Haxe
		has inlined (PhpTypedAstLowerer.lowerEnumValue).
	**/
	function hasPhpClass(classType:ClassType):Bool {
		return sources.owns(classType.pos)
			&& !PhpHaxeTypes.isRecordClass(classType)
			&& PhpHaxeTypes.enumImplementation(classType).match(NotEnumAbstract);
	}

	/**
		CompilerInit creates one compiler per request. Generate exactly the types
		it lowered, across all typing passes, even if Reflaxe retained an earlier
		request or supplied only the last pass. Real duplicates remain errors.
	**/
	override public function filterTypes(moduleTypes:Array<ModuleType>):Array<ModuleType> {
		return applicationTypes;
	}

	override public function onOutputComplete():Void {
		// Reflaxe 4.0.0-beta accumulates this array across server requests.
		// It has no reset API. Once the sole active target has finished writing
		// its output the framework no longer needs any of these typed trees.
		@:privateAccess reflaxe.ReflectCompiler.haxeProvidedModuleTypes = null;
		applicationTypes.resize(0);
	}

	override public function onCompileStart():Void {
		lowerer.refuseTypeProblem();
		loweredTypes = [];
		generatedFiles = [];
	}

	override public function shouldGenerateClass(classType:ClassType):Bool {
		return sources.owns(classType.pos)
			&& !PhpHaxeTypes.isRecordClass(classType)
			&& !PhpHaxeTypes.isClosedEnumImplementation(classType)
			&& super.shouldGenerateClass(classType);
	}

	override public function shouldGenerateEnum(enumType:EnumType):Bool {
		// lowerApplication has already rejected every source-owned enum.
		return false;
	}

	public function compileClassImpl(classType:ClassType, varFields:Array<ClassVarData>, funcFields:Array<ClassFuncData>):Null<PhpStagedOutput> {
		final emittedFieldNames = varFields.map(field -> field.field.name).concat(funcFields.map(field -> field.field.name));
		loweredTypes.push({
			identity: PhpArtifactLayout.typeIdentity(classType.module, classType.name),
			path: PhpArtifactLayout.typePath(classType.module, classType.name),
			declaration: lowerer.emitClass(classType, emittedFieldNames),
			dependencies: collectDependencies(classType, funcFields, emittedFieldNames),
			position: classType.pos
		});
		return null;
	}

	public function compileEnumImpl(enumType:EnumType, options:Array<EnumOptionData>):Null<PhpStagedOutput> {
		return null;
	}

	public function compileExpressionImpl(expression:TypedExpr, topLevel:Bool):Null<PhpStagedOutput> {
		return null;
	}

	override public function onCompileEnd():Void {
		PhpSemanticCapabilities.requireAdmitted(ExactHaxeRangeMap);
		final mainModule = getMainModule();
		final mainClass:Null<ClassType> = switch (mainModule) {
			case TClassDecl(classRef) if (config.library):
				Context.fatalError("reflaxe.php library build (-D reflaxe_php_library) takes no -main class; name its modules instead", classRef.get().pos);
				return;
			case TClassDecl(classRef): classRef.get();
			case _ if (config.library): null;
			case _:
				Context.fatalError("reflaxe.php requires a Haxe-selected static main class", Context.currentPos());
				return;
		}
		if (mainClass != null && !sources.owns(mainClass.pos)) {
			Context.fatalError("reflaxe.php selected main class is outside reflaxe_php_source_root", mainClass.pos);
		}
		final stringRuntimeTrigger = lowerer.requiredStringRuntimeTrigger();
		if (stringRuntimeTrigger != null) {
			loweredTypes.push({
				identity: PhpRuntimeLibrary.STRING_IDENTITY,
				path: PhpRuntimeLibrary.STRING_PATH,
				declaration: PhpRuntimeLibrary.stringRuntime(sources.range(stringRuntimeTrigger)),
				dependencies: [],
				position: stringRuntimeTrigger
			});
		}
		final int32RuntimeTrigger = lowerer.requiredInt32RuntimeTrigger();
		if (int32RuntimeTrigger != null) {
			loweredTypes.push({
				identity: PhpRuntimeLibrary.INT32_IDENTITY,
				path: PhpRuntimeLibrary.INT32_PATH,
				declaration: PhpRuntimeLibrary.int32Runtime(sources.range(int32RuntimeTrigger)),
				dependencies: [],
				position: int32RuntimeTrigger
			});
		}
		final libraryRuntimeTrigger = lowerer.requiredLibraryRuntimeTrigger();
		if (libraryRuntimeTrigger != null) {
			loweredTypes.push({
				identity: PhpRuntimeLibrary.LIBRARY_IDENTITY,
				path: PhpRuntimeLibrary.LIBRARY_PATH,
				declaration: PhpRuntimeLibrary.libraryRuntime(sources.range(libraryRuntimeTrigger), lowerer.requiredLibraryFunctions()),
				dependencies: [],
				position: libraryRuntimeTrigger
			});
		}
		final orderedTypes = orderLoweredTypes();
		if (config.library && orderedTypes.length == 0) {
			Context.fatalError("reflaxe.php library build emitted no class; name at least one module under reflaxe_php_source_root", Context.currentPos());
		}
		final mainIdentity = mainClass == null ? null : PhpArtifactLayout.typeIdentity(mainClass.module, mainClass.name);
		if (mainClass != null && mainIdentity != null && !hasLoweredIdentity(mainIdentity)) {
			// On a warm compile server this would mean Reflaxe skipped cached
			// application classes; CompilerInit.retypeApplicationSources prevents it.
			Context.fatalError("reflaxe.php selected main class did not produce an owned module artifact "
				+ "(if this happens only on a warm `haxe --wait` server, application modules stayed cached; restart the server and report it)",
				mainClass.pos);
		}
		final generatorSha256 = generatorSourceSha256();
		final buildInputsSha256 = sources.buildInputsSha256();
		final writer = new PhpRangeMapWriter(new PhpRangeMapConfig("reflaxe.php-range-map.v1", "reflaxe.php.compiler", "0.0.0", generatorSha256,
			buildInputsSha256));
		final nextFiles:Array<PhpOwnedGeneratedFile> = [];
		final manifestRecords:Array<PhpCompilationArtifactRecord> = [];
		for (artifact in orderedTypes) {
			final file = new PhpFile(artifact.path, config.namespace, config.targetProfile.usesStrictTypes(), [PhpClassDeclaration(artifact.declaration)], []);
			final rendered = new PhpPrinter().printFile(file);
			final mapPath = artifact.path + ".haxe-map.json";
			final rangeMap = writer.write(rendered);
			nextFiles.push(new PhpOwnedGeneratedFile(artifact.path, rendered.source));
			nextFiles.push(new PhpOwnedGeneratedFile(mapPath, rangeMap));
			final artifactKind = PhpRuntimeLibrary.isRuntimeIdentity(artifact.identity) ? RuntimeArtifact : ModuleArtifact;
			manifestRecords.push(new PhpCompilationArtifactRecord(artifactKind, artifact.identity, artifact.path, digest(rendered.source), mapPath,
				digest(rangeMap), artifact.dependencies));
		}

		final loadOrder = orderedTypes.map(artifact -> artifact.path);
		final bootstrapPath = "bootstrap.php";
		if (mainClass != null && mainIdentity != null) {
			final bootstrapStatements:Array<PhpStmt> = [];
			for (artifact in orderedTypes) {
				bootstrapStatements.push(PhpRequireOnce(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/" + artifact.path))));
			}
			final mainRange = sources.range(mainClass.pos);
			bootstrapStatements.push(PhpMapped(PhpExprStmt(PhpStaticCall(lowerer.className(mainClass), "main", [])), mainRange,
				"entrypoint:"
				+ mainClass.module
				+ ":"
				+ mainClass.name, false));
			final bootstrapFile = new PhpFile(bootstrapPath, null, config.targetProfile.usesStrictTypes(), [], bootstrapStatements);
			final bootstrap = new PhpPrinter().printFile(bootstrapFile);
			final bootstrapMapPath = bootstrapPath + ".haxe-map.json";
			final bootstrapMap = writer.write(bootstrap);
			nextFiles.push(new PhpOwnedGeneratedFile(bootstrapPath, bootstrap.source));
			nextFiles.push(new PhpOwnedGeneratedFile(bootstrapMapPath, bootstrapMap));
			manifestRecords.push(new PhpCompilationArtifactRecord(BootstrapArtifact, "entrypoint:" + mainIdentity, bootstrapPath, digest(bootstrap.source),
				bootstrapMapPath, digest(bootstrapMap), orderedTypes.map(artifact -> artifact.identity)));
		}
		// A library build writes no bootstrap: PHP code loads the files in
		// loadOrder itself, then calls the classes.
		final manifest = PhpArtifactManifestWriter.write(config.targetProfile, generatorSha256, buildInputsSha256, mainIdentity, bootstrapPath, loadOrder,
			manifestRecords, config.namespace == null ? null : config.namespace.toString());
		nextFiles.push(new PhpOwnedGeneratedFile("reflaxe.php-artifacts.json", manifest));
		nextFiles.sort((left, right) -> compareText(left.path, right.path));
		generatedFiles = nextFiles;
	}

	override public function generateFilesManually():Void {
		if (output == null || output.outputDir == null || generatedFiles.length == 0) {
			Context.fatalError("reflaxe.php output was not prepared", Context.currentPos());
			return;
		}
		new PhpGeneratedOutputOwner(output.outputDir).publish(generatedFiles);
	}

	public function generateOutputIterator():Iterator<DataAndFileInfo<StringOrBytes>> {
		final empty = new Array<DataAndFileInfo<StringOrBytes>>();
		return empty.iterator();
	}

	function collectDependencies(classType:ClassType, funcFields:Array<ClassFuncData>, emittedFieldNames:Array<String>):Array<String> {
		final dependencies = new Map<String, Bool>();
		final self = PhpArtifactLayout.typeIdentity(classType.module, classType.name);
		for (identity in lowerer.usedRuntimes(classType, emittedFieldNames)) {
			dependencies.set(identity, true);
		}
		function visit(expression:TypedExpr):Void {
			switch (expression.expr) {
				case TField(_, FStatic(classRef, _)):
					final dependencyClass = classRef.get();
					if (sources.owns(dependencyClass.pos)) {
						final identity = PhpArtifactLayout.typeIdentity(dependencyClass.module, dependencyClass.name);
						if (identity != self) {
							dependencies.set(identity, true);
						}
					}
				case TField(_, FInstance(classRef, _, _)) | TNew(classRef, _, _):
					final dependencyClass = classRef.get();
					if (sources.owns(dependencyClass.pos) && !PhpHaxeTypes.isRecordClass(dependencyClass)) {
						final identity = PhpArtifactLayout.typeIdentity(dependencyClass.module, dependencyClass.name);
						if (identity != self) {
							dependencies.set(identity, true);
						}
					}
				case _:
			}
			TypedExprTools.iter(expression, visit);
		}
		for (functionData in funcFields) {
			if (functionData.expr != null) {
				visit(functionData.expr);
			}
		}
		final result = [for (identity in dependencies.keys()) identity];
		result.sort(compareText);
		return result;
	}

	function orderLoweredTypes():Array<PhpLoweredTypeArtifact> {
		final byIdentity = new Map<String, PhpLoweredTypeArtifact>();
		final nodes:Array<PhpModuleNode> = [];
		// PHP class names ignore letter case, and so do the default macOS and
		// Windows file systems that hold the generated files.
		final identityByPhpClassName = new Map<String, String>();
		for (artifact in loweredTypes) {
			if (byIdentity.exists(artifact.identity)) {
				Context.fatalError("reflaxe.php received a duplicate module/type identity", artifact.position);
			}
			final phpClassName = artifact.declaration.name.value.toLowerCase();
			final previousIdentity = identityByPhpClassName.get(phpClassName);
			if (previousIdentity != null) {
				Context.fatalError("reflaxe.php cannot emit "
					+ previousIdentity
					+ " and "
					+ artifact.identity
					+ " because PHP class names ignore letter case",
					artifact.position);
			}
			identityByPhpClassName.set(phpClassName, artifact.identity);
			byIdentity.set(artifact.identity, artifact);
			nodes.push(new PhpModuleNode(artifact.identity, artifact.path, artifact.dependencies));
		}
		final orderedNodes = try {
			PhpModulePlan.order(nodes);
		} catch (message:String) {
			Context.fatalError(message, Context.currentPos());
			[];
		}
		final result:Array<PhpLoweredTypeArtifact> = [];
		for (node in orderedNodes) {
			final artifact = byIdentity.get(node.identity);
			if (artifact == null) {
				Context.fatalError("reflaxe.php internal module plan lost an artifact", Context.currentPos());
			} else {
				result.push(artifact);
			}
		}
		return result;
	}

	function hasLoweredIdentity(identity:String):Bool {
		for (artifact in loweredTypes) {
			if (artifact.identity == identity) {
				return true;
			}
		}
		return false;
	}

	static function digest(content:String):String {
		return PhpSha256.ofString(content);
	}

	function generatorSourceSha256():String {
		final compilerFile = Context.resolvePath("reflaxe/php/compiler/PhpCompiler.hx");
		final sourceRoot = Path.directory(Path.directory(compilerFile));
		final files = new Array<{logical:String, full:String}>();
		collectGeneratorSources(sourceRoot, "", files);
		files.sort((left, right) -> compareText(left.logical, right.logical));
		final transcript = files.map(file -> "reflaxe/php/" + file.logical + "\n" + File.getContent(file.full) + "\n").join("");
		return PhpSha256.ofString(transcript);
	}

	function collectGeneratorSources(root:String, relative:String, files:Array<{logical:String, full:String}>):Void {
		final directory = relative.length == 0 ? root : Path.join([root, relative]);
		final entries = FileSystem.readDirectory(directory);
		entries.sort(compareText);
		for (entry in entries) {
			final logical = relative.length == 0 ? entry : relative + "/" + entry;
			final full = Path.join([root, logical]);
			if (FileSystem.isDirectory(full)) {
				collectGeneratorSources(root, logical, files);
			} else if (StringTools.endsWith(entry, ".hx")) {
				files.push({logical: logical, full: full});
			}
		}
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
	#end
}
