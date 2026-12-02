package wordpress.hx.compiler.php.profile;

import reflaxe.php.ir.PhpIdentifier;

/**
	One native `register_block_type` call. A block registers from its
	`block.json` directory, through a server render callback, or both.
**/
class WordPressBlockRegistration {
	static final BLOCK_NAME = ~/^[a-z0-9]+(?:-[a-z0-9]+)*\/[a-z0-9]+(?:-[a-z0-9]+)*$/;
	static final METADATA_DIRECTORY = ~/^[a-z0-9]+(?:-[a-z0-9]+)*(?:\/[a-z0-9]+(?:-[a-z0-9]+)*)*$/;

	public final blockName:String;
	public final renderCallback:Null<PhpIdentifier>;

	/** Plugin-relative directory that holds the block's `block.json`, such as `blocks/note`. **/
	public final metadataDirectory:Null<String>;

	public function new(blockName:String, renderCallback:Null<PhpIdentifier>, ?metadataDirectory:String) {
		if (blockName == null || !BLOCK_NAME.match(blockName) || (renderCallback == null && metadataDirectory == null)) {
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
