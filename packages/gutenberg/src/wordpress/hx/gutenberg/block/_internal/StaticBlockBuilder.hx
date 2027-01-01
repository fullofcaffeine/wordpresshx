package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import haxe.macro.TypedExprTools;
import sys.FileSystem;
import sys.io.File;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockDraft;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockProfile;
import wordpress.hx.gutenberg.block._internal.BlockTransforms.BlockTransform;

private typedef StaticDeprecation = {
	final version:String;

	/** WordPress drops the current API version when validating an old save. Omission keeps its legacy wrapper behavior. */
	final apiVersion:Null<Int>;

	final attributes:Array<BlockAttribute>;
	final save:Expr;

	/** The save view as `pack.Class.method`, or empty when it is not a static function's name. */
	final savePath:String;

	final migrate:Expr;
	final isEligible:Null<Expr>;
	final position:Position;
}

private typedef StaticPlan = {
	final name:String;
	final metadata:BlockDraft;
	final attributes:Array<BlockAttribute>;
	final deprecations:Array<StaticDeprecation>;

	/** The block's `transforms`, from other blocks and to them; none for a dynamic block. */
	final transforms:Array<BlockTransform>;

	/** A dynamic block has no `save` view: the server renders its front end. */
	final isDynamic:Bool;

	/** The attributes class's path, such as `recipe.cards.Recipe`. */
	final attributesClass:String;

	/** The current save view as `pack.Class.method`; empty for a dynamic block or another expression. */
	final savePath:String;

	final sourcePath:String;
	final position:Position;
}

/**
	Compile-time checker and deterministic plan emitter for the blocks an
	editor entry registers: static blocks (`StaticBlock.register`) and dynamic
	blocks (`DynamicBlock.register`). Both share one plan and one `block.json`
	emitter.
**/
class StaticBlockBuilder {
	static final SEMVER = ~/^[0-9]+\.[0-9]+(?:\.[0-9]+)?(?:-[0-9A-Za-z.-]+)?$/;
	static final REGISTER_REQUIRED = ["name", "title", "category", "edit", "save"];
	static final REGISTER_FIELDS = BlockOptions.METADATA_FIELDS.concat(BlockOptions.REGISTERED_ASSET_FIELDS)
		.concat(["edit", "save", "deprecations", "transforms"]);
	static final DEPRECATION_FIELDS = ["version", "apiVersion", "save", "migrate", "isEligible"];
	static final DYNAMIC_REQUIRED = ["name", "title", "category", "edit"];
	static final DYNAMIC_FIELDS = BlockOptions.METADATA_FIELDS.concat(BlockOptions.REGISTERED_ASSET_FIELDS).concat(["edit"]);
	static final DYNAMIC_TYPES = ["string", "integer", "boolean"];
	static final PROFILE_DEFINE = "wordpress_hx_block_profile";
	static final PROFILE_RESOURCE = "wordpress/hx/gutenberg/profile/wp70-release.block-metadata.json";
	static final OUTPUT_DEFINE = "wordpress_hx_static_block_output";

	/*
		Each static that holds one compile's state has an initializer. A
		compile server (`haxe --wait`) keeps the macro interpreter between
		requests and resets only the statics that have one, so `profile`
		would otherwise keep the profile file as an earlier request read it.
	 */
	static var callbackInstalled = false;
	static var plans:Array<StaticPlan> = [];
	static var profile:Null<BlockProfile> = null;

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
				if (BlockOptions.METADATA_FIELDS.contains(field) || BlockOptions.REGISTERED_ASSET_FIELDS.contains(field)) field => value
		];
		final metadata = BlockOptions.registeredDraft(blockProfile(options.pos), currentAttributes, metadataFields, options.pos);
		final typedEdit = typeEdit(fields.get("edit"), currentOwner);
		Context.onAfterTyping(_ -> checkStaticEdit(typedEdit, name));
		final edit = Context.storeTypedExpr(typedEdit);
		final written = fields.get("save");
		// Typed once: the effect check reads this code, and the registration runs it.
		final typedSave = Context.typeExpr(written);
		validateViewType(typedSave.t, written.pos, "wordpress.hx.gutenberg.block.SaveProps", currentOwner, "save", "WPX6113");
		final save = SaveEffects.record(typedSave, written.pos, name, null, currentAttributes);
		final deprecationsExpression = fields.exists("deprecations") ? fields.get("deprecations") : macro @:pos(options.pos) [];
		final deprecations = parseDeprecations(deprecationsExpression, currentOwner, name);
		final transformsExpression = fields.get("transforms");
		final transforms = transformsExpression == null ? [] : BlockTransforms.parse(transformsExpression, currentOwner);
		addPlan(name, metadata, currentAttributes, deprecations, transforms, false, currentOwner, typedStaticFunctionPath(typedSave), options.pos);

		// WordPress holds an enum attribute as its string: each function that reads or returns the attributes gets a conversion.
		final hasEnums = EnumAttributeValues.has(currentAttributes);
		final nativeEdit = hasEnums ? readingView(edit, currentAttributes, true, edit.pos) : edit;
		final nativeSave = hasEnums ? readingView(save, currentAttributes, false, written.pos) : save;
		final nativeDeprecations:Array<Expr> = [
			for (deprecation in deprecations)
				nativeDeprecation(deprecation, currentAttributes)
		];
		final nativeArray:Expr = {expr: EArrayDecl(nativeDeprecations), pos: deprecationsExpression.pos};
		if (transformsExpression != null) {
			// A block without transforms keeps its registration as it was: `transforms` only where the block declares some.
			final from:Expr = {
				expr: EArrayDecl([
					for (transform in transforms)
						if (transform.direction == "from") BlockTransforms.native(transform, name)
				]),
				pos: transformsExpression.pos
			};
			final to:Expr = {
				expr: EArrayDecl([
					for (transform in transforms)
						if (transform.direction == "to") BlockTransforms.native(transform, name)
				]),
				pos: transformsExpression.pos
			};
			return macro @:pos(options.pos) @:privateAccess wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.registerTransforming($v{name},
				$nativeEdit, $nativeSave, $nativeArray, $from, $to);
		}
		return macro @:pos(options.pos) @:privateAccess wordpress.hx.gutenberg.block._internal.StaticBlockRuntime.register($v{name}, $nativeEdit, $nativeSave,
			$nativeArray);
	}

	/**
		Declares one dynamic block (`DynamicBlock.register`): the same
		`block.json` metadata and `edit` checks as a static block, and no
		`save`. The server renders the front end; in a WordPressHx plugin,
		`WordPress.plugin` names and checks that function.
	**/
	public static function registerDynamic(attributeShape:Expr, options:Expr):Expr {
		final owner = shapeOwner(attributeShape);
		final attributes = BlockAttributeDeriver.derive(attributeShape);
		requireExplicitDefaults(owner, attributes, "dynamic block");
		requireServerAttributes(owner, attributes);
		final fields = objectFields(options, "WPX6120", "DynamicBlock.register options");
		final transforms = fields.get("transforms");
		if (transforms != null) {
			BlockTransforms.refuseOnDynamic(transforms, owner);
		}
		requireAllowedAndRequired(fields, DYNAMIC_FIELDS, DYNAMIC_REQUIRED, "WPX6120", options.pos);
		final name = literalString(fields.get("name"), "WPX6111", "dynamic block name");
		if (!BlockInputs.isBlockName(name)) {
			Context.error("WPX6111: dynamic block name must use namespace/slug lowercase syntax.", fields.get("name").pos);
		}
		final metadataFields:Map<String, Expr> = [
			for (field => value in fields)
				if (BlockOptions.METADATA_FIELDS.contains(field) || BlockOptions.REGISTERED_ASSET_FIELDS.contains(field)) field => value
		];
		final metadata = BlockOptions.registeredDraft(blockProfile(options.pos), attributes, metadataFields, options.pos);
		final edit = Context.storeTypedExpr(typeEdit(fields.get("edit"), owner));
		addPlan(name, metadata, attributes, [], [], true, owner, "", options.pos);
		final nativeEdit = EnumAttributeValues.has(attributes) ? readingView(edit, attributes, true, edit.pos) : edit;
		return macro @:pos(options.pos) wordpress.hx.gutenberg.block._internal.DynamicBlockRuntime.register($v{name}, $nativeEdit);
	}

	/** One block per name. */
	static function addPlan(name:String, metadata:BlockDraft, attributes:Array<BlockAttribute>, deprecations:Array<StaticDeprecation>,
			transforms:Array<BlockTransform>, isDynamic:Bool, owner:ClassType, savePath:String, position:Position):Void {
		installCallback();
		for (plan in plans) {
			if (plan.name == name) {
				Context.error('WPX6111: duplicate block registration ${name}.', position);
			}
		}
		plans.push({
			name: name,
			metadata: metadata,
			attributes: attributes,
			deprecations: deprecations,
			transforms: transforms,
			isDynamic: isDynamic,
			attributesClass: owner.pack.concat([owner.name]).join("."),
			savePath: savePath,
			sourcePath: sourcePath(position),
			position: position
		});
	}

	/**
		A dynamic block keeps its attributes in its block comment, and the
		server function receives each one as a String, Int, or Bool, or as a
		constant of an enum abstract, which is its word.
	**/
	static function requireServerAttributes(owner:ClassType, attributes:Array<BlockAttribute>):Void {
		for (attribute in attributes) {
			final position = fieldPosition(owner, attribute.name);
			if (attribute.source != null) {
				Context.error('WPX6121: dynamic block attribute ${attribute.name} cannot use @:wpSource; a dynamic block saves no HTML to read it from.',
					position);
			}
			switch Context.follow(attribute.fieldType) {
				case TEnum(_.get().name => name, _):
					Context.error('WPX6121: dynamic block attribute ${attribute.name} has the Haxe enum ${name}, whose values the server render function cannot take. Fix: Declare `enum abstract ${name}(String) {${enumConstants(attribute)}}`.',
						position);
				case _ if (!DYNAMIC_TYPES.contains(attribute.typeName)):
					Context.error('WPX6121: dynamic block attribute ${attribute.name} must be String, Int, Bool, or an enum abstract over String, the types its server render function takes.',
						position);
				case _:
			}
		}
	}

	/** The constants of the enum abstract that takes the place of an enum attribute's type, with the same stored words. */
	static function enumConstants(attribute:BlockAttribute):String {
		return [
			for (name in EnumAttributeValues.names(EnumAttributeValues.choiceOf(attribute.fieldType)))
				'final ${name} = "${attribute.enumNames.get(name)}";'
		].join(" ");
	}

	static function fieldPosition(owner:ClassType, name:String):Position {
		for (field in owner.fields.get()) {
			if (field.name == name) {
				return field.pos;
			}
		}
		return owner.pos;
	}

	static function parseDeprecations(expression:Expr, currentOwner:ClassType, block:String):Array<StaticDeprecation> {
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
			final apiVersion:Null<Int> = switch fields.get("apiVersion") {
				case null: null;
				case {expr: EConst(CInt("3", null))}: 3;
				case invalid: Context.error("WPX6114: deprecation apiVersion must be the integer literal 3. Omit it for legacy wrapper classes.", invalid.pos);
			};
			final written = fields.get("save");
			final writtenMigrate = fields.get("migrate");
			final writtenEligibility = fields.get("isEligible");
			// Each callback is typed once: the effect check reads this code, and the registration runs it.
			final typedSave = Context.typeExpr(written);
			validateViewType(typedSave.t, written.pos, "wordpress.hx.gutenberg.block.SaveProps", oldOwner, "deprecated save", "WPX6115");
			final save = SaveEffects.record(typedSave, written.pos, block, version, oldAttributes);
			final typedMigrate = Context.typeExpr(writtenMigrate);
			validateMigration(typedMigrate.t, writtenMigrate.pos, oldOwner, currentOwner);
			final migrate = SaveEffects.recordMigration(typedMigrate, writtenMigrate.pos, block, version, oldAttributes);
			var isEligible:Null<Expr> = null;
			if (writtenEligibility != null) {
				final typedEligibility = Context.typeExpr(writtenEligibility);
				validateEligibility(typedEligibility.t, writtenEligibility.pos, oldOwner, oldAttributes);
				isEligible = SaveEffects.recordEligibility(typedEligibility, writtenEligibility.pos, block, version);
			}
			result.push({
				version: version,
				apiVersion: apiVersion,
				attributes: oldAttributes,
				save: save,
				savePath: typedStaticFunctionPath(typedSave),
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

	static function typeEdit(expression:Expr, attributesOwner:ClassType):TypedExpr {
		final edit = Context.typeExpr(expression);
		validateViewType(edit.t, expression.pos, "wordpress.hx.gutenberg.block.EditProps", attributesOwner, "edit", "WPX6112");
		return edit;
	}

	/**
		Only a dynamic block has a render callback for the preview endpoint.
		Follow the registered edit function and its typed helpers once their
		bodies are available. Another view in the same class or plugin can
		legitimately use the preview.
	**/
	static function checkStaticEdit(edit:TypedExpr, block:String):Void {
		final visited = new Map<String, Bool>();
		function body(owner:Ref<ClassType>, field:Ref<ClassField>):Null<TypedExpr> {
			final type = owner.get();
			final member = field.get();
			final key = type.module + "." + type.name + "." + member.name;
			if (visited.exists(key)) {
				return null;
			}
			visited.set(key, true);
			return member.expr();
		}

		function visit(expression:TypedExpr):Void {
			final implementation = switch expression.expr {
				case TField(_, FStatic(owner, field))
					if (owner.get().module == "wordpress.hx.gutenberg.block.ServerPreview"
						&& owner.get().name == "ServerPreview"
						&& field.get().name == "of"):
					Context.error('WPX6147: The edit view of the static block `${block}` uses `ServerPreview.of`, but the WordPress preview endpoint only renders dynamic blocks. Fix: Show the block\'s attributes in the edit view or register a dynamic block with a render function.',
						expression.pos);
				case TField(_, FStatic(owner, field) | FInstance(owner, _, field) | FClosure({c: owner}, field)):
					body(owner, field);
				case TNew(owner, _, _):
					final constructor = owner.get().constructor;
					constructor == null ? null : body(owner, constructor);
				case _: null;
			};
			if (implementation != null) {
				visit(implementation);
			}
			TypedExprTools.iter(expression, visit);
		}
		visit(edit);
	}

	static function validateViewType(viewType:Type, position:Position, propsPath:String, attributesOwner:ClassType, label:String, code:String):Void {
		final expression = {pos: position};
		final type = Context.follow(viewType);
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

	static function validateMigration(migrateType:Type, position:Position, oldOwner:ClassType, currentOwner:ClassType):Void {
		final expression = {pos: position};
		final type = Context.follow(migrateType);
		switch type {
			case TFun(arguments, result) if (arguments.length == 1):
				if (!sameOwner(arguments[0].t, oldOwner) || !sameOwner(result, currentOwner)) {
					Context.error('WPX6116: migrate must map ${identity(oldOwner)} to ${identity(currentOwner)} exactly.', expression.pos);
				}
			case _:
				Context.error('WPX6116: migrate must be a one-argument function from the old attributes to the current ones, found ${TypeTools.toString(type)}.',
					expression.pos);
		}
	}

	/**
		WordPress calls `isEligible` with the attributes of the block comment as
		stored (`rawBlock.attrs` in `@wordpress/blocks` 15.13.0), not with the old
		attributes, so it takes them as `CommentAttributes<Old>`.
	**/
	static function validateEligibility(eligibilityType:Type, position:Position, oldOwner:ClassType, oldAttributes:Array<BlockAttribute>):Void {
		final problem = switch Context.follow(eligibilityType) {
			case TFun([argument], result) if (commentOf(argument.t, oldOwner) && exactBool(result)): return;
			case TFun([argument], _) if (sameOwner(argument.t, oldOwner)):
				'`isEligible` takes `${oldOwner.name}`, but WordPress passes it the attributes of the block comment as they are stored, which hold none of the attributes read from the HTML and may hold values of another type.';
			case type: '`isEligible` must be a function from `CommentAttributes<${oldOwner.name}>` to `Bool`, found `${TypeTools.toString(type)}`.';
		};
		Context.error('WPX6117: ${problem} Fix: ${CommentAttributeReads.signatureFix(oldOwner, oldAttributes)}', position);
	}

	/** Whether `type` is `CommentAttributes<Old>` for the deprecation's attribute class `Old`. */
	static function commentOf(type:Type, oldOwner:ClassType):Bool {
		return switch Context.follow(type) {
			case TAbstract(reference, [old]): final view = reference.get(); view.module == "wordpress.hx.gutenberg.block.CommentAttributes" && view.name == "CommentAttributes" && sameOwner(old,
					oldOwner);
			case _: false;
		};
	}

	/** `view`, called with its enum attributes as constructors; `remembered` for an edit view (`EnumAttributeValues.reader`). */
	static function readingView(view:Expr, attributes:Array<BlockAttribute>, remembered:Bool, position:Position):Expr {
		final read = EnumAttributeValues.reader(attributes, remembered, position);
		return macro @:pos(position) wordpress.hx.gutenberg.block._internal.StoredAttributes.view($view, $read);
	}

	static function nativeDeprecation(deprecation:StaticDeprecation, currentAttributes:Array<BlockAttribute>):Expr {
		final position = deprecation.position;
		final oldEnums = EnumAttributeValues.has(deprecation.attributes);
		final fields:Array<ObjectField> = [
			{field: "attributes", expr: BlockSchema.expression(deprecation.attributes, deprecation.position)},
			{field: "save", expr: oldEnums ? readingView(deprecation.save, deprecation.attributes, false, position) : deprecation.save},
			{
				field: "migrate",
				expr: EnumAttributeValues.mapped(deprecation.migrate, deprecation.attributes, currentAttributes, false, position)
			}
		];
		if (deprecation.apiVersion != null) {
			fields.push({field: "apiVersion", expr: macro @:pos(position) $v{deprecation.apiVersion}});
		}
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
		// After typing, every edit and save view has run its InnerBlocksProps calls, and every block has its transforms.
		Context.onAfterTyping(types -> {
			BlockTransforms.checkUse([
				for (plan in plans)
					{name: plan.name, attributesClass: plan.attributesClass, transforms: plan.transforms}
			]);
			checkInnerBlocks();
			// The code of the save views, migrations and isEligible functions, with every function they reach (WPX6122, WPX6123).
			SaveEffects.check(types);
		});
		Context.onAfterGenerate(emitPlan);
	}

	static function checkInnerBlocks():Void {
		InnerBlocksBuilder.check([
			for (plan in plans)
				{
					name: plan.name,
					attributesClass: plan.attributesClass,
					isDynamic: plan.isDynamic,
					metadata: plan.metadata,
					transforms: plan.transforms,
					// A deprecation may reuse the current save view, when only the attributes changed: that view still saves the current form.
					deprecatedSaves: [
						for (deprecation in plan.deprecations)
							if (deprecation.savePath != plan.savePath) deprecation.savePath
					]
				}
		]);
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
		// Registration order: a WordPressHx plugin compares it with the plugin plan's order.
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

	static function deprecationValue(deprecation:StaticDeprecation):JsonValue {
		final fields = [
			field("version", StringValue(deprecation.version)),
			field("attributes", BlockSchema.value(deprecation.attributes)),
			field("hasEligibility", BoolValue(deprecation.isEligible != null))
		];
		if (deprecation.apiVersion != null) {
			fields.push(field("apiVersion", NumberValue(Std.string(deprecation.apiVersion))));
		}
		return ObjectValue(fields);
	}

	static function planValue(plan:StaticPlan):JsonValue {
		final fields = [
			field("name", StringValue(plan.name)),
			field("sourcePath", StringValue(plan.sourcePath)),
			field("attributes", BlockSchema.value(plan.attributes)),
			field("deprecations", ArrayValue([for (deprecation in plan.deprecations) deprecationValue(deprecation)]))
		];
		fields.push(field("kind", StringValue(plan.isDynamic ? "dynamic" : "static")));
		fields.push(field("attributesClass", StringValue(plan.attributesClass)));
		return ObjectValue(fields);
	}

	/** `pack.Class.method` for a view written as a static function's name; empty for another expression, such as a function literal. */
	static function typedStaticFunctionPath(typed:TypedExpr):String {
		return switch typed.expr {
			case TField(_, FStatic(owner, field)): owner.get().pack.concat([owner.get().name, field.get().name]).join(".");
			case _: "";
		};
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
	public static function requireExplicitDefaults(owner:ClassType, attributes:Array<BlockAttribute>, label:String):Void {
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
