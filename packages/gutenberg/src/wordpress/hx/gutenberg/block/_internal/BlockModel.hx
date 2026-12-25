package wordpress.hx.gutenberg.block._internal;

#if macro
import haxe.macro.Expr.Position;
import haxe.macro.Type;
import wordpress.hx.build._internal.JsonValue;

typedef BlockProfile = {
	final profileId:String;
	final catalogRevision:String;
	final schemaUrl:String;
	final schemaSha256:String;
	final apiVersion:Int;
	final allowedMetadata:Map<String, Bool>;
	final forbiddenMetadata:Map<String, String>;
	final allowedSupports:Map<String, Bool>;
	final allowedAssetKeys:Map<String, String>;
	final allowedHandles:Map<String, String>;
}

enum AssetReferenceKind {
	FileReference;
	HandleReference;
}

typedef OwnedAsset = {
	final id:String;
	final blockName:String;
	final metadataKey:String;
	final kind:String;
	final referenceKind:AssetReferenceKind;
	final reference:String;
	final path:String;
	final owner:String;
	final capabilityId:String;
	final sha256:String;
}

typedef AttributeDefault = {
	final value:JsonValue;
	final position:Position;
}

typedef BlockAttribute = {
	final name:String;
	final typeName:String;
	final enumValues:Array<String>;
	final source:Null<String>;
	final selector:Null<String>;
	final htmlAttribute:Null<String>;
	final role:Null<String>;
	final defaultValue:Null<AttributeDefault>;

	/** The field's Haxe type, against which a value written for the attribute is checked. */
	final fieldType:Type;

	/** For an enum attribute, or an array of enum values, the stored word of each constructor or constant, by name. */
	final enumNames:Map<String, String>;
}

typedef BlockDraft = {
	final name:String;
	final title:String;
	final category:String;
	final description:Null<String>;
	final icon:Null<String>;
	final keywords:Array<String>;
	final version:Null<String>;
	final textdomain:String;
	final parent:Array<BlockReference>;
	final ancestor:Array<BlockReference>;
	final allowedBlocks:Null<AllowedBlocks>;
	final usesContext:Array<String>;
	final providesContext:Array<BlockContextProvider>;
	final supports:Null<JsonValue>;

	/** The block's styles, as `block.json`'s `styles` writes them; null when it declares none. */
	final styles:Null<JsonValue>;

	/** The block's variations, as `block.json`'s `variations` writes them; null when it declares none. */
	final variations:Null<JsonValue>;

	/** The inner blocks of each variation that gives some, for the checks after typing. */
	final variationTemplates:Array<VariationTemplate>;

	/** Where `supports.layout` is written, when it is not `false`: the block then lays out the blocks it holds. */
	final layoutSupport:Null<Position>;

	final attributes:Array<BlockAttribute>;
	final assets:Array<OwnedAsset>;
	final position:Position;
}

/**
	`allowedBlocks` as written, and where: an empty list is valid, and
	differs from none, as WordPress admits then only the blocks whose
	`parent` names the block.
**/
typedef AllowedBlocks = {
	final blocks:Array<BlockReference>;
	final position:Position;
}

/**
	One `Template.block` entry of a template, or of a variation's inner
	blocks: the block it names, where, and the entries it holds. `name` is
	empty for a plugin block that the entry named before `WordPress.plugin`
	declared the blocks (`BlockReferences.resolve`).
**/
typedef TemplateEntry = {
	final name:String;
	final classPath:Null<String>;
	final position:Position;
	final children:Array<TemplateEntry>;

	/**
		Whether the entry writes a list of inner blocks, even an empty one:
		where WordPress makes blocks follow a template, an empty list removes
		the blocks inside, and no list leaves them (synchronizeBlocksWithTemplate).
	**/
	final holds:Bool;
}

/** The inner blocks that a block's variation `variation` gives it, written at `position`. */
typedef VariationTemplate = {
	final variation:String;
	final entries:Array<TemplateEntry>;
	final position:Position;
}

/** A block named in `parent`, `ancestor` or `allowedBlocks`, where it is written. */
typedef BlockReference = {
	final name:String;
	final position:Position;
}

typedef BlockContextProvider = {
	final name:String;
	final attribute:String;
}

typedef BlockSession = {
	final generation:Int;
	final profile:BlockProfile;
	final profilePath:String;
	final assetManifestPath:String;
	final outputRoot:String;
	final assets:Map<String, OwnedAsset>;
	final drafts:Array<BlockDraft>;
	var finalized:Bool;
}
#end
