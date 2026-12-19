package wordpress.hx.gutenberg.editor;

/**
 * Exact public `@wordpress/editor` 14.40.0 SlotFill component: a panel of the
 * editor's Document settings, below Status & Availability.
 *
 * `@:genes.jsxComponentProps` binds inline markup to the exact-profile Haxe
 * props while leaving the native SlotFill as the only runtime implementation.
 * WordPress names the panel `<plugin name>/<name>` in the user's
 * preferences, which keep whether it is open (closed at first) and whether
 * it is shown.
 */
@:genes.jsxComponentProps("wordpress.hx.gutenberg.editor.PluginDocumentSettingPanelProps")
@:jsRequire("@wordpress/editor", "PluginDocumentSettingPanel")
extern class PluginDocumentSettingPanel {}
