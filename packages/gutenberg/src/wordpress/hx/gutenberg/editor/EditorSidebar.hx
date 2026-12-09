package wordpress.hx.gutenberg.editor;

import wordpress.hx.gutenberg.editor.EditorPlugins.RegisteredEditorPlugin;
import wordpress.hx.gutenberg.react.ReactTypes.ReactNode;

/**
	A sidebar of the block editor with its entry in the editor's Options menu,
	registered as one plugin of WordPress's editor plugin registry under one
	name for the plugin and its sidebar, as the Block Editor Handbook's
	PluginSidebar example does. `WordPress.plugin({editor: [Editor.sidebar(...)]})`
	registers its sidebars with it.
**/
class EditorSidebar {
	/**
		Register `view` as the content of the sidebar `name`, headed by `title`,
		which also labels its Options menu entry. With `postTypes`, only the
		editors of those post types show the sidebar and its entry. `view` is
		rendered as its own component, so its hooks run in the same order on
		every render, whichever post type the editor shows.
	**/
	public static function register(name:PluginName, title:String, postTypes:Array<PostTypeName>, view:Void->ReactNode):RegisteredEditorPlugin {
		final sidebar = SidebarName.parse(name.toString());
		final View = view;
		return EditorPlugins.register(name, () -> {
			final current = CurrentPost.typeName();
			final shown = postTypes.length == 0 || Lambda.exists(postTypes, postType -> postType.toString() == current);
			return <if {shown}>
				<PluginSidebarMoreMenuItem target={sidebar}>{title}</PluginSidebarMoreMenuItem>
				<PluginSidebar name={sidebar} title={title} isPinnable={true}><View /></PluginSidebar>
			<else>
				<></>
			</if>;
		});
	}
}
