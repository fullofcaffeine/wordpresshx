package wordpresshx.cli.project;

import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonParser.JsonParseError;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan.PluginSourceRange;
import wordpresshx.plan.PluginPlanCodec.PlanCodecError;
import wordpresshx.plan.PluginPlanRules;
import wordpresshx.plan.ThemePlan;
import wordpresshx.plan.ThemePlanCodec;

/**
	Read the theme plan that `WordPress.theme` wrote, and check every value
	again before anything is generated from it: the plan comes from a
	compile that project code, such as a project macro, could influence.
**/
class ThemePlanReader {
	/** Whether a plan document, as the typing compile wrote it, is a theme's. */
	public static function isTheme(source:String):Bool {
		return switch JsonParser.parse(source) {
			case ObjectValue(fields): Lambda.exists(fields, field -> field.name == "kind" && field.value.match(StringValue("theme")));
			case _: false;
		};
	}

	public static function decode(source:String, context:ProjectContext):ThemePlan {
		final plan = try {
			ThemePlanCodec.read(PluginPlanReader.planJson(JsonParser.parse(source)));
		} catch (error:JsonParseError) {
			invalid("theme compiler plan is malformed: " + error.message);
		} catch (error:PlanCodecError) {
			invalid(error.message);
		};
		check(plan, context);
		return plan;
	}

	static function check(plan:ThemePlan, context:ProjectContext):Void {
		expect(plan.slug, PluginPlanReader.configuredProjectId(context), "theme plan identity");
		if (!PluginPlanRules.validSlug(plan.slug)) {
			invalid("theme plan slug is outside the WordPress policy");
		}
		expect(plan.profile, context.profileId(), "theme plan profile");
		expect(plan.profile, "wp70-release", "theme producer profile");
		for (entry in [
			{value: plan.name, label: "name"},
			{value: plan.description, label: "description"},
			{value: plan.version, label: "version"},
			{value: plan.author, label: "author"},
			{value: plan.license, label: "license"}
		]) {
			if (!PluginPlanRules.safeHeaderValue(entry.value) || !PluginPlanRules.printableAscii(entry.value)) {
				invalid("theme " + entry.label + " is not a safe printable ASCII header value");
			}
		}
		if (!PluginPlanRules.validVersion(plan.version)) {
			invalid("theme version is not an exact semantic version");
		}
		if (plan.updateUri != PluginPlanRules.NO_UPDATE_URI && !PluginPlanRules.validUpdateUri(plan.updateUri)) {
			invalid("theme updateUri is neither false nor an https URI with a host");
		}
		if (!PhpTargetRules.validNamespace(plan.php.namespace)) {
			invalid("theme namespace is not a relative PHP namespace");
		}
		source(plan.location, "theme");
		final entryModule = PluginMacroRuntime.entryPoint(context).split(".").join("/") + ".hx";
		if (!Lambda.exists(context.bootstrap.sourceRoots, root -> plan.location.path == root + "/" + entryModule)) {
			invalid("theme source path is not the configured entry point");
		}
		final stylesheet = plan.stylesheet;
		if (stylesheet != null) {
			if (!PluginPlanRules.validAssetPath(stylesheet)
				|| !StringTools.endsWith(stylesheet, ".css")
				|| !Lambda.exists(context.bootstrap.assetRoots, root -> StringTools.startsWith(stylesheet, root + "/"))) {
				invalid("theme stylesheet is not a .css file in an asset root");
			}
			final absolute = Path.join(context.bootstrap.root, stylesheet);
			if (!Fs.existsSync(absolute) || !Fs.lstatSync(absolute).isFile()) {
				invalid("theme stylesheet " + stylesheet + " is not a regular file");
			}
		}
		final supports:Array<String> = [];
		for (support in plan.supports) {
			if (supports.indexOf(support) >= 0) {
				invalid("theme plan lists the support " + support + " twice");
			}
			supports.push(support);
		}
		final locations:Array<String> = [];
		for (menu in plan.menus) {
			if (ThemeFields.menuLocationProblem(menu.location) != null
				|| Lambda.exists(locations, other -> ThemeFields.menuField(other) == ThemeFields.menuField(menu.location))) {
				invalid("theme menu location " + menu.location + " is not read as a record field, or is declared twice");
			}
			if (ThemeFields.menuDescriptionProblem(menu.description) != null) {
				invalid("theme menu location " + menu.location + " has a description that is empty or not one line of text");
			}
			locations.push(menu.location);
		}
		final markupPackage = PluginMarkupCompiler.packageName(context);
		final slots:Array<String> = [];
		for (template in plan.templates) {
			if (slots.indexOf(template.slot) >= 0) {
				invalid("theme plan fills the slot " + template.slot + " twice");
			}
			slots.push(template.slot);
			final label = "theme " + template.slot + " template";
			final fields = ThemeFields.kinds(template.slot).indexOf(SiteRecord) >= 0 ? ThemeFields.site : ThemeFields.postFields(template.slot);
			render(template.render, ThemeFields.kinds(template.slot), names(fields), markupPackage, label, template.slot == NotFoundSlot ? locations : [],
				plan.supports);
			final request = template.render.request;
			if (request != null) {
				final allowed = names(ThemeFields.requestFields(template.slot));
				if (allowed.length == 0) {
					invalid(label + " takes a record of the request, which its place does not give");
				}
				record(request, [RequestRecord], allowed, label + " request", [], plan.supports);
				if (request.parameter == template.render.locals.parameter) {
					invalid(label + " takes two parameters of one name");
				}
			}
		}
		for (external in plan.externalTemplates) {
			if (slots.indexOf(external.slot) >= 0) {
				invalid("theme plan fills the slot " + external.slot + " twice");
			}
			slots.push(external.slot);
			checkExternal(external, context);
		}
		checkMenusRead(plan);
		if (slots.indexOf(IndexSlot) < 0) {
			invalid("theme plan has no index template, which every theme needs");
		}
		for (part in [{render: plan.header, label: "header"}, {render: plan.footer, label: "footer"}]) {
			final value = part.render;
			if (value != null) {
				render(value, [SiteRecord], names(ThemeFields.site), markupPackage, "theme " + part.label, locations, plan.supports);
				if (value.request != null) {
					invalid("theme " + part.label + " takes a record of the request, which its place does not give");
				}
			}
		}
	}

	/**
		A hand-written template (`Templates.external`): a `.php` file in one of
		the project's asset roots, by its path from the project root, that is a
		regular file and not a symbolic link, as are the directories that lead
		to it, so that the theme gets the project's own file, and the build
		never reads its own output. The project loader already refuses a
		symbolic link in an asset root (`WPHX1008`); this check repeats it where
		the file is about to be copied.
	**/
	static function checkExternal(external:ThemeExternalTemplate, context:ProjectContext):Void {
		final path = external.path;
		final label = "theme " + external.slot + " external template";
		if (!PluginPlanRules.validAssetPath(path)
			|| !StringTools.endsWith(path, ".php")
			|| !Lambda.exists(context.bootstrap.assetRoots, root -> StringTools.startsWith(path, root + "/"))) {
			invalid(label + " is not the path of a .php file in an asset root");
		}
		final parts = path.split("/");
		var current = context.bootstrap.root;
		for (index in 0...parts.length) {
			current = Path.join(current, parts[index]);
			final stats = Fs.existsSync(current) ? Fs.lstatSync(current) : null;
			final expected = stats != null
				&& !stats.isSymbolicLink()
				&& (index == parts.length - 1 ? stats.isFile() : stats.isDirectory());
			if (!expected) {
				throw new CliFailure("WPHX3301", label + " " + path + " is not a regular file of the project", 6, "haxe-typing-and-plan", path, [
					"Keep the template as an ordinary file, not a symbolic link, in an asset root of wordpress-hx.json."
				]);
			}
		}
	}

	/** Each menu location is read by the record of the header, the footer or `NotFound`. */
	static function checkMenusRead(plan:ThemePlan):Void {
		final read:Array<String> = [];
		for (render in [plan.header, plan.footer].concat([
			for (template in plan.templates)
				if (template.slot == NotFoundSlot) template.render
		])) {
			if (render != null) {
				for (location in render.locals.menus) {
					read.push(location);
				}
			}
		}
		for (menu in plan.menus) {
			if (read.indexOf(menu.location) < 0) {
				invalid("theme menu location " + menu.location + " is read by no header, footer or 404 record");
			}
		}
	}

	static function names(fields:Array<ThemeFieldType>):Array<ThemeField> {
		return [for (entry in fields) entry.field];
	}

	static function render(value:ThemeRender, kinds:Array<ThemeLocalsKind>, fields:Array<ThemeField>, markupPackage:String, label:String, menus:Array<String>,
			supports:Array<ThemeSupportName>):Void {
		if (!PluginPlanRules.haxeTypePath(value.className) || !StringTools.startsWith(value.className, markupPackage + ".")) {
			invalid(label + " class " + value.className + " is not a class of the markup package");
		}
		if (!PluginPlanRules.haxeIdentifier(value.methodName)) {
			invalid(label + " method " + value.methodName + " is not a Haxe identifier");
		}
		source(value.location, label);
		record(value.locals, kinds, fields, label, menus, supports);
	}

	/** One parameter of a render function: a record of a kind its place gives, naming only values it can read, in name order. */
	static function record(locals:ThemeLocals, kinds:Array<ThemeLocalsKind>, fields:Array<ThemeField>, label:String, menus:Array<String>,
			supports:Array<ThemeSupportName>):Void {
		if (kinds.indexOf(locals.kind) < 0) {
			invalid(label + " takes " + locals.kind + ", which its place does not give");
		}
		if (!PluginPlanRules.haxeIdentifier(locals.parameter) || PhpTargetRules.isSuperglobal(locals.parameter)) {
			invalid(label + " parameter is not a Haxe identifier that PHP accepts");
		}
		if (locals.fields.length == 0 && locals.menus.length == 0) {
			invalid(label + " record has no fields");
		}
		var previous = "";
		for (field in locals.fields) {
			if (fields.indexOf(field) < 0 || (field : String) <= previous) {
				invalid(label + " record field " + field + " is not a value it can read, or is out of order");
			}
			final required = ThemeFields.requiredSupport(field);
			if (required != null && supports.indexOf(required.support) < 0) {
				invalid(label + " record field " + field + " needs the theme support " + required.support + ", which the plan does not list");
			}
			previous = field;
		}
		previous = "";
		for (location in locals.menus) {
			if (menus.indexOf(location) < 0 || location <= previous) {
				invalid(label + " record reads the menu location " + location + ", which its place does not give, or out of order");
			}
			previous = location;
		}
	}

	static function source(range:PluginSourceRange, label:String):Void {
		if (!PluginPlanRules.validSourcePath(range.path)) {
			invalid(label + " source path is not project-relative");
		}
		if (range.endLine < range.startLine || (range.endLine == range.startLine && range.endColumn < range.startColumn)) {
			invalid(label + " source range is reversed");
		}
	}

	static function expect(actual:String, expected:String, label:String):Void {
		if (actual != expected) {
			invalid(label + " differs from the authenticated project");
		}
	}

	static function invalid<T>(message:String):T {
		throw new CliFailure("WPHX3301", message, 6, "haxe-typing-and-plan", null,
			["Keep one WordPress.theme declaration with literal typed options, then rebuild."]);
	}
}
