package wordpresshx._internal;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.ExprTools;
import wordpresshx.WordPress;
import wordpresshx._internal.PluginError;
import wordpresshx._internal.PluginErrors;
import wordpresshx.plan.PluginPlanRules;

/** The admin screen that an admin URL opens. */
private enum AdminUrlScreen {
	/** A settings page of the plugin, by its settings class. */
	SettingsPageScreen;

	/** The list of the posts of a post type of the plugin, by its post type class. */
	PostListScreen;

	/** The screen that adds a post of a post type of the plugin, by its post type class. */
	NewPostScreen;
}

/**
	The compile-time half of `SettingsPage.url`, `PostTypes.listUrl` and
	`PostTypes.newUrl`. Each names a settings class or a post type class of
	the plugin, which these functions resolve into the page slug or the post
	type name that the plugin's registration uses, and then expands to
	WordPress's `admin_url()` with the path of that screen
	(`PluginPlanRules.settingsPagePath`, `postTypeListPath`,
	`postTypeNewPath`), checked at run time into a `ValidatedUrl`
	(`wordpress.hx.output._internal.CheckedUrl`).

	A link is written only by server HXX, so they expand only in the
	reflaxe.php compile of the markup package, and only in a class of the
	package that `wordpress-hx-markup-lane` names: that compile also
	compiles the project code that markup calls. wphx gives that compile the
	slugs and names of the plugin plan, which the registration uses too:
	`wordpress-hx-settings-pages` holds an entry `<class>=<page slug>` for
	each settings page, and `wordpress-hx-post-types` an entry
	`<class>=<post type name>` for each post type, separated by `;`. The
	editor's compile of the markup package (`-D wordpress-hx-ide`) has no
	plan and gets a stand-in; any other compile without them is a defect.

	The stock compiles type only the signatures of markup functions
	(`WordPress.markupLane`), so a call that they type is outside a markup
	function's body: in other code, which is refused, or in a field
	initializer of the markup package, which gets a stand-in that the stock
	output never holds.
**/
@:access(wordpresshx.WordPress)
final class AdminUrlMacros {
	static final CLASS_PATH = ~/^[A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)*$/;

	public static function settingsPage(settings:Null<Expr>):Expr {
		return url(settings, "SettingsPage.url", "SyncSettings", SettingsPageScreen);
	}

	public static function postList(postType:Null<Expr>):Expr {
		return url(postType, "PostTypes.listUrl", "Task", PostListScreen);
	}

	public static function newPost(postType:Null<Expr>):Expr {
		return url(postType, "PostTypes.newUrl", "Task", NewPostScreen);
	}

	static function url(argument:Null<Expr>, call:String, example:String, screen:AdminUrlScreen):Expr {
		final position = Context.currentPos();
		if (WordPress.isDisplayRequest()) {
			final statements = argument == null || WordPress.isNullLiteral(argument) ? [] : [argument];
			// Without a markup package, the project has no `ValidatedUrl` on its class path.
			final known = try Context.getType("wordpress.hx.output.ValidatedUrl") != null catch (error:haxe.Exception) false;
			statements.push(known ? macro @:pos(position) (null : wordpress.hx.output.ValidatedUrl) : macro null);
			return macro $b{statements};
		}
		WordPress.refuseEmptyCall(call, [argument], call + "(" + example + ")");
		if (!Context.defined("reflaxe_php_profile")) {
			return outsideMarkupBody(call, position);
		}
		final lane = Context.definedValue("wordpress-hx-markup-lane");
		final local = Context.getLocalClass();
		final caller = local == null ? null : local.get().pack.concat([local.get().name]).join(".");
		if (lane != null && (caller == null || !StringTools.startsWith(caller, lane + "."))) {
			// Project code outside the package that markup calls, which only this compile types in full.
			refuseOutsideMarkup(call, caller, lane, position);
		}
		final planned = plannedNames(screen, position);
		final className = classArgument(argument, call, planned == null ? example : plannedExample(planned, example));
		if (planned == null) {
			if (!Context.defined(WordPress.IDE_DEFINE)) {
				PluginErrors.WordPressHxDefect.fatal("wphx compiled the markup package without the settings pages and post types of the plan, which `"
					+ call
					+ "` links to", position);
			}
			return standIn(position);
		}
		final name = planned.get(className);
		if (name == null) {
			return switch screen {
				case SettingsPageScreen:
					PluginErrors.SettingsUrlNotListed.fail("`"
						+ call
						+ "` names the class `"
						+ className
						+ "`, which `settings` of `WordPress.plugin` does not list as a settings class",
						WordPress.simpleName(className), argument.pos);
				case PostListScreen | NewPostScreen:
					PluginErrors.PostTypeUrlNotDeclared.fail("`"
						+ call
						+ "` names the class `"
						+ className
						+ "`, which `postTypes` of `WordPress.plugin` does not declare as a post type",
						WordPress.simpleName(className), argument.pos);
			};
		}
		final path = switch screen {
			case SettingsPageScreen: PluginPlanRules.settingsPagePath(name);
			case PostListScreen: PluginPlanRules.postTypeListPath(name);
			case NewPostScreen: PluginPlanRules.postTypeNewPath(name);
		};
		return macro @:pos(position) wordpress.hx.output._internal.CheckedUrl.of(wordpresshx._internal.AdminUrl.of($v{path}));
	}

	/**
		A call in a stock compile: a stand-in in a field initializer of the
		markup package, which reflaxe.php compiles, and an error anywhere
		else, where no server HXX can write the link.
	**/
	static function outsideMarkupBody(call:String, position:Position):Expr {
		final local = Context.getLocalClass();
		final className = local == null ? null : local.get().pack.concat([local.get().name]).join(".");
		if (className != null && WordPress.inMarkupPackage(className)) {
			return standIn(position);
		}
		return refuseOutsideMarkup(call, className, WordPress.markupPackage() ?? WordPress.defaultMarkupPackage(), position);
	}

	static function refuseOutsideMarkup<T>(call:String, className:Null<String>, markup:String, position:Position):T {
		final where = className == null ? "" : " in `" + className + "`";
		return PluginErrors.AdminUrlOutsideMarkup.fail("`"
			+ call
			+ "` is called"
			+ where
			+ ", outside the markup package `"
			+ markup
			+ "`, and only markup in that package writes the link it gives into HTML",
			call, markup, position);
	}

	/** The simple name of the first planned class, sorted, for the fix of a class that is not written by its name. */
	static function plannedExample(planned:Map<String, String>, example:String):String {
		final classes = [for (className in planned.keys()) className];
		classes.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		return classes.length == 0 ? example : WordPress.simpleName(classes[0]);
	}

	/**
		The class that `argument` names, written as its name: not a string, a
		variable, a call or a type conversion, which could name any class at
		run time. A name that Haxe cannot resolve is Haxe's own error.
	**/
	static function classArgument(argument:Expr, call:String, example:String):String {
		final castAt = WordPress.castPosition(argument);
		final typed = castAt == null ? Context.typeExpr(argument) : null;
		switch typed == null ? null : WordPress.unwrap(typed).expr {
			case TTypeExpr(TClassDecl(reference)):
				final owner = reference.get();
				return owner.pack.concat([owner.name]).join(".");
			case _:
		}
		// A class name written in quotes, or the class that a variable of type `Class<T>` holds, is the one the author meant.
		final held = switch typed == null ? null : Context.follow(typed.t) {
			case TAnonymous(_.get().status => AClassStatics(reference)): reference.get().name;
			case _: null;
		};
		final named = switch WordPress.unwrapped(argument).expr {
			case EConst(CString(name, _)) if (CLASS_PATH.match(name)): name;
			case _: held ?? example;
		};
		return PluginErrors.AdminUrlClassForm.fail("`" + call + "` is given `" + PluginError.quote(ExprTools.toString(argument))
			+ "`, not the name of a class", call + "(" + named + ")",
			castAt ?? argument.pos);
	}

	/**
		The page slugs or post type names of the plan by class, from the define
		that wphx passes to the markup compile, or null where it passes none:
		the editor's compile of the markup package, which has no plan.
	**/
	static function plannedNames(screen:AdminUrlScreen, position:Position):Null<Map<String, String>> {
		final define = screen == SettingsPageScreen ? "wordpress-hx-settings-pages" : "wordpress-hx-post-types";
		final value = Context.definedValue(define);
		if (value == null) {
			return null;
		}
		final names = new Map<String, String>();
		final entries = value.length == 0 ? [] : value.split(";");
		for (entry in entries) {
			final parts = entry.split("=");
			final valid = parts.length == 2
				&& CLASS_PATH.match(parts[0])
				&& !names.exists(parts[0])
				&& (screen == SettingsPageScreen ? PluginPlanRules.validSlug(parts[1]) : PluginPlanRules.validPostType(parts[1]));
			if (!valid) {
				PluginErrors.WordPressHxDefect.fatal("wphx gave Haxe the entry `" + PluginError.quote(entry) + "` of `" + define + "`, which it cannot read",
					position);
			}
			names.set(parts[0], parts[1]);
		}
		return names;
	}

	/**
		An empty `ValidatedUrl` that is never written into PHP: the stock
		output never holds a class of the markup package, and the editor's
		compile writes nothing.
	**/
	static function standIn(position:Position):Expr {
		return Context.storeTypedExpr({expr: TConst(TString("")), pos: position, t: Context.getType("wordpress.hx.output.ValidatedUrl")});
	}
}
#end
