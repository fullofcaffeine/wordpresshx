package wordpresshx.plan;

import wordpresshx.plan.PluginPlan.PluginPhpOptions;
import wordpresshx.plan.PluginPlan.PluginSourceRange;
import wordpresshx.plan.PluginPlanCodec.PlanCodec;
import wordpresshx.plan.PluginPlanCodec.PlanFields;
import wordpresshx.plan.PluginPlanCodec.PlanJson;
import wordpresshx.plan.PluginPlanCodec.PlanRecord;
import wordpresshx.plan.ThemePlan;

/**
	The JSON of the theme plan, `wordpress-hx.theme-plan.v1`, defined once
	for both directions, with the records of `PluginPlanCodec`: the
	`WordPress.theme` macro writes it with `write` (in the Haxe macro
	interpreter), and `wphx` reads it back with `read` (in Node).

	`read` checks shape only. What the values mean is checked by the macro,
	and again by the wphx theme plan reader after `read`.
**/
class ThemePlanCodec {
	public static inline final SCHEMA = "wordpress-hx.theme-plan.v1";

	/** The plan as one line of JSON, without the final line feed. */
	public static function write(plan:ThemePlan):String {
		return PlanCodec.print(PLAN.codec.write(plan));
	}

	/** The plan in a parsed JSON document; throws `PlanCodecError` when the document does not have the plan's shape. */
	public static function read(json:PlanJson):ThemePlan {
		return PLAN.codec.read(json, "");
	}

	/**
		A template's or header's locals, or a list template's record of the
		request, as one line of JSON, which wphx gives the markup package's
		compile, where they are derived again from the render function and
		compared.
	**/
	public static function localsText(locals:ThemeLocals):String {
		return PlanCodec.print(LOCALS.codec.write(locals));
	}

	/** A list template's record of the request as `localsText` writes it, or `null` when it takes none. */
	public static function requestText(request:Null<ThemeLocals>):String {
		return request == null ? "null" : localsText(request);
	}

	static final RANGE:PlanRecord<PluginSourceRange> = PlanRecord.sorted("theme source range", (r:PlanFields<PluginSourceRange>) -> {
		endColumn: r.field("endColumn", PlanCodec.position, range -> range.endColumn),
		endLine: r.field("endLine", PlanCodec.position, range -> range.endLine),
		path: r.field("sourcePath", PlanCodec.text, range -> range.path),
		startColumn: r.field("startColumn", PlanCodec.position, range -> range.startColumn),
		startLine: r.field("startLine", PlanCodec.position, range -> range.startLine)
	});

	static final PHP:PlanRecord<PluginPhpOptions> = PlanRecord.sorted("theme PHP options", (r:PlanFields<PluginPhpOptions>) -> {
		namespace: r.field("namespace", PlanCodec.text, php -> php.namespace)
	});

	static final KIND:PlanCodec<ThemeLocalsKind> = PlanCodec.closed([OnePost, PostList, SiteRecord, RequestRecord], kind -> kind,
		"theme plan locals kind must be post, posts, site or request");

	static final FIELD:PlanCodec<ThemeField> = PlanCodec.closed([
		PostId,
		PostTitle,
		PostLink,
		PostDate,
		PostContentField,
		PostClass,
		PostPageLinks,
		PostComments,
		PostThumbnail,
		SiteName,
		SiteDescription,
		SiteHomeUrl,
		SiteCustomLogo,
		RequestPagination,
		RequestArchiveTitle,
		RequestSearchQuery
	], field -> field, "theme plan field is not a value a template can read");

	static final SLOT:PlanCodec<ThemeSlot> = PlanCodec.closed([
		IndexSlot,
		SingleSlot,
		PageSlot,
		ArchiveSlot,
		FrontPageSlot,
		SearchSlot,
		NotFoundSlot
	], slot -> slot, "theme plan slot is not a hierarchy slot");

	static final LOCALS:PlanRecord<ThemeLocals> = PlanRecord.sorted("theme locals", (r:PlanFields<ThemeLocals>) -> {
		kind: r.field("kind", KIND, locals -> locals.kind),
		parameter: r.field("parameter", PlanCodec.text, locals -> locals.parameter),
		fields: r.field("fields", PlanCodec.list(FIELD), locals -> locals.fields),
		menus: r.field("menus", PlanCodec.list(PlanCodec.text), locals -> locals.menus)
	});

	static final SUPPORT:PlanCodec<ThemeSupportName> = PlanCodec.closed([
		CustomLogoSupport,
		PostThumbnailsSupport,
		BlockStylesSupport,
		ResponsiveEmbedsSupport
	], support -> support, "theme plan support is not a theme support wphx writes");

	static final FALLBACK:PlanCodec<ThemeMenuFallback> = PlanCodec.closed([NoMenuFallback, PageListFallback], fallback -> fallback,
		"theme plan menu fallback must be none or page-list");

	static final MENU:PlanRecord<ThemeMenu> = PlanRecord.sorted("theme menu location", (r:PlanFields<ThemeMenu>) -> {
		location: r.field("location", PlanCodec.text, menu -> menu.location),
		description: r.field("description", PlanCodec.text, menu -> menu.description),
		fallback: r.field("fallback", FALLBACK, menu -> menu.fallback)
	});

	static final RENDER:PlanRecord<ThemeRender> = PlanRecord.sorted("theme render function", (r:PlanFields<ThemeRender>) -> {
		className: r.field("className", PlanCodec.text, render -> render.className),
		methodName: r.field("methodName", PlanCodec.text, render -> render.methodName),
		locals: r.field("locals", LOCALS.codec, render -> render.locals),
		request: r.field("request", PlanCodec.nullable(LOCALS.codec), render -> render.request),
		location: r.merged(RANGE, render -> render.location)
	});

	static final TEMPLATE:PlanRecord<ThemeTemplate> = PlanRecord.sorted("theme template", (r:PlanFields<ThemeTemplate>) -> {
		slot: r.field("slot", SLOT, template -> template.slot),
		render: r.field("render", RENDER.codec, template -> template.render)
	});

	static final EXTERNAL:PlanRecord<ThemeExternalTemplate> = PlanRecord.sorted("theme external template", (r:PlanFields<ThemeExternalTemplate>) -> {
		slot: r.field("slot", SLOT, template -> template.slot),
		path: r.field("path", PlanCodec.text, template -> template.path)
	});

	static final PLAN:PlanRecord<ThemePlan> = PlanRecord.sorted("theme compiler plan", (r:PlanFields<ThemePlan>) -> {
		r.constant("schema", SCHEMA, "theme plan schema differs from the authenticated project");
		r.constant("kind", "theme", "theme plan kind differs from the authenticated project");
		return {
			slug: r.field("slug", PlanCodec.text, plan -> plan.slug),
			profile: r.field("profile", PlanCodec.text, plan -> plan.profile),
			name: r.field("name", PlanCodec.text, plan -> plan.name),
			description: r.field("description", PlanCodec.text, plan -> plan.description),
			version: r.field("version", PlanCodec.text, plan -> plan.version),
			author: r.field("author", PlanCodec.text, plan -> plan.author),
			license: r.field("license", PlanCodec.text, plan -> plan.license),
			updateUri: r.field("updateUri", PlanCodec.text, plan -> plan.updateUri),
			php: r.merged(PHP, plan -> plan.php),
			location: r.merged(RANGE, plan -> plan.location),
			stylesheet: r.field("stylesheet", PlanCodec.nullable(PlanCodec.text), plan -> plan.stylesheet),
			header: r.field("header", PlanCodec.nullable(RENDER.codec), plan -> plan.header),
			footer: r.field("footer", PlanCodec.nullable(RENDER.codec), plan -> plan.footer),
			templates: r.field("templates", PlanCodec.list(TEMPLATE.codec), plan -> plan.templates),
			externalTemplates: r.field("externalTemplates", PlanCodec.list(EXTERNAL.codec), plan -> plan.externalTemplates),
			supports: r.field("supports", PlanCodec.list(SUPPORT), plan -> plan.supports),
			menus: r.field("menus", PlanCodec.list(MENU.codec), plan -> plan.menus)
		};
	});
}
