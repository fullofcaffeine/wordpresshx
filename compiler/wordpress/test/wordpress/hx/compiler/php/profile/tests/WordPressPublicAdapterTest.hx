package wordpress.hx.compiler.php.profile.tests;

import fixtures.AcmeBooksAdapters;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import sys.FileSystem;
import sys.io.File;
import wordpress.hx.compiler.php.profile.WordPressBlockRegistration;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterArtifact;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterFile;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterPlan;
import wordpress.hx.compiler.php.profile.WordPressPublicExport;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpress.hx.compiler.php.profile.WordPressRestPermission;
import wordpress.hx.compiler.php.profile.WordPressRestRouteRegistration;
import wordpress.hx.compiler.php.profile.Wp70PublicAdapterProfile;

class WordPressPublicAdapterTest {
	static final EXPECTED_ROOT = "test/expected/acme-books-adapters";
	static final BUILD_ROOT = "build/acme-books-adapters";

	public static function run():Void {
		final profile = new Wp70PublicAdapterProfile();
		final first = profile.emitPlugin(AcmeBooksAdapters.plan());
		final second = profile.emitPlugin(AcmeBooksAdapters.plan());
		assertArtifactsEqual(first, second);
		writeArtifact(first);
		assertSnapshots(first);
		assertPublicShapes(first);
		assertManifest(first);
		assertNegativePlans(profile);
		assertMetadataBlocks(profile);
		assertPublicRouteArguments(profile);
		assertWriteRouteMethods(profile);
		assertQueryArguments(profile);
	}

	/** A static block registers from its block.json directory; a dynamic one may add a render callback. */
	static function assertMetadataBlocks(profile:Wp70PublicAdapterProfile):Void {
		final valid = AcmeBooksAdapters.plan();
		final plan = rebuild(valid, null, null, null, null, [
			new WordPressBlockRegistration("acme-books/note", null, "blocks/note"),
			new WordPressBlockRegistration("acme-books/summary", AcmeBooksAdapters.id("renderSummary"), "blocks/summary")
		]);
		final adapter = profile.emitPlugin(plan).file(plan.adapterPath).source;
		for (required in [
			"\\register_block_type( __DIR__ . '/../blocks/note' );",
			"\\register_block_type( __DIR__ . '/../blocks/summary', array(\n\t\t\t'render_callback' => array( self::class, 'renderSummary' ),\n\t\t) );"
		]) {
			if (adapter.indexOf(required) == -1) {
				throw "adapter class is missing block.json registration: " + required;
			}
		}
		final manifest = profile.emitPlugin(plan).manifest();
		assertEquals("blocks/note", manifest.blocks[0].metadataDirectory, "metadata block directory");
		assertEquals("null", Std.string(manifest.blocks[0].renderCallback), "metadata block has no render callback");
		assertEquals("\\Acme\\BooksAdapters\\PublicAdapters::renderSummary", manifest.blocks[1].renderCallback, "dynamic metadata block callback");
		assertThrows(() -> new WordPressBlockRegistration("acme-books/note", null), "block without callback or directory");
		assertThrows(() -> new WordPressBlockRegistration("acme-books/note", null, "../blocks/note"), "block directory outside the plugin");
		assertThrows(() -> new WordPressBlockRegistration("acme-books/note", null, "/blocks/note"), "absolute block directory");
		assertThrows(() -> new WordPressBlockRegistration("acme-books/note", null, "blocks/Note"), "uppercase block directory");
		// A double hyphen and a trailing hyphen are valid WordPress and Gutenberg block names.
		final edge = rebuild(valid, null, null, null, null, [new WordPressBlockRegistration("acme-books/my--note-", null, "blocks/my--note-")]);
		if (profile.emitPlugin(edge).file(edge.adapterPath).source.indexOf("\\register_block_type( __DIR__ . '/../blocks/my--note-' );") == -1) {
			throw "adapter class is missing the edge-case block.json registration";
		}
		assertThrows(() -> new WordPressBlockRegistration("acme-books/2note", null, "blocks/2note"), "block name with a leading digit");
		assertThrows(() -> new WordPressBlockRegistration("2acme/note", null, "blocks/note"), "block namespace with a leading digit");
		assertThrows(() -> new WordPressBlockRegistration("acme-books/note", null, "blocks/-note"), "block directory segment with a leading hyphen");
	}

	/**
		A public route uses WordPress's documented `__return_true`, and typed
		arguments become native `args` schema entries. Expected PHP is written
		by hand from the register_rest_route documentation and the printer's
		existing layout in the acme-books-adapters snapshot.
	**/
	static function assertPublicRouteArguments(profile:Wp70PublicAdapterProfile):Void {
		final valid = AcmeBooksAdapters.plan();
		final plan = rebuild(valid, null, null, null, [
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>[\\d]+)", Readable, AcmeBooksAdapters.id("restBook"), PublicRoute,
				[new WordPressRestArgument("id", RestInt32)]),
			new WordPressRestRouteRegistration("acme-books/v1", "/authors/(?P<slug>[\\w-]+)", Readable, AcmeBooksAdapters.id("restBook"),
				PermissionMethod(AcmeBooksAdapters.id("restPermission")), [new WordPressRestArgument("slug", RestString)])
		]);
		final artifact = profile.emitPlugin(plan);
		final adapter = artifact.file("includes/PublicAdapters.php").source;
		final expected = [
			"\tpublic static function registerRestRoutes(): void {",
			"\t\t\\register_rest_route( 'acme-books/v1', '/books/(?P<id>[\\\\d]+)', array(",
			"\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
			"\t\t\t'callback'            => array( self::class, 'restBook' ),",
			"\t\t\t'permission_callback' => '__return_true',",
			"\t\t\t'args'                => array(",
			"\t\t\t\t'id' => array(",
			"\t\t\t\t\t'type'    => 'integer',",
			"\t\t\t\t\t'minimum' => -2147483648,",
			"\t\t\t\t\t'maximum' => 2147483647,",
			"\t\t\t\t),",
			"\t\t\t),",
			"\t\t) );",
			"\t\t\\register_rest_route( 'acme-books/v1', '/authors/(?P<slug>[\\\\w-]+)', array(",
			"\t\t\t'methods'             => \\WP_REST_Server::READABLE,",
			"\t\t\t'callback'            => array( self::class, 'restBook' ),",
			"\t\t\t'permission_callback' => array( self::class, 'restPermission' ),",
			"\t\t\t'args'                => array(",
			"\t\t\t\t'slug' => array(",
			"\t\t\t\t\t'type' => 'string',",
			"\t\t\t\t),",
			"\t\t\t),",
			"\t\t) );",
			"\t}"
		].join("\n");
		if (adapter.indexOf(expected) < 0) {
			throw "public route registration differs from the hand-written PHP:\n" + adapter;
		}
		final routes = artifact.manifest().restRoutes;
		assertEquals("__return_true", routes[0].permissionCallback, "public route manifest permission");
		assertEquals("\\Acme\\BooksAdapters\\PublicAdapters::restPermission", routes[1].permissionCallback, "capability route manifest permission");

		assertThrows(() -> new WordPressRestArgument("bad-name", RestString), "unsafe REST argument name");
		assertThrows(() -> new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>[\\d]+)", Readable, AcmeBooksAdapters.id("restBook"),
			PublicRoute, [
				new WordPressRestArgument("id", RestInt32),
				new WordPressRestArgument("id", RestString)
			]), "duplicate REST argument");
		assertThrows(() -> new WordPressRestRouteRegistration("acme-books/v1", "/books", Readable, AcmeBooksAdapters.id("restBook"), PermissionMethod(null)),
			"REST permission method without a name");
		assertThrows(() -> new WordPressRestRouteRegistration("acme-books/v1", "/books", Readable, AcmeBooksAdapters.id("restBook"), null),
			"REST route without a permission");
	}

	/**
		A write route registers its one method: `POST` and `DELETE` as
		`WP_REST_Server` constants, `PUT` and `PATCH` by name, because
		`EDITABLE` would also admit `POST`. Routes of one path with different
		methods are distinct registrations. Expected PHP is written by hand
		from the register_rest_route documentation.
	**/
	static function assertWriteRouteMethods(profile:Wp70PublicAdapterProfile):Void {
		final valid = AcmeBooksAdapters.plan();
		final permission = PermissionMethod(AcmeBooksAdapters.id("restPermission"));
		final plan = rebuild(valid, null, null, null, [
			new WordPressRestRouteRegistration("acme-books/v1", "/books", Creatable, AcmeBooksAdapters.id("restBook"), permission),
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>\\d+)", Put, AcmeBooksAdapters.id("restBook"), permission,
				[new WordPressRestArgument("id", RestInt32)]),
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>\\d+)", Patch, AcmeBooksAdapters.id("restBook"), permission,
				[new WordPressRestArgument("id", RestInt32)]),
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>\\d+)", Deletable, AcmeBooksAdapters.id("restBook"), permission,
				[new WordPressRestArgument("id", RestInt32)])
		]);
		final artifact = profile.emitPlugin(plan);
		final adapter = artifact.file("includes/PublicAdapters.php").source;
		final methods = [
			"\t\t\t'methods'             => \\WP_REST_Server::CREATABLE,",
			"\t\t\t'methods'             => 'PUT',",
			"\t\t\t'methods'             => 'PATCH',",
			"\t\t\t'methods'             => \\WP_REST_Server::DELETABLE,"
		];
		var from = 0;
		for (line in methods) {
			final at = adapter.indexOf(line, from);
			if (at < 0) {
				throw "write route registration lacks, in order, " + line + ":\n" + adapter;
			}
			from = at + line.length;
		}
		final routes = artifact.manifest().restRoutes;
		assertEquals("CREATABLE,PUT,PATCH,DELETABLE", [for (route in routes) route.method].join(","), "write route manifest methods");
	}

	/**
		Query values are `args` beside the path values: a `boolean`, an
		`enum` of strings or integers, `required`, and a `default` of each
		type, after the path value's schema. Expected PHP is written by hand
		from the register_rest_route documentation and the JSON schema
		keywords that `rest_get_allowed_schema_keywords` lists.
	**/
	static function assertQueryArguments(profile:Wp70PublicAdapterProfile):Void {
		final valid = AcmeBooksAdapters.plan();
		final plan = rebuild(valid, null, null, null, [
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>\\d+)", Deletable, AcmeBooksAdapters.id("restBook"),
				PermissionMethod(AcmeBooksAdapters.id("restPermission")), [
					new WordPressRestArgument("id", RestInt32),
					new WordPressRestArgument("force", RestBoolean, RestDefaultBool(false)),
					new WordPressRestArgument("text", RestString, RestRequired),
					new WordPressRestArgument("page", RestInt32, RestDefaultInt(-1)),
					new WordPressRestArgument("shade", RestStringEnum(["light", "o'clock"]), RestDefaultString("o'clock")),
					new WordPressRestArgument("rank", RestIntEnum([-1, 2])),
					new WordPressRestArgument("sort", RestString, RestDefaultString("title"))
				])
		]);
		final adapter = profile.emitPlugin(plan).file("includes/PublicAdapters.php").source;
		final expected = [
			"\t\t\t'args'                => array(",
			"\t\t\t\t'id'    => array(",
			"\t\t\t\t\t'type'    => 'integer',",
			"\t\t\t\t\t'minimum' => -2147483648,",
			"\t\t\t\t\t'maximum' => 2147483647,",
			"\t\t\t\t),",
			"\t\t\t\t'force' => array(",
			"\t\t\t\t\t'type'    => 'boolean',",
			"\t\t\t\t\t'default' => false,",
			"\t\t\t\t),",
			"\t\t\t\t'text'  => array(",
			"\t\t\t\t\t'type'     => 'string',",
			"\t\t\t\t\t'required' => true,",
			"\t\t\t\t),",
			"\t\t\t\t'page'  => array(",
			"\t\t\t\t\t'type'    => 'integer',",
			"\t\t\t\t\t'minimum' => -2147483648,",
			"\t\t\t\t\t'maximum' => 2147483647,",
			"\t\t\t\t\t'default' => -1,",
			"\t\t\t\t),",
			"\t\t\t\t'shade' => array(",
			"\t\t\t\t\t'type'    => 'string',",
			"\t\t\t\t\t'enum'    => array(",
			"\t\t\t\t\t\t'light',",
			"\t\t\t\t\t\t'o\\'clock',",
			"\t\t\t\t\t),",
			"\t\t\t\t\t'default' => 'o\\'clock',",
			"\t\t\t\t),",
			// An Int enum keeps the bounds: rest_is_integer accepts "1e400", which (int) turns into 0.
			"\t\t\t\t'rank'  => array(",
			"\t\t\t\t\t'type'    => 'integer',",
			"\t\t\t\t\t'minimum' => -2147483648,",
			"\t\t\t\t\t'maximum' => 2147483647,",
			"\t\t\t\t\t'enum'    => array(",
			"\t\t\t\t\t\t-1,",
			"\t\t\t\t\t\t2,",
			"\t\t\t\t\t),",
			"\t\t\t\t),",
			"\t\t\t\t'sort'  => array(",
			"\t\t\t\t\t'type'    => 'string',",
			"\t\t\t\t\t'default' => 'title',",
			"\t\t\t\t),",
			"\t\t\t),",
			"\t\t) );"
		].join("\n");
		if (adapter.indexOf(expected) < 0) {
			throw "query argument registration differs from the hand-written PHP:\n" + adapter;
		}
		assertThrows(() -> new WordPressRestArgument("shade", RestStringEnum(["light"]), RestDefaultString("dark")), "enum default outside its values");
		assertThrows(() -> new WordPressRestArgument("page", RestInt32, RestDefaultString("1")), "default of another type");
		assertThrows(() -> new WordPressRestArgument("shade", RestStringEnum([])), "enum without values");
		assertThrows(() -> new WordPressRestArgument("rank", RestIntEnum([1, 1])), "enum with a repeated value");
	}

	static function assertArtifactsEqual(first:WordPressPublicAdapterArtifact, second:WordPressPublicAdapterArtifact):Void {
		assertEquals(first.manifestSource(), second.manifestSource(), "deterministic adapter manifest");
		assertEquals(Std.string(first.files.length), Std.string(second.files.length), "deterministic adapter file count");
		for (index in 0...first.files.length) {
			assertEquals(first.files[index].path, second.files[index].path, "deterministic adapter file path");
			assertEquals(first.files[index].source, second.files[index].source, "deterministic adapter PHP bytes");
		}
	}

	static function writeArtifact(artifact:WordPressPublicAdapterArtifact):Void {
		ensureDirectory(BUILD_ROOT);
		for (file in artifact.files) {
			final destination = BUILD_ROOT + "/" + file.path;
			ensureParent(destination);
			File.saveContent(destination, file.source);
		}
		File.saveContent(BUILD_ROOT + "/wordpresshx-public-php-adapters.v1.json", artifact.manifestSource());
	}

	static function assertSnapshots(artifact:WordPressPublicAdapterArtifact):Void {
		for (file in artifact.files) {
			assertEquals(File.getContent(EXPECTED_ROOT + "/" + file.path + ".txt"), file.source, "adapter snapshot " + file.path);
		}
		assertEquals(File.getContent(EXPECTED_ROOT + "/wordpresshx-public-php-adapters.v1.json"), artifact.manifestSource(), "adapter manifest snapshot");
	}

	static function assertPublicShapes(artifact:WordPressPublicAdapterArtifact):Void {
		final root = artifact.file(artifact.plan.plugin.rootPath).source;
		final adapter = artifact.file("includes/PublicAdapters.php").source;
		final registrations = artifact.file("includes/register-adapters.php").source;
		for (required in [
			"public static function activate(): void",
			"public static function filterTitle(string $title, int $postId): string",
			"public static function restBook(\\WP_REST_Request $request)",
			"public static function renderSummary(array $attributes, string $content, \\WP_Block $block): string",
			"public static function appendLabel(array &$labels, string $label): void",
			"private static function bookPayload(int $id)",
			"return new \\WP_REST_Response( $payload, 200 );",
			"return new \\WP_Error( 'acme_books_invalid_id'"
		]) {
			if (adapter.indexOf(required) == -1) {
				throw "adapter class is missing native ABI shape: " + required;
			}
		}
		if (root.indexOf("\\register_activation_hook( __FILE__, array( \\Acme\\BooksAdapters\\PublicAdapters::class, 'activate' ) );") == -1) {
			throw "plugin root is missing its native activation hook registration";
		}
		for (required in [
			"\\add_action( 'init', array( \\Acme\\BooksAdapters\\PublicAdapters::class, 'onInit' ), 9, 0 );",
			"\\add_filter( 'the_title', array( \\Acme\\BooksAdapters\\PublicAdapters::class, 'filterTitle' ), 12, 2 );",
			"\\add_action( 'rest_api_init', array( \\Acme\\BooksAdapters\\PublicAdapters::class, 'registerRestRoutes' ), 10, 0 );",
			"\\add_action( 'init', array( \\Acme\\BooksAdapters\\PublicAdapters::class, 'registerBlocks' ), 10, 0 );"
		]) {
			if (registrations.indexOf(required) == -1) {
				throw "registration file is missing native WordPress shape: " + required;
			}
		}
		for (forbidden in ["RawPhp", "PhpSegment", "HaxeBoot", "haxe.root", "wordpresshx-port", "ServerHxx"]) {
			for (file in artifact.files) {
				if (file.source.indexOf(forbidden) != -1) {
					throw "adapter artifact leaked forbidden public shape: " + forbidden;
				}
			}
		}
	}

	static function assertManifest(artifact:WordPressPublicAdapterArtifact):Void {
		final manifest = artifact.manifest();
		assertEquals("wordpresshx-public-php-adapters-v1", manifest.manifestId, "adapter manifest identity");
		if (manifest.activationHook == null) {
			throw "adapter manifest is missing its activation hook";
		}
		assertEquals("\\Acme\\BooksAdapters\\PublicAdapters::activate", manifest.activationHook.callback, "activation callback");
		assertEquals("acme-books-adapters.php", manifest.activationHook.ownerFile, "activation callback owner file");
		assertEquals("5", Std.string(manifest.files.length), "adapter manifest file count");
		assertEquals("2", Std.string(manifest.hooks.length), "adapter manifest hook count");
		assertEquals("1", Std.string(manifest.restRoutes.length), "adapter manifest REST route count");
		assertEquals("1", Std.string(manifest.blocks.length), "adapter manifest block count");
		assertEquals("3", Std.string(manifest.publicExports.length), "adapter manifest export count");
		assertEquals("2", Std.string(manifest.boundary.privateImplementationMethods), "private implementation method count");
	}

	static function assertNegativePlans(profile:Wp70PublicAdapterProfile):Void {
		final valid = AcmeBooksAdapters.plan();
		assertThrows(() -> profile.emitPlugin(null), "missing adapter plan");
		assertThrows(() -> new WordPressPublicAdapterPlan(valid.plugin, AcmeBooksAdapters.id("bootstrap"), valid.source, valid.properties, valid.methods,
			valid.hooks, valid.restRoutes, valid.blocks, valid.exports, valid.activationCallback),
			"case-insensitive bootstrap collision");
		assertThrows(() -> new WordPressPublicAdapterPlan(valid.plugin, AcmeBooksAdapters.id("Autoload"), valid.source, valid.properties, valid.methods,
			valid.hooks, valid.restRoutes, valid.blocks, valid.exports, valid.activationCallback),
			"case-insensitive autoload collision");
		assertThrows(() -> new WordPressHookRegistration(Action, "bad hook", AcmeBooksAdapters.id("onInit"), 10, 0), "unsafe hook name");
		assertThrows(() -> new WordPressHookRegistration(Action, "init", AcmeBooksAdapters.id("onInit"), 10, -1), "negative accepted args");
		assertThrows(() -> new WordPressRestRouteRegistration("Bad/v1", "/books", Readable, AcmeBooksAdapters.id("restBook"),
			PermissionMethod(AcmeBooksAdapters.id("restPermission"))),
			"unsafe REST namespace");
		assertThrows(() -> new WordPressRestRouteRegistration("acme-books/v1", "/bad route", Readable, AcmeBooksAdapters.id("restBook"),
			PermissionMethod(AcmeBooksAdapters.id("restPermission"))),
			"unsafe REST route");
		assertThrows(() -> new WordPressBlockRegistration("Bad/summary", AcmeBooksAdapters.id("renderSummary")), "unsafe block name");

		assertThrows(() -> rebuild(valid, null, null, [
			new WordPressHookRegistration(Action, "init", AcmeBooksAdapters.id("onInit"), 9, 1)
		]), "hook accepted args mismatch");
		assertThrows(() -> rebuild(valid, null, null, null, [
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>[\\d]+)", Readable, AcmeBooksAdapters.id("restBook"),
				PermissionMethod(AcmeBooksAdapters.id("missingPermission")))
		]), "missing REST permission callback");
		assertThrows(() -> rebuild(valid, null, null, null, [
			valid.restRoutes[0],
			new WordPressRestRouteRegistration("acme-books/v1", "/books/(?P<id>[\\d]+)", Readable, AcmeBooksAdapters.id("restBook"),
				PermissionMethod(AcmeBooksAdapters.id("restPermission")))
		]), "duplicate REST route");
		assertThrows(() -> rebuild(valid, null, null, null, null, null, [valid.exports[0], new WordPressPublicExport(AcmeBooksAdapters.id("appendLabel"))]),
			"duplicate public export");

		final duplicateMethods = valid.methods;
		duplicateMethods.push(method("NORMALIZETITLE", PhpPublic, true, [], PhpStringType));
		assertThrows(() -> rebuild(valid, null, duplicateMethods), "case-insensitive duplicate method");
		final reservedMethods = valid.methods;
		reservedMethods.push(method("registerRestRoutes", PhpPublic, true, [], PhpVoidType));
		assertThrows(() -> rebuild(valid, null, reservedMethods), "reserved registration method");
		assertThrows(() -> rebuild(valid, [new PhpProperty(PhpPublic, true, AcmeBooksAdapters.id("leaked"))]), "public adapter property");

		final badActionMethods = replaceMethod(valid.methods, "onInit", method("onInit", PhpPublic, true, [], PhpBoolType));
		assertThrows(() -> rebuild(valid, null, badActionMethods), "non-void action callback");
		final badFilterMethods = replaceMethod(valid.methods, "filterTitle", method("filterTitle", PhpPublic, true, [
			AcmeBooksAdapters.parameter("title", PhpStringType),
			AcmeBooksAdapters.parameter("postId", PhpIntType)
		], PhpVoidType));
		assertThrows(() -> rebuild(valid, null, badFilterMethods), "void filter callback");
		final looseFilterMethods = replaceMethod(valid.methods, "filterTitle", method("filterTitle", PhpPublic, true, [
			reflaxe.php.ir.PhpParameter.named(AcmeBooksAdapters.id("title")),
			reflaxe.php.ir.PhpParameter.named(AcmeBooksAdapters.id("postId"))
		], null));
		rebuild(valid, null, looseFilterMethods);
		final badRestMethods = replaceMethod(valid.methods, "restBook",
			method("restBook", PhpPublic, true, [AcmeBooksAdapters.parameter("request", PhpStringType)], PhpStringType));
		assertThrows(() -> rebuild(valid, null, badRestMethods), "wrong REST callback request type");
		final badPermissionMethods = replaceMethod(valid.methods, "restPermission", method("restPermission", PhpPublic, true, [
			AcmeBooksAdapters.parameter("request", AcmeBooksAdapters.namedType("\\WP_REST_Request"))
		], PhpStringType));
		assertThrows(() -> rebuild(valid, null, badPermissionMethods), "wrong REST permission return type");
		final badBlockMethods = replaceMethod(valid.methods, "renderSummary", method("renderSummary", PhpPublic, true, [
			AcmeBooksAdapters.parameter("attributes", PhpArrayType),
			AcmeBooksAdapters.parameter("content", PhpStringType),
			AcmeBooksAdapters.parameter("block", PhpObjectType)
		], PhpStringType));
		assertThrows(() -> rebuild(valid, null, badBlockMethods), "wrong block callback type");
		// WP_Block_Type::render() passes two arguments, so a loose adapter may take only $attributes.
		final looseBlockMethods = replaceMethod(valid.methods, "renderSummary", method("renderSummary", PhpPublic, true, [
			reflaxe.php.ir.PhpParameter.named(AcmeBooksAdapters.id("block_attributes"), null, false, false, reflaxe.php.ir.PhpExpr.PhpNull)
		], PhpStringType));
		rebuild(valid, null, looseBlockMethods);
		final typelessBlockMethods = replaceMethod(valid.methods, "renderSummary",
			method("renderSummary", PhpPublic, true, [reflaxe.php.ir.PhpParameter.named(AcmeBooksAdapters.id("block_attributes"))], PhpStringType));
		assertThrows(() -> rebuild(valid, null, typelessBlockMethods), "block callback parameter with no type and no default");
		final emptyBlockMethods = replaceMethod(valid.methods, "renderSummary", method("renderSummary", PhpPublic, true, [], PhpStringType));
		assertThrows(() -> rebuild(valid, null, emptyBlockMethods), "block callback without the attributes parameter");
		final wideBlockMethods = replaceMethod(valid.methods, "renderSummary", method("renderSummary", PhpPublic, true, [
			AcmeBooksAdapters.parameter("attributes", PhpArrayType),
			AcmeBooksAdapters.parameter("content", PhpStringType),
			AcmeBooksAdapters.parameter("block", AcmeBooksAdapters.namedType("\\WP_Block")),
			AcmeBooksAdapters.parameter("extra", PhpStringType)
		], PhpStringType));
		assertThrows(() -> rebuild(valid, null, wideBlockMethods), "block callback with a fourth parameter");
		final nonStaticMethods = replaceMethod(valid.methods, "normalizeTitle",
			method("normalizeTitle", PhpPublic, false, [AcmeBooksAdapters.parameter("title", PhpStringType)], PhpStringType));
		assertThrows(() -> rebuild(valid, null, nonStaticMethods), "non-static public export");
		assertThrows(() -> withActivation(valid, AcmeBooksAdapters.id("missingActivation")), "missing activation callback");
		assertThrows(() -> withActivation(valid, AcmeBooksAdapters.id("activate"),
			replaceMethod(valid.methods, "activate", method("activate", PhpPrivate, true, [], PhpVoidType))),
			"private activation callback");
		assertThrows(() -> withActivation(valid, AcmeBooksAdapters.id("activate"),
			replaceMethod(valid.methods, "activate", method("activate", PhpPublic, false, [], PhpVoidType))),
			"non-static activation callback");
		assertThrows(() -> withActivation(valid, AcmeBooksAdapters.id("activate"),
			replaceMethod(valid.methods, "activate",
				method("activate", PhpPublic, true, [AcmeBooksAdapters.parameter("unexpected", PhpStringType)], PhpVoidType))),
			"activation callback with parameters");
		assertThrows(() -> withActivation(valid, AcmeBooksAdapters.id("activate"),
			replaceMethod(valid.methods, "activate", method("activate", PhpPublic, true, [], PhpBoolType))),
			"non-void activation callback");

		final emitted = profile.emitPlugin(valid);
		assertThrows(() -> new WordPressPublicAdapterArtifact(valid, [
			new WordPressPublicAdapterFile("autoload", emitted.file(valid.plugin.rootPath).rendered),
			new WordPressPublicAdapterFile("plugin-root", emitted.file(valid.plugin.autoloadPath).rendered),
			emitted.file(valid.plugin.bootstrapPath),
			emitted.file(valid.adapterPath),
			emitted.file(valid.registrationPath)
		]), "adapter artifact role/path swap");
		final callerFiles = emitted.files;
		callerFiles.pop();
		if (emitted.files.length != 5) {
			throw "adapter artifact file inventory was mutable through its getter";
		}
		final callerMethods = valid.methods;
		callerMethods.pop();
		if (valid.methods.length != 11) {
			throw "adapter method inventory was mutable through its getter";
		}
	}

	static function rebuild(valid:WordPressPublicAdapterPlan, ?properties:Array<PhpProperty>, ?methods:Array<PhpMethod>,
			?hooks:Array<WordPressHookRegistration>, ?restRoutes:Array<WordPressRestRouteRegistration>, ?blocks:Array<WordPressBlockRegistration>,
			?exports:Array<WordPressPublicExport>):WordPressPublicAdapterPlan {
		return new WordPressPublicAdapterPlan(valid.plugin, valid.className, valid.source, properties == null ? valid.properties : properties,
			methods == null ? valid.methods : methods, hooks == null ? valid.hooks : hooks, restRoutes == null ? valid.restRoutes : restRoutes,
			blocks == null ? valid.blocks : blocks, exports == null ? valid.exports : exports, valid.activationCallback, valid.semanticNodeId);
	}

	static function withActivation(valid:WordPressPublicAdapterPlan, activationCallback:reflaxe.php.ir.PhpIdentifier,
			?methods:Array<PhpMethod>):WordPressPublicAdapterPlan {
		return new WordPressPublicAdapterPlan(valid.plugin, valid.className, valid.source, valid.properties, methods == null ? valid.methods : methods,
			valid.hooks, valid.restRoutes, valid.blocks, valid.exports, activationCallback, valid.semanticNodeId);
	}

	static function replaceMethod(methods:Array<PhpMethod>, name:String, replacement:PhpMethod):Array<PhpMethod> {
		return methods.map(method -> method.name.value == name ? replacement : method);
	}

	static function method(name:String, visibility:PhpVisibility, isStatic:Bool, parameters:Array<reflaxe.php.ir.PhpParameter>,
			returnType:Null<PhpType>):PhpMethod {
		return new PhpMethod(visibility, isStatic, false, AcmeBooksAdapters.id(name), parameters, AcmeBooksAdapters.source(), returnType, []);
	}

	static function ensureParent(path:String):Void {
		final separator = path.lastIndexOf("/");
		if (separator > 0) {
			ensureDirectory(path.substr(0, separator));
		}
	}

	static function ensureDirectory(path:String):Void {
		if (FileSystem.exists(path)) {
			return;
		}
		final separator = path.lastIndexOf("/");
		if (separator > 0) {
			ensureDirectory(path.substr(0, separator));
		}
		FileSystem.createDirectory(path);
	}

	static function assertEquals(expected:String, actual:String, label:String):Void {
		if (expected != actual) {
			throw label + " mismatch\nexpected:\n" + expected + "\nactual:\n" + actual;
		}
	}

	static function assertThrows<T>(run:() -> T, label:String):Void {
		var threw = false;
		try {
			run();
		} catch (_:haxe.Exception) {
			threw = true;
		}
		if (!threw) {
			throw label + " did not fail closed";
		}
	}
}
