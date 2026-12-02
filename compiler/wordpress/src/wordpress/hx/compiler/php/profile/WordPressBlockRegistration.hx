package wordpress.hx.compiler.php.profile;

import reflaxe.php.ir.PhpIdentifier;

/**
	One native `register_block_type` call. A block registers from its
	`block.json` directory, through a server render callback, or both.
**/
class WordPressBlockRegistration {
	/**
		The block names every WordPress layer accepts, from Gutenberg's
		`registerBlockType` and the block.json schema: a namespace and a name,
		each a lowercase letter followed by lowercase letters, digits, or
		hyphens, joined by one slash. WordPress's PHP registry accepts a
		superset. The SDK's block macros use the same pattern.
	**/
	static final BLOCK_NAME = ~/^[a-z][a-z0-9-]*\/[a-z][a-z0-9-]*$/;

	static final METADATA_DIRECTORY = ~/^[a-z0-9][a-z0-9-]*(?:\/[a-z0-9][a-z0-9-]*)*$/;

	public final blockName:String;
	public final renderCallback:Null<PhpIdentifier>;

	/** Plugin-relative directory that holds the block's `block.json`, such as `blocks/note`. **/
	public final metadataDirectory:Null<String>;

	public static function isBlockName(name:String):Bool {
		return name != null && BLOCK_NAME.match(name);
	}

	public function new(blockName:String, renderCallback:Null<PhpIdentifier>, ?metadataDirectory:String) {
		if (!isBlockName(blockName) || (renderCallback == null && metadataDirectory == null)) {
			throw "WordPress block registration requires a namespace/name and a render callback or block.json directory";
		}
		if (metadataDirectory != null && !METADATA_DIRECTORY.match(metadataDirectory)) {
			throw "WordPress block metadata directory must be a plugin-relative lowercase path";
		}
		this.blockName = blockName;
		this.renderCallback = renderCallback;
		this.metadataDirectory = metadataDirectory;
	}
}
