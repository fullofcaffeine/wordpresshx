package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.react.ReactTypes.HookDependencies;

private typedef SettingsSelectors<T> = {
	function getEditorSettings():T;
}

@:jsRequire("@wordpress/data", "useSelect")
private extern function useSelect<T>(mapSelect:(String->SettingsSelectors<T>)->T, dependencies:HookDependencies):T;

/**
	Exact `core/editor` `getEditorSettings` selector boundary: the settings
	that WordPress passed to the editor, after the PHP filter
	`block_editor_settings_all`. The settings' type is the caller's claim
	about the keys it reads; callers read only their own key and check its
	values.
**/
class EditorSettings {
	private static final STORE = "core/editor";

	public static inline function current<T>():T {
		return useSelect(select -> select(STORE).getEditorSettings(), []);
	}
}
