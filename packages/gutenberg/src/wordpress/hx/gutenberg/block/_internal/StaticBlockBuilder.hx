package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import sys.FileSystem;
import sys.io.File;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockDraft;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockProfile;

private typedef StaticDeprecation = {
	final version:String;
	final attributes:Array<BlockAttribute>;
	final save:Expr;
	final migrate:Expr;
	final isEligible:Null<Expr>;
	final position:Position;
}

/**
	The server function that renders a dynamic block, named by its full path.
	The browser compile does not type it; the server compile checks that it
	takes `parameters` (the attribute names, in declaration order).
**/
private typedef BlockRender = {
	final className:String;
	final methodName:String;
	final parameters:Array<String>;
}

private typedef StaticPlan = {
	final name:String;
	final metadata:BlockDraft;
	final attributes:Array<BlockAttribute>;
	final deprecations:Array<StaticDeprecation>;
	final render:Null<BlockRender>;
	final sourcePath:String;
	final position:Position;
}

/**
	Compile-time checker and deterministic plan emitter for the blocks an
	editor entry registers: static blocks (`StaticBlock.register`) and dynamic
	blocks (`DynamicBlock.register`). Both share one plan, one block limit, and
	one `block.json` emitter.
**/
class StaticBlockBuilder {
	static final SEMVER = ~/^[0-9]+\.[0-9]+(?:\.[0-9]+)?(?:-[0-9A-Za-z.-]+)?$/;
	static final REGISTER_REQUIRED = ["name", "title", "category", "edit", "save"];
	static final REGISTER_FIELDS = BlockOptions.METADATA_FIELDS.concat(["edit", "save", "deprecations"]);
	static final DEPRECATION_FIELDS = ["version", "save", "migrate", "isEligible"];
	static final DYNAMIC_REQUIRED = ["name", "title", "category", "edit", "render"];
	static final DYNAMIC_FIELDS = BlockOptions.METADATA_FIELDS.concat(["edit", "render"]);
	static final DYNAMIC_TYPES = ["string", "integer", "boolean"];
	static final RENDER_PACKAGE_DEFINE = "wordpress_hx_block_render_package";
	static final PACKAGE_SEGMENT = ~/^[a-z][A-Za-z0-9_]*$/;
	static final TYPE_SEGMENT = ~/^[A-Z][A-Za-z0-9_]*$/;
	static final METHOD_SEGMENT = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final PROFILE_DEFINE = "wordpress_hx_block_profile";
	static final PROFILE_RESOURCE = "wordpress/hx/gutenberg/profile/wp70-release.block-metadata.json";
	static final OUTPUT_DEFINE = "wordpress_hx_static_block_output";
	static final LIMIT_DEFINE = "wordpress_hx_static_block_limit";
	static var callbackInstalled = false;
	static var plans:Array<StaticPlan> = [];
	static var profile:Null<BlockProfile>;

	public static function register(attributeShape:Expr, options:Expr):Expr {
		final currentOwner = shapeOwner(attributeShape);
		final currentAttributes = BlockAttributeDeriver.derive(attributeShape);
		requireExplicitDefaults(currentOwner, currentAttributes, "static block");
		final fields = objectFields(options, "WPX6110", "StaticBlock.register options");
		requireAllowedAndRequired(fields, REGISTER_FIELDS, REGISTER_REQUIRED, "WPX6110", options.pos);
		final name = literalString(fields.get("name"), "WPX6111", "static block name");
		if (!BlockInputs.isBlockName(name)) {
			Context.error("WPX6111: static block name must use namespace/slug lowercase syntax.", fields.get("name").pos);
		}
		final metadataFields:Map<String, Expr> = [
			for (field => value in fields)
				if (BlockOptions.METADATA_FIELDS.contains(field)) field => value
		];
		final metadata = BlockOptions.registeredDraft(blockProfile(options.pos), currentAttributes, metadataFields, options.pos);
		final edit = fields.get("edit");
		final save = fields.get("save");
		validateView(edit, "wordpress.hx.gutenberg.block.EditProps", currentOwner, "edit", "WPX6112");
		validateView(save, "wordpress.hx.gutenberg.block.SaveProps", currentOwner, "save", "WPX6113");
		final deprecationsExpression = fields.exists("deprecations") ? fields.get("deprecations") : macro @:pos(options.pos) [];
		final deprecations = parseDeprecations(deprecationsExpression, currentOwner);
		addPlan(name, metadata, currentAttributes, deprecations, null, options.pos);

		final nativeDeprecations:Array<Expr> = [for (deprecation in deprecations) nativeDeprecation(deprecation)];
		final nativeArray:Expr = {expr: EArrayDecl(nativeDeprecations), pos: deprecationsExpression.pos};
		return macro @:pos(options.pos) wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.register($v{name}, $edit, $save, $nativeArray);
	}

	/**
		Declares one dynamic block (`DynamicBlock.register`): the same
		`block.json` metadata and `edit` checks as a static block, no `save`,
		and a `render` reference to a server function.
	**/
	public static function registerDynamic(attributeShape:Expr, options:Expr):Expr {
		final owner = shapeOwner(attributeShape);
		final attributes = BlockAttributeDeriver.derive(attributeShape);
		requireExplicitDefaults(owner, attributes, "dynamic block");
		requireServerAttributes(owner, attributes);
		final fields = objectFields(options, "WPX6120", "DynamicBlock.register options");
		requireAllowedAndRequired(fields, DYNAMIC_FIELDS, DYNAMIC_REQUIRED, "WPX6120", options.pos);
		final name = literalString(fields.get("name"), "WPX6111", "dynamic block name");
		if (!BlockInputs.isBlockName(name)) {
			Context.error("WPX6111: dynamic block name must use namespace/slug lowercase syntax.", fields.get("name").pos);
		}
		final metadataFields:Map<String, Expr> = [
			for (field => value in fields)
				if (BlockOptions.METADATA_FIELDS.contains(field)) field => value
		];
		final metadata = BlockOptions.registeredDraft(blockProfile(options.pos), attributes, metadataFields, options.pos);
		final edit = fields.get("edit");
		validateView(edit, "wordpress.hx.gutenberg.block.EditProps", owner, "edit", "WPX6112");
		final render = renderReference(fields.get("render"), declarationOrder(owner));
		addPlan(name, metadata, attributes, [], render, options.pos);
		return macro @:pos(options.pos) wordpress.hx.gutenberg.block._internal.DynamicBlockRuntime.register($v{name}, $edit);
	}

	/** One block per name, and at most `wordpress_hx_static_block_limit` blocks of either kind. */
	static function addPlan(name:String, metadata:BlockDraft, attributes:Array<BlockAttribute>, deprecations:Array<StaticDeprecation>,
			render:Null<BlockRender>, position:Position):Void {
		installCallback();
		for (plan in plans) {
			if (plan.name == name) {
				Context.error('WPX6111: duplicate block registration ${name}.', position);
			}
		}
		final limit = Context.definedValue(LIMIT_DEFINE);
		if (limit != null && Std.parseInt(limit) != null && plans.length >= Std.parseInt(limit)) {
			Context.error('WPX6119: this build bundles at most ${limit} block(s) per editor entry; ${name} is one too many.', position);
		}
		plans.push({
			name: name,
			metadata: metadata,
			attributes: attributes,
			deprecations: deprecations,
			render: render,
			sourcePath: sourcePath(position),
			position: position
		});
	}

	/**
		A dynamic block keeps its attributes in its block comment, and the
		server function receives each one as a String, Int, or Bool.
	**/
	static function requireServerAttributes(owner:ClassType, attributes:Array<BlockAttribute>):Void {
		for (attribute in attributes) {
			final position = fieldPosition(owner, attribute.name);
			if (attribute.source != null) {
				Context.error('WPX6121: dynamic block attribute ${attribute.name} cannot use @:wpSource; a dynamic block saves no HTML to read it from.',
					position);
			}
			if (attribute.enumValues.length > 0 || !DYNAMIC_TYPES.contains(attribute.typeName)) {
				Context.error('WPX6121: dynamic block attribute ${attribute.name} must be String, Int, or Bool, the types its server render function takes.',
					position);
			}
		}
	}

	/** The public attribute fields in the order the class declares them: the render function's parameter order. */
	static function declarationOrder(owner:ClassType):Array<String> {
		return [
			for (field in owner.fields.get())
				if (field.isPublic && field.kind.match(FVar(_, _))) field.name
		];
	}

	static function fieldPosition(owner:ClassType, name:String):Position {
		for (field in owner.fields.get()) {
			if (field.name == name) {
				return field.pos;
			}
		}
		return owner.pos;
	}

	/**
		The `render` field names a static function by its full dotted path in
		the render package. It is read, not typed: the function is server HXX,
		which this browser compile cannot type, so only its module file must
		exist here. The server compile checks the function itself.
	**/
	static function renderReference(expression:Expr, parameters:Array<String>):BlockRender {
		final pack = Context.definedValue(RENDER_PACKAGE_DEFINE);
		if (pack == null || pack == "" || pack == "1") {
			return Context.error('WPX6122: dynamic blocks need -D ${RENDER_PACKAGE_DEFINE}=<package>, the server package whose functions render blocks.',
				expression.pos);
		}
		final example = pack + ".CardView.render";
		final segments = dottedPath(expression);
		if (segments == null || segments.length < 2) {
			return Context.error('WPX6122: render must be the full path of a static function in ${pack}, such as ${example}.', expression.pos);
		}
		final className = segments.slice(0, segments.length - 1).join(".");
		final methodName = segments[segments.length - 1];
		if (!StringTools.startsWith(className, pack + ".")) {
			return
				Context.error('WPX6122: render must name a function in the package ${pack} by its full path, such as ${example}; found ${segments.join(".")}. Do not import it into the editor entry.',
				expression.pos);
		}
		final classSegments = className.split(".");
		final typeName = classSegments.pop();
		if (!TYPE_SEGMENT.match(typeName) || !METHOD_SEGMENT.match(methodName) || !Lambda.foreach(classSegments, PACKAGE_SEGMENT.match)) {
			return Context.error('WPX6122: render must be <package>.<Class>.<function>, found ${segments.join(".")}.', expression.pos);
		}
		final modulePath = className.split(".").join("/") + ".hx";
		final found = try {
			Context.resolvePath(modulePath);
			true;
		} catch (_:haxe.Exception) {
			false;
		};
		if (!found) {
			return Context.error('WPX6122: render names ${className}, but no source root has ${modulePath}.', expression.pos);
		}
		return {className: className, methodName: methodName, parameters: parameters};
	}

	static function dottedPath(expression:Expr):Null<Array<String>> {
		return switch expression.expr {
			case EConst(CIdent(name)): [name];
			case EField(owner, name):
				final prefix = dottedPath(owner);
				prefix == null ? null : prefix.concat([name]);
			case _: null;
		};
	}

	static function parseDeprecations(expression:Expr, currentOwner:ClassType):Array<StaticDeprecation> {
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: Context.error("WPX6114: deprecations must be an ordered literal array.", expression.pos);
		};
		final result:Array<StaticDeprecation> = [];
		final versions:Map<String, Bool> = [];
		for (entry in entries) {
			final marker = markerCall(entry);
			final oldOwner = shapeOwner(marker.shape);
			final oldAttributes = BlockAttributeDeriver.derive(marker.shape);
			requireExplicitDefaults(oldOwner, oldAttributes, "deprecated static block");
			final fields = objectFields(marker.options, "WPX6114", "StaticBlock.deprecated options");
			requireAllowedAndRequired(fields, DEPRECATION_FIELDS, ["version", "save", "migrate"], "WPX6114", marker.options.pos);
			final version = literalString(fields.get("version"), "WPX6114", "deprecation version");
			if (!SEMVER.match(version) || versions.exists(version)) {
				Context.error('WPX6114: deprecation version ${version} must be unique semantic version text.', fields.get("version").pos);
			}
			versions.set(version, true);
			final save = fields.get("save");
			final migrate = fields.get("migrate");
			final isEligible = fields.get("isEligible");
			validateView(save, "wordpress.hx.gutenberg.block.SaveProps", oldOwner, "deprecated save", "WPX6115");
			validateMigration(migrate, oldOwner, currentOwner);
			if (isEligible != null) {
				validateEligibility(isEligible, oldOwner);
			}
			result.push({
				version: version,
				attributes: oldAttributes,
				save: save,
				migrate: migrate,
				isEligible: isEligible,
				position: entry.pos
			});
		}
		return result;
	}

	static function markerCall(expression:Expr):{final shape:Expr; final options:Expr;} {
		return switch expression.expr {
			case ECall({expr: EField(ownerExpression, "deprecated")}, [shape, options]):
				final owner = Context.typeExpr(ownerExpression);
				final exact = switch owner.expr {
					case TTypeExpr(TClassDecl(reference)): final declaration = reference.get(); declaration.module == "wordpress.hx.gutenberg.block.StaticBlock" && declaration.name == "StaticBlock";
					case _: false;
				};
				if (!exact) {
					Context.error("WPX6114: deprecation entries must use wordpress.hx.gutenberg.block.StaticBlock.deprecated.", expression.pos);
				}
				{shape: shape, options: options};
			case _:
				Context.error("WPX6114: deprecation entries must be StaticBlock.deprecated(AttributeClass, {...}) calls.", expression.pos);
		};
	}

	static function validateView(expression:Expr, propsPath:String, attributesOwner:ClassType, label:String, code:String):Void {
		final type = Context.follow(Context.typeof(expression));
		final signature = switch type {
			case TFun(arguments, result) if (arguments.length == 1): {argument: arguments[0].t, result: result};
			case _:
				Context.error('${code}: ${label} must be a one-argument function, found ${TypeTools.toString(type)}.', expression.pos);
		};
		if (!propsOwn(signature.argument, propsPath, attributesOwner)) {
			Context.error('${code}: ${label} must accept ${propsPath}<${attributesOwner.module}.${attributesOwner.name}>.', expression.pos);
		}
		final browserNode = Context.getType("wordpress.hx.gutenberg.browser.BrowserNode");
		if (!Context.unify(signature.result, browserNode) || !Context.unify(browserNode, signature.result)) {
			Context.error('${code}: ${label} must return BrowserNode, found ${TypeTools.toString(signature.result)}.', expression.pos);
		}
	}

	static function validateMigration(expression:Expr, oldOwner:ClassType, currentOwner:ClassType):Void {
		final type = Context.follow(Context.typeof(expression));
		switch type {
			case TFun(arguments, result) if (arguments.length == 1):
				if (!sameOwner(arguments[0].t, oldOwner) || !sameOwner(result, currentOwner)) {
					Context.error('WPX6116: migrate must map ${identity(oldOwner)} to ${identity(currentOwner)} exactly.', expression.pos);
				}
			case _:
				Context.error('WPX6116: migrate must be a pure one-argument attribute function, found ${TypeTools.toString(type)}.', expression.pos);
		}
	}

	static function validateEligibility(expression:Expr, oldOwner:ClassType):Void {
		final type = Context.follow(Context.typeof(expression));
		switch type {
			case TFun(arguments, result) if (arguments.length == 1):
				if (!sameOwner(arguments[0].t, oldOwner) || !exactBool(result)) {
					Context.error('WPX6117: isEligible must map ${identity(oldOwner)} to Bool exactly.', expression.pos);
				}
			case _:
				Context.error('WPX6117: isEligible must be a one-argument predicate, found ${TypeTools.toString(type)}.', expression.pos);
		}
	}

	static function nativeDeprecation(deprecation:StaticDeprecation):Expr {
		final fields:Array<ObjectField> = [
			{field: "attributes", expr: BlockSchema.expression(deprecation.attributes, deprecation.position)},
			{field: "save", expr: deprecation.save},
			{field: "migrate", expr: deprecation.migrate}
		];
		if (deprecation.isEligible != null) {
			fields.push({field: "isEligible", expr: deprecation.isEligible});
		}
		return {expr: EObjectDecl(fields), pos: deprecation.position};
	}

	static function installCallback():Void {
		if (callbackInstalled) {
			return;
		}
		callbackInstalled = true;
		Context.onAfterGenerate(emitPlan);
	}

	static function emitPlan():Void {
		final output = Context.definedValue("wordpress_hx_static_block_plan");
		if (output == null || output == "" || output == "1") {
			Context.error("WPX6100: static blocks require -D wordpress_hx_static_block_plan=<path>.", Context.currentPos());
		}
		final candidate = Path.isAbsolute(output) ? output : Path.join([Sys.getCwd(), output]);
		final parent = FileSystem.fullPath(Path.directory(candidate));
		final resolved = Path.join([parent, Path.withoutDirectory(candidate)]);
		if (!FileSystem.exists(parent) || !FileSystem.isDirectory(parent) || FileSystem.exists(resolved)) {
			Context.error("WPX6100: static block plan parent must exist and the output file must be absent.", Context.currentPos());
		}
		plans.sort((left, right) -> compareText(left.name, right.name));
		final document = ObjectValue([
			field("schemaVersion", NumberValue("1")),
			field("profileId", StringValue(Context.definedValue("wordpress_hx_profile"))),
			field("generator", StringValue("wordpresshx-sdk061-static-block-v1")),
			field("blocks", ArrayValue([for (plan in plans) planValue(plan)])),
			field("policy", ObjectValue([
				field("editSaveBoundary", StringValue("distinct-typed-props")),
				field("missingAttributes", StringValue("explicit-default")),
				field("nullAttributes", StringValue("not-admitted")),
				field("deprecations", StringValue("ordered-immutable-source-and-byte-fixtures")),
				field("manualJavaScriptRegistration", BoolValue(false))
			]))
		]);
		File.saveContent(resolved, BlockJson.encode(document) + "\n");
		emitMetadata();
	}

	/**
		With `-D wordpress_hx_static_block_output=<directory>`, write each
		registered block's native `block.json` to `<directory>/blocks/<slug>/`.
	**/
	static function emitMetadata():Void {
		final output = Context.definedValue(OUTPUT_DEFINE);
		if (output == null) {
			return;
		}
		final root = Path.isAbsolute(output) ? output : Path.join([Sys.getCwd(), output]);
		if (output == "" || output == "1" || !FileSystem.exists(root) || !FileSystem.isDirectory(root)) {
			Context.error("WPX6118: -D " + OUTPUT_DEFINE + " must name an existing directory.", Context.currentPos());
		}
		for (plan in plans) {
			final slug = plan.name.substr(plan.name.indexOf("/") + 1);
			final blockRoot = Path.join([root, "blocks", slug]);
			final metadataPath = Path.join([blockRoot, "block.json"]);
			if (FileSystem.exists(metadataPath)) {
				Context.error("WPX6118: static block metadata output already exists: blocks/" + slug + "/block.json.", plan.position);
			}
			FileSystem.createDirectory(blockRoot);
			File.saveContent(metadataPath, BlockJson.encode(BlockEmitter.metadata(blockProfile(plan.position), plan.metadata)) + "\n");
		}
	}

	/** The exact block profile: `-D wordpress_hx_block_profile=<path>`, or the copy on the class path. */
	static function blockProfile(position:Position):BlockProfile {
		final cached = profile;
		if (cached != null) {
			return cached;
		}
		final configured = Context.definedValue(PROFILE_DEFINE);
		final path = configured == null || configured == "" || configured == "1" ? Context.resolvePath(PROFILE_RESOURCE) : configured;
		final absolute = FileSystem.fullPath(Path.isAbsolute(path) ? path : Path.join([Sys.getCwd(), path]));
		final loaded = BlockInputs.profile(absolute, position);
		profile = loaded;
		return loaded;
	}

	static function planValue(plan:StaticPlan):JsonValue {
		final fields = [
			field("name", StringValue(plan.name)),
			field("sourcePath", StringValue(plan.sourcePath)),
			field("attributes", BlockSchema.value(plan.attributes)),
			field("deprecations", ArrayValue([
				for (deprecation in plan.deprecations)
					ObjectValue([
						field("version", StringValue(deprecation.version)),
						field("attributes", BlockSchema.value(deprecation.attributes)),
						field("hasEligibility", BoolValue(deprecation.isEligible != null))
					])
			]))
		];
		final render = plan.render;
		if (render != null) {
			fields.push(field("render", ObjectValue([
				field("className", StringValue(render.className)),
				field("methodName", StringValue(render.methodName)),
				field("parameters", ArrayValue([for (parameter in render.parameters) StringValue(parameter)]))
			])));
		}
		return ObjectValue(fields);
	}

	static function shapeOwner(expression:Expr):ClassType {
		final typed = Context.typeExpr(expression);
		return switch typed.expr {
			case TTypeExpr(TClassDecl(reference)):
				final owner = reference.get();
				if (owner.params.length > 0) {
					Context.error("WPX6104: static block attribute classes cannot be generic.", expression.pos);
				}
				owner;
			case _:
				Context.error("WPX6104: static blocks require a concrete Haxe attribute class.", expression.pos);
		};
	}

	static function propsOwn(type:Type, propsPath:String, attributesOwner:ClassType):Bool {
		return switch Context.follow(type) {
			case TInst(reference, [attributeType]): final props = reference.get(); props.module == propsPath && props.name == propsPath.substr(propsPath.lastIndexOf(".")
					+ 1) && sameOwner(attributeType, attributesOwner);
			case _: false;
		};
	}

	static function sameOwner(type:Type, expected:ClassType):Bool {
		return switch Context.follow(type) {
			case TInst(reference, parameters): final actual = reference.get(); parameters.length == 0 && actual.module == expected.module && actual.name == expected.name;
			case _: false;
		};
	}

	static function exactBool(type:Type):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, parameters): final actual = reference.get(); parameters.length == 0 && actual.module == "StdTypes" && actual.name == "Bool";
			case _: false;
		};
	}

	/** Every attribute has a default, so a missing value has one meaning. Reported at the field. */
	static function requireExplicitDefaults(owner:ClassType, attributes:Array<BlockAttribute>, label:String):Void {
		for (attribute in attributes) {
			if (attribute.defaultValue == null) {
				final name = attribute.name;
				Context.error('WPX6105: ${label} attribute ${name} has no default; initialize the field, as in `public final ${name} = ...;`, or, where Haxe allows no initializer, add @:wpDefault(...).',
					fieldPosition(owner, name));
			}
		}
	}

	static function objectFields(expression:Expr, code:String, label:String):Map<String, Expr> {
		final result:Map<String, Expr> = [];
		switch expression.expr {
			case EObjectDecl(fields):
				for (entry in fields) {
					if (result.exists(entry.field)) {
						Context.error('${code}: duplicate ${label} field ${entry.field}.', entry.expr.pos);
					}
					result.set(entry.field, entry.expr);
				}
			case _:
				Context.error('${code}: ${label} must be a closed object literal.', expression.pos);
		}
		return result;
	}

	static function requireAllowedAndRequired(fields:Map<String, Expr>, allowed:Array<String>, required:Array<String>, code:String, position:Position):Void {
		for (name in fields.keys()) {
			if (!allowed.contains(name)) {
				Context.error('${code}: unknown field ${name}.', fields.get(name).pos);
			}
		}
		for (name in required) {
			if (!fields.exists(name)) {
				Context.error('${code}: missing required field ${name}.', position);
			}
		}
	}

	static function literalString(expression:Expr, code:String, label:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)) if (value != ""): value;
			case _: Context.error('${code}: ${label} must be a non-empty string literal.', expression.pos);
		};
	}

	static function sourcePath(position:Position):String {
		final file = Context.getPosInfos(position).file.split("\\").join("/");
		final cwd = Sys.getCwd().split("\\").join("/");
		return StringTools.startsWith(file, cwd + "/") ? file.substr(cwd.length + 1) : file;
	}

	static function identity(owner:ClassType):String {
		return owner.module + "." + owner.name;
	}

	static function field(name:String, value:JsonValue):JsonField {
		return {name: name, value: value};
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
#end
