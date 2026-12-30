package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import haxe.macro.Type;
import haxe.macro.TypeTools;
import wordpress.hx.build._internal.JsonValue;
import wordpress.hx.build._internal.JsonValue.JsonField;
import wordpress.hx.gutenberg.block._internal.BlockInputs.fail;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockAttribute;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockContextProvider;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockProfile;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockDraft;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockReference;
import wordpress.hx.gutenberg.block._internal.BlockModel.BlockSession;
import wordpress.hx.gutenberg.block._internal.BlockModel.OwnedAsset;

/** Parses the closed ergonomic Haxe authoring object into a typed block draft. */
class BlockOptions {
	static final SLUG = ~/^[a-z][a-z0-9-]*$/;

	/** The `BlockCategory` values and the category each one writes. */
	static final CATEGORY_NAMES = [
		"Text" => "text",
		"Media" => "media",
		"Design" => "design",
		"Widgets" => "widgets",
		"Theme" => "theme",
		"Embed" => "embed"
	];

	static final SEMVER = ~/^[0-9]+\.[0-9]+(?:\.[0-9]+)?(?:-[0-9A-Za-z.-]+)?$/;
	static final ATTRIBUTE_NAME = ~/^[A-Za-z][A-Za-z0-9]*$/;

	/** Every `block.json` field an author may declare; `assets` lists owned asset IDs. */
	static final AUTHORING_FIELDS = [
		"name",
		"title",
		"apiVersion",
		"category",
		"description",
		"icon",
		"keywords",
		"version",
		"textdomain",
		"parent",
		"ancestor",
		"allowedBlocks",
		"usesContext",
		"providesContext",
		"supports",
		"styles",
		"variations",
		"assets"
	];

	/** The `AUTHORING_FIELDS` a block registered by `StaticBlock.register` may declare; its assets are derived. */
	public static final METADATA_FIELDS = [for (name in AUTHORING_FIELDS) if (name != "assets") name];

	/**
		The assets a block registered by `StaticBlock.register` or
		`DynamicBlock.register` may name besides its editor script: its
		front-end stylesheet and its view script, each a `file:` reference
		relative to `block.json` that the caller places there.
	**/
	public static final REGISTERED_ASSET_FIELDS = ["style", "viewScript"];

	static final STYLE_REFERENCE = ~/^file:\.\/[a-z0-9][a-z0-9-]*\.css$/;
	static final SCRIPT_REFERENCE = ~/^file:(?:\.\/|(?:\.\.\/)+)[a-z0-9][a-z0-9-]*(?:\/[a-z0-9][a-z0-9-]*)*\.js$/;
	static final CONTEXT_NAME = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	static final BOOLEAN_SUPPORTS = [
		"anchor",
		"alignWide",
		"allowedBlocks",
		"className",
		"customClassName",
		"customCSS",
		"html",
		"inserter",
		"renaming",
		"visibility",
		"multiple",
		"reusable",
		"lock",
		"contentRole",
		"listView",
		"splitting"
	];
	static final NESTED_SUPPORTS:Map<String, Array<String>> = [
		"color" => [
			"background",
			"gradients",
			"link",
			"text",
			"heading",
			"button",
			"enableContrastChecker"
		],
		"dimensions" => ["aspectRatio", "height", "minHeight", "width"],
		"filter" => ["duotone"],
		"typography" => [
			"fontSize",
			"lineHeight",
			"textAlign",
			"textColumns",
			"textDecoration",
			"textIndent",
			"textTransform",
			"writingMode",
			"fitText"
		]
	];

	public static function parse(session:BlockSession, attributes:Array<BlockAttribute>, options:Expr):BlockDraft {
		final fields = objectFields(options);
		for (name in fields.keys()) {
			if (!AUTHORING_FIELDS.contains(name)) {
				if (session.profile.forbiddenMetadata.exists(name)) {
					fail("WPX6021", "metadata key " + name + " is forbidden by wp70-release: " + session.profile.forbiddenMetadata.get(name),
						fields.get(name).pos);
				}
				fail("WPX6020", "unknown block declaration key " + name, fields.get(name).pos);
			}
		}
		for (required in ["name", "title", "category", "assets"]) {
			if (!fields.exists(required)) {
				fail("WPX6022", "block declaration is missing required field " + required, options.pos);
			}
		}
		return draft(session.profile, attributes, fields, options.pos, name -> {
			final assets = assetValues(session, name, fields.get("assets"));
			if (![for (asset in assets) asset.metadataKey].contains("editorScript")) {
				fail("WPX6026", "every SDK-060 block needs an owned editorScript so client registration can be proven", fields.get("assets").pos);
			}
			assets;
		});
	}

	/**
		Metadata of a block whose browser registration is declared in the same
		Haxe call (`StaticBlock.register`). The caller has already checked the
		field names against `METADATA_FIELDS` and that `name`, `title`, and
		`category` exist. In addition to the shared editor bundle, wphx
		may give a block its own style and front-end scripts.
	**/
	public static function registeredDraft(profile:BlockProfile, attributes:Array<BlockAttribute>, fields:Map<String, Expr>, position:Position):BlockDraft {
		return draft(profile, attributes, fields, position, name -> {
			final slug = name.substr(name.indexOf("/") + 1);
			final declared:Array<OwnedAsset> = [];
			for (metadataKey in REGISTERED_ASSET_FIELDS) {
				final expression = fields.get(metadataKey);
				if (expression == null) {
					continue;
				}
				final isStyle = metadataKey == "style";
				// A view can load a shared runtime before the block's own entry.
				// BlockEmitter groups references to the same metadata key in order.
				final references = switch expression.expr {
					case EArrayDecl(values) if (!isStyle && Context.defined("wordpress-hx-split-views") && values.length == 2): values;
					case _: [expression];
				};
				for (index => item in references) {
					final reference = literalString(item, "WPX6030", metadataKey);
					final pattern = isStyle ? STYLE_REFERENCE : SCRIPT_REFERENCE;
					if (!pattern.match(reference)) {
						fail("WPX6030",
							metadataKey
							+ " must be a file: reference to a "
							+ (isStyle ? ".css file beside block.json" : ".js file")
							+ ", found "
							+ reference,
							item.pos);
					}
					declared.push({
						id: slug + "-" + metadataKey + (index == 0 ? "" : "-" + index),
						blockName: name,
						metadataKey: metadataKey,
						kind: isStyle ? "style" : "script",
						referenceKind: FileReference,
						reference: reference,
						path: reference.substr("file:".length),
						owner: name,
						capabilityId: "",
						sha256: ""
					});
				}
			}
			// One editor script may serve several blocks: -D wordpress_hx_block_editor_script=<path from the plugin root>.
			final shared = Context.definedValue("wordpress_hx_block_editor_script");
			final editorScript:OwnedAsset = {
				id: slug + "-editor",
				blockName: name,
				metadataKey: "editorScript",
				kind: "script",
				referenceKind: FileReference,
				reference: shared == null ? "file:./editor.js" : "file:../../" + shared,
				path: shared == null ? "blocks/" + slug + "/editor.js" : shared,
				owner: name,
				capabilityId: "",
				sha256: ""
			};
				[editorScript].concat(declared);
		});
	}

	static function draft(profile:BlockProfile, attributes:Array<BlockAttribute>, fields:Map<String, Expr>, position:Position,
			resolveAssets:String->Array<OwnedAsset>):BlockDraft {
		final name = literalString(fields.get("name"), "WPX6023", "block name");
		if (!BlockInputs.isBlockName(name)) {
			fail("WPX6023", "block name must use namespace/slug lowercase syntax", fields.get("name").pos);
		}
		final title = printableText(fields.get("title"), "WPX6024", "block title");
		if (fields.exists("apiVersion") && literalInteger(fields.get("apiVersion"), "WPX6025", "apiVersion") != profile.apiVersion) {
			fail("WPX6025", "wp70-release block apiVersion must be " + profile.apiVersion, fields.get("apiVersion").pos);
		}
		final category = categoryValue(fields.get("category"));
		final description = fields.exists("description") ? printableText(fields.get("description"), "WPX6024", "block description") : null;
		final icon = fields.exists("icon") ? literalString(fields.get("icon"), "WPX6024", "block icon") : null;
		if (icon != null && !SLUG.match(icon)) {
			fail("WPX6024", "block icon must be a Dashicon-style slug", fields.get("icon").pos);
		}
		final keywords = fields.exists("keywords") ? stringArray(fields.get("keywords"), "WPX6024", "block keywords") : [];
		final version = fields.exists("version") ? literalString(fields.get("version"), "WPX6024", "block version") : null;
		if (version != null && !SEMVER.match(version)) {
			fail("WPX6024", "block version must be semantic version text", fields.get("version").pos);
		}
		final namespace = name.substr(0, name.indexOf("/"));
		final declaredTextdomain = fields.exists("textdomain") ? literalString(fields.get("textdomain"), "WPX6024", "block textdomain") : null;
		// In a plugin built with wphx the text domain is the plugin slug: the one tr and trn write and the
		// one its translation files carry. WordPress gives the block's editor script the translations of
		// block.json's textdomain, so a block in another namespace must still name the slug.
		final pluginSlug = Context.definedValue("wordpress-hx-project-id");
		if (pluginSlug != null && pluginSlug.length > 0 && declaredTextdomain != null && declaredTextdomain != pluginSlug) {
			fail("WPX6024",
				"block textdomain must be the plugin slug " + pluginSlug +
				": tr and trn translate with it, and WordPress gives the block's editor script the translations of block.json's textdomain; remove the textdomain option",
				fields.get("textdomain").pos);
		}
		final textdomain = pluginSlug != null
			&& pluginSlug.length > 0 ? pluginSlug : declaredTextdomain != null ? declaredTextdomain : namespace;
		if (!SLUG.match(textdomain)) {
			fail("WPX6024", "block textdomain must be a lowercase slug", fields.exists("textdomain") ? fields.get("textdomain").pos : fields.get("name").pos);
		}

		final parent = references(fields, "parent") ?? [];
		final ancestor = references(fields, "ancestor") ?? [];
		final allowedBlocks = references(fields, "allowedBlocks");
		final usesContext = fields.exists("usesContext") ? contextNames(fields.get("usesContext"), "usesContext") : [];
		final providesContext = fields.exists("providesContext") ? contextProviders(fields.get("providesContext"), attributes) : [];
		final supports = fields.exists("supports") ? supportsValue(profile, fields.get("supports")) : null;
		final styles = fields.exists("styles") ? BlockStyles.parse(fields.get("styles"), supports, name) : null;
		final variations = fields.exists("variations") ? BlockVariations.parse(fields.get("variations"), attributes, name) : null;
		final layoutExpr = fields.exists("supports") ? objectFields(fields.get("supports")).get("layout") : null;
		final assets = resolveAssets(name);

		return {
			name: name,
			title: title,
			category: category,
			description: description,
			icon: icon,
			keywords: keywords,
			version: version,
			textdomain: textdomain,
			parent: parent,
			ancestor: ancestor,
			allowedBlocks: allowedBlocks == null ? null : {
				blocks: allowedBlocks,
				position: fields.get("allowedBlocks").pos
			},
			usesContext: usesContext,
			providesContext: providesContext,
			supports: supports,
			styles: styles,
			variations: variations == null ? null : variations.json,
			variationTemplates: variations == null ? [] : variations.templates,
			layoutSupport: layoutExpr == null || isFalse(layoutExpr) ? null : layoutExpr.pos,
			attributes: attributes,
			assets: assets,
			position: position
		};
	}

	static function objectFields(expression:Expr):Map<String, Expr> {
		final result:Map<String, Expr> = [];
		switch expression.expr {
			case EObjectDecl(fields):
				for (field in fields) {
					if (result.exists(field.field)) {
						fail("WPX6020", "duplicate block declaration key " + field.field, field.expr.pos);
					}
					result.set(field.field, field.expr);
				}
			case _:
				fail("WPX6020", "Block.define metadata must be a closed object literal", expression.pos);
		}
		return result;
	}

	/**
		A `BlockCategory` value, written as `BlockCategory.Widgets` or, where
		the expected type resolves it, as `Widgets`.
	**/
	static function categoryValue(expression:Expr):String {
		final typed = try {
			Context.typeExpr(macro @:pos(expression.pos) ($expression : wordpress.hx.gutenberg.block.BlockCategory));
		} catch (_:haxe.Exception) {
			null;
		};
		final name = typed == null ? null : categoryField(typed);
		if (name == null) {
			fail("WPX6027", "block category must use wordpress.hx.gutenberg.block.BlockCategory, found " + TypeTools.toString(Context.typeof(expression)),
				expression.pos);
		}
		final value = CATEGORY_NAMES.get(name);
		if (value == null) {
			fail("WPX6027", "category must use a typed BlockCategory value", expression.pos);
		}
		return value;
	}

	/** The `BlockCategory` value a typed category expression names, or null. */
	static function categoryField(expression:TypedExpr):Null<String> {
		return switch expression.expr {
			case TParenthesis(inner) | TCast(inner, null) | TMeta(_, inner): categoryField(inner);
			case TField(_, FStatic(owner, field)) if (owner.get().module == "wordpress.hx.gutenberg.block.BlockCategory"): field.get().name;
			// An enum abstract value may arrive inlined as its constant.
			case TConst(TString(value)): Lambda.find([for (name in CATEGORY_NAMES.keys()) name], name -> CATEGORY_NAMES.get(name) == value);
			case _: null;
		};
	}

	/**
		`parent`, `ancestor` or `allowedBlocks`, or null when it is not
		written: an array literal of block references
		(`BlockReferences.resolve`), each a block's attributes class, a
		`CoreBlock` value or another plugin's block (`ForeignBlock.named`), as
		the block names WordPress reads. The list names each block once. An
		empty `parent` or `ancestor` would let the block in nowhere, so it is
		an error; an empty `allowedBlocks` admits only the blocks whose
		`parent` names this one, as WordPress reads it
		(`canInsertBlockTypeUnmemoized` in the block editor's store).
	**/
	static function references(fields:Map<String, Expr>, name:String):Null<Array<BlockReference>> {
		final expression = fields.get(name);
		if (expression == null) {
			return null;
		}
		final entries = switch expression.expr {
			case EArrayDecl(values): values;
			case _: fail("WPX6134",
					"`"
					+ name
					+ "` is `"
					+ ExprTools.toString(expression)
					+ "`, not an array literal. Fix: Write `"
					+ name
					+ ": [...]` with the blocks it names.",
					expression.pos);
		};
		if (entries.length == 0 && name != "allowedBlocks") {
			fail("WPX6134", "`"
				+ name
				+ "` is empty, so the block may be placed nowhere. Fix: Name the blocks in `"
				+ name
				+ "`, or remove it.",
				expression.pos);
		}
		final named:Array<BlockReference> = [];
		for (entry in entries) {
			final resolved = BlockReferences.resolve(entry, "`" + name + "` entry", false, true);
			if (Lambda.exists(named, reference -> reference.name == resolved.name) && resolved.name != "") {
				fail("WPX6134", "`" + name + "` names `" + resolved.name + "` twice. Fix: Remove one of them.", entry.pos);
			}
			named.push({name: resolved.name, position: entry.pos});
		}
		return named;
	}

	/**
		Context names: a namespaced name such as `wordpresshx/tone`, as a
		plugin's block provides it, or a camel-case name such as `postId`, as
		WordPress's own blocks and render_block() provide them.
	**/
	static function contextNames(expression:Expr, label:String):Array<String> {
		final values = stringArray(expression, "WPX6028", label);
		for (value in values) {
			if (!BlockInputs.isBlockName(value) && !CONTEXT_NAME.match(value)) {
				fail("WPX6028", label + " contains an invalid context name " + value, expression.pos);
			}
		}
		return values;
	}

	static function contextProviders(expression:Expr, attributes:Array<BlockAttribute>):Array<BlockContextProvider> {
		final attributeNames = [for (attribute in attributes) attribute.name];
		final result:Array<BlockContextProvider> = [];
		switch expression.expr {
			case EArrayDecl(values):
				for (value in values) {
					final fields = objectFields(value);
					for (name in fields.keys()) {
						if (!["name", "attribute"].contains(name)) {
							fail("WPX6028", "unknown providesContext field " + name, fields.get(name).pos);
						}
					}
					if (!fields.exists("name") || !fields.exists("attribute")) {
						fail("WPX6028", "providesContext entries need name and attribute", value.pos);
					}
					final name = literalString(fields.get("name"), "WPX6028", "context name");
					final attribute = literalString(fields.get("attribute"), "WPX6028", "context attribute");
					if (!BlockInputs.isBlockName(name) || !ATTRIBUTE_NAME.match(attribute) || !attributeNames.contains(attribute)) {
						fail("WPX6028", "provided context must reference a declared attribute by a namespaced name", value.pos);
					}
					if ([for (entry in result) entry.name].contains(name)) {
						fail("WPX6028", "duplicate provided context " + name, value.pos);
					}
					result.push({name: name, attribute: attribute});
				}
			case _:
				fail("WPX6028", "providesContext must be an array of typed context mappings", expression.pos);
		}
		result.sort((left, right) -> compareText(left.name, right.name));
		return result;
	}

	static function supportsValue(profile:BlockProfile, expression:Expr):JsonValue {
		final fields = objectFields(expression);
		final values:Array<JsonField> = [];
		for (name in fields.keys()) {
			if (!profile.allowedSupports.exists(name)) {
				fail("WPX6029", "supports key " + name + " is unavailable in wp70-release", fields.get(name).pos);
			}
			final value = if (BOOLEAN_SUPPORTS.contains(name)) {
				BoolValue(literalBoolean(fields.get(name), "WPX6029", "supports." + name));
			} else if (name == "align") {
				alignmentValue(fields.get(name));
			} else if (name == "layout") {
				BlockSupports.layout(fields.get(name));
			} else if (name == "spacing") {
				BlockSupports.spacing(fields.get(name));
			} else if (NESTED_SUPPORTS.exists(name)) {
				nestedBooleanObject(fields.get(name), NESTED_SUPPORTS.get(name), "supports." + name);
			} else {
				fail("WPX6029", "`supports." + name + "` is not typed yet. Fix: Remove `" + name + "`.", fields.get(name).pos);
			};
			values.push({name: name, value: value});
		}
		return ObjectValue(values);
	}

	static function alignmentValue(expression:Expr):JsonValue {
		return switch expression.expr {
			case EConst(CIdent("true")): BoolValue(true);
			case EConst(CIdent("false")): BoolValue(false);
			case EArrayDecl(values):
				final alignments:Array<JsonValue> = [];
				final seen:Map<String, Bool> = [];
				for (value in values) {
					requireType(value, "wordpress.hx.gutenberg.block.BlockAlignment", "WPX6029", "supports.align entry");
					final alignment = switch terminalName(value) {
						case "Wide": "wide";
						case "Full": "full";
						case "Left": "left";
						case "Center": "center";
						case "Right": "right";
						case _: fail("WPX6029", "align entries must use typed BlockAlignment values", value.pos);
					};
					if (seen.exists(alignment)) {
						fail("WPX6029", "duplicate block alignment " + alignment, value.pos);
					}
					seen.set(alignment, true);
					alignments.push(StringValue(alignment));
				}
				ArrayValue(alignments);
			case _:
				fail("WPX6029", "supports.align must be a boolean or typed BlockAlignment array", expression.pos);
		};
	}

	static function nestedBooleanObject(expression:Expr, allowed:Array<String>, label:String):JsonValue {
		final fields = objectFields(expression);
		final values:Array<JsonField> = [];
		for (name in fields.keys()) {
			if (!allowed.contains(name)) {
				fail("WPX6029", "unknown " + label + " key " + name, fields.get(name).pos);
			}
			values.push({name: name, value: BoolValue(literalBoolean(fields.get(name), "WPX6029", label + "." + name))});
		}
		return ObjectValue(values);
	}

	static function assetValues(session:BlockSession, blockName:String, expression:Expr):Array<OwnedAsset> {
		final fields = objectFields(expression);
		final result:Array<OwnedAsset> = [];
		final seenIds:Map<String, Bool> = [];
		for (metadataKey in fields.keys()) {
			if (!session.profile.allowedAssetKeys.exists(metadataKey)) {
				fail("WPX6030", "unknown or unsupported block asset metadata key " + metadataKey, fields.get(metadataKey).pos);
			}
			final ids = switch fields.get(metadataKey).expr {
				case EArrayDecl(_): stringArray(fields.get(metadataKey), "WPX6030", "asset ids");
				case _: [literalString(fields.get(metadataKey), "WPX6030", "asset id")];
			};
			for (id in ids) {
				if (seenIds.exists(id) || !session.assets.exists(id)) {
					fail("WPX6030", "block asset id is absent or duplicated: " + id, fields.get(metadataKey).pos);
				}
				seenIds.set(id, true);
				final asset = session.assets.get(id);
				if (asset.blockName != blockName || asset.metadataKey != metadataKey) {
					fail("WPX6030", "block asset " + id + " belongs to " + asset.blockName + "." + asset.metadataKey, fields.get(metadataKey).pos);
				}
				result.push(asset);
			}
		}
		result.sort((left, right) -> {
			final byKey = compareText(left.metadataKey, right.metadataKey);
			return byKey == 0 ? compareText(left.id, right.id) : byKey;
		});
		return result;
	}

	static function stringArray(expression:Expr, code:String, label:String):Array<String> {
		final result:Array<String> = [];
		switch expression.expr {
			case EArrayDecl(values):
				for (value in values) {
					final text = literalString(value, code, label + " entry");
					if (result.contains(text)) {
						fail(code, label + " contains duplicate " + text, value.pos);
					}
					result.push(text);
				}
			case _:
				fail(code, label + " must be an array literal", expression.pos);
		}
		return result;
	}

	static function printableText(expression:Expr, code:String, label:String):String {
		final value = literalString(expression, code, label);
		for (index in 0...value.length) {
			final character = value.charCodeAt(index);
			if (character < 0x20 || character == 0x7f) {
				fail(code, label + " contains a control character", expression.pos);
			}
		}
		return value;
	}

	static function literalString(expression:Expr, code:String, label:String):String {
		return switch expression.expr {
			case EConst(CString(value, _)) if (value != ""): value;
			case _: fail(code, label + " must be a non-empty string literal", expression.pos);
		};
	}

	static function literalInteger(expression:Expr, code:String, label:String):Int {
		return switch expression.expr {
			case EConst(CInt(value, _)):
				final parsed = Std.parseInt(value);
				parsed == null ? fail(code, label + " is outside the supported integer range", expression.pos) : parsed;
			case _: fail(code, label + " must be an integer literal", expression.pos);
		};
	}

	static function literalBoolean(expression:Expr, code:String, label:String):Bool {
		return switch expression.expr {
			case EConst(CIdent("true")): true;
			case EConst(CIdent("false")): false;
			case _: fail(code, label + " must be a boolean literal", expression.pos);
		};
	}

	static function isFalse(expression:Expr):Bool {
		return switch expression.expr {
			case EConst(CIdent("false")): true;
			case _: false;
		};
	}

	static function terminalName(expression:Expr):Null<String> {
		return switch expression.expr {
			case EConst(CIdent(name)): name;
			case EField(_, name): name;
			case _: null;
		};
	}

	static function requireType(expression:Expr, expectedName:String, code:String, label:String):Void {
		final actual = Context.typeof(expression);
		final expected = Context.getType(expectedName);
		if (!Context.unify(actual, expected)) {
			fail(code, label + " must use " + expectedName + ", found " + TypeTools.toString(actual), expression.pos);
		}
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
#end
