package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
 * Curated stable subset of the exact PluginDocumentSettingPanel props. The
 * title is required here: it is the header that opens the panel and its
 * entry in the editor's Preferences.
 */
@:ts.type("import('react').ComponentProps<typeof import('@wordpress/editor').PluginDocumentSettingPanel>")
typedef PluginDocumentSettingPanelProps = {
	final children:ReactNode;
	@:optional final className:String;
	final name:String;
	final title:String;
}
