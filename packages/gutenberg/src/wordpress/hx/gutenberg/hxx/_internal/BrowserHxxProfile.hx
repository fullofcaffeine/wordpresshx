package wordpress.hx.gutenberg.hxx._internal;

#if macro
import haxe.macro.Context;
import sys.io.File;
import wordpress.hx.build._internal.JsonObjectReader;
import wordpress.hx.build._internal.JsonObjectReader.JsonReadError;
import wordpress.hx.build._internal.JsonParser;

typedef BrowserHxxComponentProfile = {
	final tag:String;
	final haxeType:String;
	final propsType:String;
	final children:String;
	final request:String;
	final export:String;
}

typedef BrowserHxxProfileData = {
	final schemaVersion:Int;
	final profileId:String;
	final catalogRevision:String;
	final components:Array<BrowserHxxComponentProfile>;
	final hooks:Array<String>;
	final policy:{
		final rawJsxAllowed:Bool;
		final browserHxxRuntimeAllowed:Bool;
		final openAttributeSpreadsAllowed:Bool;
		final profileGeneratedOrCurated:String;
	};
}

typedef BrowserHxxCatalogData = {
	final schemaVersion:Int;
	final profileId:String;
	final catalogId:String;
	final catalogRevision:String;
	final components:Array<BrowserHxxComponentProfile>;
	final policy:{
		final privateApisAllowed:Bool;
		final experimentalApisAllowed:Bool;
		final componentCatalogGeneratedOrCurated:String;
	};
}

/**
	Loads and validates the exact compile-time browser HXX profile: the base
	catalog of the profile, plus the catalogs that
	`-D wordpress_hx_browser_hxx_catalog=<id>[,<id>...]` selects, merged in
	that order. Two catalogs may admit the same component, as the editor-plugin
	and data-store catalogs both admit `PanelBody`; the entries must then be
	identical, so that a tag means one Haxe type, props type, children rule and
	import, whichever catalogs a compile selects.
**/
class BrowserHxxProfile {
	private static final PROFILE_ID = ~/^[a-z][a-z0-9]*(?:-[a-z0-9]+)+$/;
	private static final CATALOG_ID = ~/^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
	private static final TAG = ~/^[A-Z][A-Za-z0-9]*$/;
	private static var cache:Map<String, BrowserHxxProfileData> = [];

	public static function current():BrowserHxxProfileData {
		final selected = Context.definedValue("wordpress_hx_profile");
		if (selected == null || !PROFILE_ID.match(selected)) {
			Context.error("WPX3200: browser HXX requires an exact wordpress_hx_profile define.", Context.currentPos());
		}

		final selectedCatalog = Context.definedValue("wordpress_hx_browser_hxx_catalog");
		final catalogIds = selectedCatalog == null ? [] : selectedCatalog.split(",");
		for (index in 0...catalogIds.length) {
			final catalogId = catalogIds[index];
			if (!CATALOG_ID.match(catalogId)) {
				Context.error('WPX3202: invalid browser HXX catalog ID ${catalogId}.', Context.currentPos());
			}
			if (catalogIds.indexOf(catalogId) != index) {
				Context.error('WPX3202: browser HXX catalog ${catalogId} is selected twice.', Context.currentPos());
			}
		}
		final cacheKey = selectedCatalog == null ? selected : '${selected}|${selectedCatalog}';
		final cached = cache[cacheKey];
		if (cached != null) {
			return cached;
		}

		final resource = 'wordpress/hx/gutenberg/profile/${selected}.browser-hxx.json';
		final path = try {
			Context.resolvePath(resource);
		} catch (_:haxe.Exception) {
			Context.error('WPX3201: no browser HXX profile data exists for ${selected}.', Context.currentPos());
		}
		Context.registerModuleDependency(Context.getLocalModule(), path);
		final profile = read(path, 'browser HXX profile data for ${selected}', BrowserHxxProfileReader.profile);
		validate(profile, selected);
		var resolved = profile;
		final origins = [for (component in profile.components) component.tag => "the base catalog"];
		for (catalogId in catalogIds) {
			resolved = mergeCatalog(resolved, loadCatalog(selected, catalogId), catalogId, origins);
		}
		cache[cacheKey] = resolved;
		return resolved;
	}

	/**
		Make the module being typed depend on the profile's data files: the
		base catalog and each selected catalog. Call it after `current()`,
		which checked the defines and found the files.

		`current()` reads the files once per compile and registers them only
		for the module that asks first. A compile server (`haxe --wait`)
		reuses a cached module unless one of its own dependencies changed, so
		every module whose HXX the profile lowered must name the files, or a
		changed catalog would leave that module's lowering as it was.
	**/
	public static function registerProfileFiles():Void {
		final selected = Context.definedValue("wordpress_hx_profile");
		final selectedCatalog = Context.definedValue("wordpress_hx_browser_hxx_catalog");
		final resources = ['wordpress/hx/gutenberg/profile/${selected}.browser-hxx.json'];
		for (catalogId in (selectedCatalog == null ? [] : selectedCatalog.split(","))) {
			resources.push('wordpress/hx/gutenberg/profile/${selected}.${catalogId}.browser-hxx.json');
		}
		final module = Context.getLocalModule();
		for (resource in resources) {
			Context.registerModuleDependency(module, Context.resolvePath(resource));
		}
	}

	public static function component(profile:BrowserHxxProfileData, tag:String):Null<BrowserHxxComponentProfile> {
		for (component in profile.components) {
			if (component.tag == tag) {
				return component;
			}
		}
		return null;
	}

	/** Keep JSON failures at the markup that requested the profile, before caching any data. */
	private static function read<T>(path:String, label:String, decode:JsonObjectReader->T):T {
		final value = try {
			JsonParser.parse(File.getContent(path));
		} catch (_:haxe.Exception) {
			Context.error('WPX3202: $label is malformed.', Context.currentPos());
		}
		return try {
			decode(JsonObjectReader.from(value, "root", "WPX3202"));
		} catch (error:JsonReadError) {
			Context.error('${error.code}: $label is malformed: ${error.message}.', Context.currentPos());
		}
	}

	private static function validate(profile:BrowserHxxProfileData, selected:String):Void {
		if (profile.schemaVersion != 1 || profile.profileId != selected || profile.catalogRevision != '${selected}/catalog-v1') {
			Context.error('WPX3202: browser HXX profile identity does not match ${selected}.', Context.currentPos());
		}
		if (profile.policy.rawJsxAllowed || profile.policy.browserHxxRuntimeAllowed || profile.policy.openAttributeSpreadsAllowed) {
			Context.error('WPX3202: browser HXX profile ${selected} weakens a fail-closed policy.', Context.currentPos());
		}

		validateComponents(profile.components, []);
	}

	private static function loadCatalog(selected:String, catalogId:String):BrowserHxxCatalogData {
		final resource = 'wordpress/hx/gutenberg/profile/${selected}.${catalogId}.browser-hxx.json';
		final path = try {
			Context.resolvePath(resource);
		} catch (_:haxe.Exception) {
			Context.error('WPX3201: no browser HXX catalog ${catalogId} exists for ${selected}.', Context.currentPos());
		}
		Context.registerModuleDependency(Context.getLocalModule(), path);
		final catalog = read(path, 'browser HXX catalog ${catalogId} for ${selected}', BrowserHxxProfileReader.catalog);
		if (catalog.schemaVersion != 1
			|| catalog.profileId != selected
			|| catalog.catalogId != catalogId
			|| catalog.catalogRevision != '${selected}/${catalogId}-v1') {
			Context.error('WPX3202: browser HXX catalog identity does not match ${selected}/${catalogId}.', Context.currentPos());
		}
		if (catalog.policy.privateApisAllowed || catalog.policy.experimentalApisAllowed) {
			Context.error('WPX3202: browser HXX catalog ${selected}/${catalogId} admits private or experimental APIs.', Context.currentPos());
		}
		return catalog;
	}

	/**
		The profile with the catalog's components added. A component that the
		base or an earlier catalog already admits is kept once when both entries
		are identical; `origins` names where each tag was admitted first.
	**/
	private static function mergeCatalog(profile:BrowserHxxProfileData, catalog:BrowserHxxCatalogData, catalogId:String,
			origins:Map<String, String>):BrowserHxxProfileData {
		validateComponents(catalog.components, []);
		final added:Array<BrowserHxxComponentProfile> = [];
		for (entry in catalog.components) {
			final existing = component(profile, entry.tag);
			if (existing == null) {
				added.push(entry);
				origins[entry.tag] = 'catalog ${catalogId}';
			} else if (!sameComponent(existing, entry)) {
				Context.error('WPX3202: browser HXX component ${entry.tag} differs between ${origins[entry.tag]} and catalog ${catalogId}.',
					Context.currentPos());
			}
		}
		return {
			schemaVersion: profile.schemaVersion,
			profileId: profile.profileId,
			catalogRevision: profile.catalogRevision,
			components: profile.components.concat(added),
			hooks: profile.hooks,
			policy: profile.policy
		};
	}

	private static function sameComponent(left:BrowserHxxComponentProfile, right:BrowserHxxComponentProfile):Bool {
		return left.haxeType == right.haxeType && left.propsType == right.propsType && left.children == right.children && left.request == right.request
			&& left.export == right.export;
	}

	private static function validateComponents(components:Array<BrowserHxxComponentProfile>, existing:Array<BrowserHxxComponentProfile>):Void {
		final seen = new Map<String, Bool>();
		for (component in existing) {
			seen[component.tag] = true;
		}
		for (component in components) {
			if (!TAG.match(component.tag) || seen.exists(component.tag)) {
				Context.error('WPX3202: invalid or duplicate browser HXX component ${component.tag}.', Context.currentPos());
			}
			if (component.request.charAt(0) != "@" || component.export != component.tag) {
				Context.error('WPX3202: invalid import identity for browser HXX component ${component.tag}.', Context.currentPos());
			}
			if (component.children != "required" && component.children != "optional" && component.children != "forbidden") {
				Context.error('WPX3202: invalid children contract for browser HXX component ${component.tag}.', Context.currentPos());
			}
			seen[component.tag] = true;
		}
	}
}
#end
