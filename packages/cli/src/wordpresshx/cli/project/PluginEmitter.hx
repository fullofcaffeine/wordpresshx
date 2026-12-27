package wordpresshx.cli.project;

import js.node.Buffer;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import wordpress.hx.compiler.php.profile.PluginBootstrapPlan;
import wordpress.hx.compiler.php.profile.WordPressBlockRegistration;
import wordpress.hx.compiler.php.profile.Wp70PhpProfile;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorBlock;
import wordpresshx.cli.project.PluginMarkupCompiler.PluginMarkupCompilation;
import wordpresshx.cli.scaffold.ScaffoldJson;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/**
	The plugin's PHP files and, when it has hook callbacks or route handlers,
	their private runtime; when it has a markup package, its reflaxe.php
	classes.
**/
typedef PluginPhpEmission = {
	final files:Array<PluginEmittedFile>;
	final privateRuntime:Null<PluginPrivateRuntime>;
	final markup:Null<PluginMarkupCompilation>;
	final blocks:Array<PluginEditorBlock>;
}

/** Adapt the compile-time declaration to the existing structured PHP profile. */
class PluginEmitter {
	static final FORBIDDEN_OUTPUT = ["RawPhp", "PhpSegment", "HaxeBoot", "haxe.root"];

	/**
		Emit the native PHP: bootstrap, hook adapters, the markup package that
		this compilation compiled through reflaxe.php, and one
		register_block_type call per editor block, which for a dynamic block
		names its render adapter as the render_callback.
	**/
	public static function emitPhp(context:ProjectContext, plan:PluginPlan, blocks:Array<PluginEditorBlock>):PluginPhpEmission {
		final markup = PluginCompilationRegistry.markup(context.bootstrap.root);
		final header = PluginPhpTarget.header(plan);
		final bootstrap = new PluginBootstrapPlan(plan.slug, header, PluginPhpTarget.namespace(plan), PluginPhpTarget.source(plan.location));
		PluginPrivateRuntimeCompiler.checkSettings(context, plan);
		final privateRuntime = plan.hasPrivateRuntime() ? PluginPrivateRuntimeCompiler.compile(context, plan) : null;
		final registrations = [
			for (block in blocks)
				new WordPressBlockRegistration(block.name, block.render == null ? null : PhpIdentifier.named(PluginBlockRenderAdapter.methodName(block.name)),
					"blocks/" + block.slug)
		];
		final renderMethods:Array<PhpMethod> = [];
		for (block in blocks) {
			final render = block.render;
			if (render != null) {
				if (markup == null) {
					invalid("dynamic block " + block.name + " has no compiled markup package for its render function");
				} else {
					final privateClass = privateRuntime == null ? null : privateRuntime.identity.phpClass;
					renderMethods.push(PluginBlockRenderAdapter.method(plan, block.name, render, PluginMarkupCompiler.phpClass(markup, render.className),
						privateClass));
					final loaderMethod = privateClass == null ? null : PluginBlockRenderAdapter.loaderMethod(plan, block.name, render, privateClass);
					if (loaderMethod != null) {
						renderMethods.push(loaderMethod);
					}
				}
			}
		}
		// One helper gives every dynamic block's markup its block wrapper attributes.
		if (renderMethods.length > 0) {
			renderMethods.push(PluginBlockRenderAdapter.wrapperMethod(plan));
		}
		final files = if (privateRuntime == null && !plan.hasEditorScript() && markup == null) {
			final artifact = new Wp70PhpProfile().emitPlugin(bootstrap);
				[
					for (file in artifact.files)
						new PluginEmittedFile(PublicNative, file.role, file.path, file.source)
				];
		} else {
			final adapter = PluginPrivatePhpProfile.emit(plan, privateRuntime, registrations, markup, renderMethods)
				.concat(markup == null ? [] : markup.files);
			privateRuntime == null ? adapter : adapter.concat(privateRuntime.files);
		};
		final readme = pluginReadme(context);
		if (readme != null) {
			files.push(readme);
		}
		return {
			files: files,
			privateRuntime: privateRuntime,
			markup: markup,
			blocks: blocks.copy()
		};
	}

	/**
		Use the exact spelling from input discovery even on case-insensitive
		disks. Only a top-level readme of a declared asset root is public.
	**/
	static function pluginReadme(context:ProjectContext):Null<PluginEmittedFile> {
		final candidates = [for (root in context.bootstrap.assetRoots) root + "/readme.txt"];
		var source:Null<String> = null;
		for (file in ProjectContract.array(context.effectiveInputs, "files", "effective inputs")) {
			final path = ProjectContract.string(file, "path", "effective input");
			if (candidates.contains(path)) {
				if (source != null) {
					throw new CliFailure("WPHX3301", "both " + source + " and " + path + " would be the plugin readme", 5, "php-emission", path,
						["Keep readme.txt in only one asset root."]);
				}
				source = path;
			}
		}
		if (source == null) {
			return null;
		}
		final bytes = ProjectFiles.read(context.bootstrap.root, source, "plugin readme", "php-emission");
		final text = bytes.toString("utf8");
		if (text.length == 0 || text.indexOf("\x00") >= 0 || Buffer.compareBuffers(bytes, Buffer.from(text, "utf8")) != 0) {
			throw new CliFailure("WPHX3301", "plugin readme " + source + " must be nonempty UTF-8 text without NUL bytes", 5, "php-emission", source,
				["Save the readme as UTF-8 text or remove it."]);
		}
		return new PluginEmittedFile(PluginReadme, "readme", "readme.txt", text, source);
	}

	/**
		Validate the complete plugin file set and render its plan and emission
		receipts. `blockFiles` is empty for the PHP quality gate, which checks
		PHP only, and holds every block's files for publication; `licenses` are
		those of the packages in the blocks' scripts. `externPhp` are the files
		of the plan's option of that name.
	**/
	public static function assemble(plan:PluginPlan, php:PluginPhpEmission, externPhp:Array<ExternPhpFile>, blockFiles:Array<PluginEmittedFile>,
			licenses:Array<String>):PluginEmission {
		final haxe = php.privateRuntime != null || php.markup != null || blockFiles.length > 0;
		final files = php.files.concat(blockFiles).concat([
			LicenseNotices.file(plan.name, plan.license, haxe, blockFiles.length > 0, licenses)
		]);
		final privateRuntime = php.privateRuntime;
		validate(files, plan, privateRuntime, php.markup, php.blocks, blockFiles.length > 0);
		final planBytes = Buffer.from(ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("schema", ScaffoldJson.text(wordpresshx.plan.PluginPlanCodec.SCHEMA)),
			ScaffoldJson.field("kind", ScaffoldJson.text("plugin")),
			ScaffoldJson.field("slug", ScaffoldJson.text(plan.slug)),
			ScaffoldJson.field("profile", ScaffoldJson.text(plan.profile)),
			ScaffoldJson.field("name", ScaffoldJson.text(plan.name)),
			ScaffoldJson.field("description", ScaffoldJson.text(plan.description)),
			ScaffoldJson.field("version", ScaffoldJson.text(plan.version)),
			ScaffoldJson.field("author", ScaffoldJson.text(plan.author)),
			ScaffoldJson.field("license", ScaffoldJson.text(plan.license)),
			ScaffoldJson.field("updateUri", ScaffoldJson.text(plan.updateUri)),
			ScaffoldJson.field("namespace", ScaffoldJson.text(plan.php.namespace)),
			ScaffoldJson.field("hookContracts",
				ScaffoldJson.array([
					for (contract in plan.hookContracts)
						ScaffoldJson.object([
							ScaffoldJson.field("kind", ScaffoldJson.text(contract.kind)),
							ScaffoldJson.field("hook", ScaffoldJson.text(contract.hookName)),
							ScaffoldJson.field("parameters",
								ScaffoldJson.array([
									for (parameter in contract.parameters)
										ScaffoldJson.object([
											ScaffoldJson.field("name", ScaffoldJson.text(parameter.name)),
											ScaffoldJson.field("type", ScaffoldJson.text(parameter.type))
										])
								]))
						])
				])),
			ScaffoldJson.field("hooks", ScaffoldJson.array([for (hook in plan.hooks) hookValue(plan, hook)])),
			ScaffoldJson.field("routes", ScaffoldJson.array([for (route in plan.routes) routeValue(route)])),
			ScaffoldJson.field("settingsPages", ScaffoldJson.array([for (page in plan.settingsPages) settingsPageValue(page)])),
			ScaffoldJson.field("postTypes", ScaffoldJson.array([for (postType in plan.postTypes) postTypeValue(postType)])),
			ScaffoldJson.field("taxonomies", ScaffoldJson.array([
				for (taxonomy in plan.taxonomies)
					ScaffoldJson.object([
						ScaffoldJson.field("className", ScaffoldJson.text(taxonomy.className)),
						ScaffoldJson.field("name", ScaffoldJson.text(taxonomy.name)),
						ScaffoldJson.field("slug", ScaffoldJson.text(taxonomy.slug)),
						ScaffoldJson.field("singular", ScaffoldJson.text(taxonomy.singular)),
						ScaffoldJson.field("plural", ScaffoldJson.text(taxonomy.plural)),
						ScaffoldJson.field("postTypes", ScaffoldJson.array([for (postType in taxonomy.postTypes) ScaffoldJson.text(postType)])),
						ScaffoldJson.field("hierarchical", ScaffoldJson.boolean(taxonomy.hierarchical)),
						ScaffoldJson.field("source", sourceValue(taxonomy.location))
					])
			])),
			ScaffoldJson.field("blocks", ScaffoldJson.array([for (block in plan.blocks) blockValue(block)])),
			ScaffoldJson.field("editor", ScaffoldJson.array([
				for (entry in plan.editor)
					ScaffoldJson.object([
						ScaffoldJson.field("kind", ScaffoldJson.text(entry.kind)),
						ScaffoldJson.field("name", ScaffoldJson.text(entry.name)),
						ScaffoldJson.field("source", sourceValue(entry.location))
					])
			])),
			ScaffoldJson.field("lifecycle",
				ScaffoldJson.object([
					ScaffoldJson.field("activate", lifecycleValue(plan.lifecycle.activate)),
					ScaffoldJson.field("deactivate", lifecycleValue(plan.lifecycle.deactivate)),
					ScaffoldJson.field("uninstall", lifecycleValue(plan.lifecycle.uninstall)),
					ScaffoldJson.field("keepDataOnUninstall", ScaffoldJson.boolean(plan.lifecycle.keepDataOnUninstall))
				])),
			ScaffoldJson.field("notices", ScaffoldJson.array([for (notice in plan.notices) noticeValue(plan, notice)])),
			ScaffoldJson.field("adminPages", ScaffoldJson.array([for (page in plan.adminPages) adminPageValue(page)])),
			ScaffoldJson.field("source", sourceValue(plan.location))
		]), false), "utf8");
		final resultBytes = Buffer.from(ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("schema", ScaffoldJson.text("wordpress-hx.plugin-emission.v4")),
			ScaffoldJson.field("emitter", ScaffoldJson.text("wordpress-hx.wp70-public-php")),
			ScaffoldJson.field("profile", ScaffoldJson.text(plan.profile)),
			ScaffoldJson.field("plugin", ScaffoldJson.text(plan.slug)),
			ScaffoldJson.field("privateRuntime", privateRuntimeValue(privateRuntime)),
			ScaffoldJson.field("markup", php.markup == null ? NullValue : ScaffoldJson.object([
				ScaffoldJson.field("classFileCount", ScaffoldJson.number(php.markup.files.length)),
				ScaffoldJson.field("compiler", ScaffoldJson.text("reflaxe.php")),
				ScaffoldJson.field("namespace", ScaffoldJson.text(php.markup.namespace)),
				ScaffoldJson.field("package", ScaffoldJson.text(php.markup.packageName))
			])),
			ScaffoldJson.field("blocks",
				ScaffoldJson.array([
					for (block in php.blocks)
						ScaffoldJson.object([
							ScaffoldJson.field("name", ScaffoldJson.text(block.name)),
							ScaffoldJson.field("directory", ScaffoldJson.text("blocks/" + block.slug))
						])
				])),
			ScaffoldJson.field("rawPhpSegments", ScaffoldJson.number(0)),
			ScaffoldJson.field("stockHaxePhpFiles", ScaffoldJson.number(countLane(files, PrivateRuntime))),
			ScaffoldJson.field("runtimeHxxDependency", ScaffoldJson.boolean(false)),
			ScaffoldJson.field("files", ScaffoldJson.array([
				for (file in files)
					ScaffoldJson.object([
						ScaffoldJson.field("lane", ScaffoldJson.text(file.lane.label())),
						ScaffoldJson.field("role", ScaffoldJson.text(file.role)),
						ScaffoldJson.field("path", ScaffoldJson.text(file.relativePath)),
						ScaffoldJson.field("sha256", ScaffoldJson.text(file.sha256)),
						ScaffoldJson.field("sizeBytes", ScaffoldJson.number(file.bytes.length))
					])
			]))
		]), false), "utf8");
		return PluginEmission.ofPlugin(plan, externPhp, files, planBytes, resultBytes);
	}

	static function hookValue(plan:PluginPlan, hook:PluginHook):JsonValue {
		final callback = hook.callback;
		// PostTypes.afterSave: wp_after_insert_post runs the callback only for posts of this type.
		final postType = hook.postType;
		return ScaffoldJson.object([
			ScaffoldJson.field("kind", ScaffoldJson.text(hook.kind)),
			ScaffoldJson.field("hook", ScaffoldJson.text(hook.hookName)),
			ScaffoldJson.field("postType", postType == null ? NullValue : ScaffoldJson.text(postType)),
			ScaffoldJson.field("priority", ScaffoldJson.number(hook.priority)),
			ScaffoldJson.field("acceptedArgs", ScaffoldJson.number(plan.acceptedArgs(hook))),
			ScaffoldJson.field("callback", ScaffoldJson.object([
				ScaffoldJson.field("className", ScaffoldJson.text(callback.className)),
				ScaffoldJson.field("methodName", ScaffoldJson.text(callback.methodName)),
				ScaffoldJson.field("source", sourceValue(callback.location))
			]))
		]);
	}

	static function routeValue(route:PluginRoute):JsonValue {
		final handler = route.handler;
		return ScaffoldJson.object([
			ScaffoldJson.field("method", ScaffoldJson.text(route.method)),
			ScaffoldJson.field("namespace", ScaffoldJson.text(route.namespace)),
			ScaffoldJson.field("path", ScaffoldJson.text(route.path)),
			ScaffoldJson.field("permission", switch route.permission {
				case RoutePublic: ScaffoldJson.object([ScaffoldJson.field("kind", ScaffoldJson.text("public"))]);
				case RouteCapability(name): ScaffoldJson.object([
						ScaffoldJson.field("kind", ScaffoldJson.text("capability")),
						ScaffoldJson.field("capability", ScaffoldJson.text(name))
					]);
			}),
			ScaffoldJson.field("handler", ScaffoldJson.object([
				ScaffoldJson.field("className", ScaffoldJson.text(handler.className)),
				ScaffoldJson.field("methodName", ScaffoldJson.text(handler.methodName)),
				ScaffoldJson.field("nullable", ScaffoldJson.boolean(handler.nullable)),
				ScaffoldJson.field("source", sourceValue(handler.location))
			]))
		]);
	}

	static function settingsPageValue(page:PluginSettingsPage):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("className", ScaffoldJson.text(page.className)),
			ScaffoldJson.field("slug", ScaffoldJson.text(page.slug)),
			ScaffoldJson.field("title", ScaffoldJson.text(page.title)),
			ScaffoldJson.field("menuTitle", ScaffoldJson.text(page.menuTitle)),
			ScaffoldJson.field("capability", ScaffoldJson.text(page.capability)),
			ScaffoldJson.field("intro", introValue(page.intro)),
			ScaffoldJson.field("settings", ScaffoldJson.array([
				for (setting in page.settings)
					ScaffoldJson.object([
						ScaffoldJson.field("field", ScaffoldJson.text(setting.field)),
						ScaffoldJson.field("name", ScaffoldJson.text(setting.name)),
						ScaffoldJson.field("label", ScaffoldJson.text(setting.label)),
						ScaffoldJson.field("kind", switch setting.kind {
							case TextSetting(value): ScaffoldJson.object([
									ScaffoldJson.field("type", ScaffoldJson.text("text")),
									ScaffoldJson.field("default", ScaffoldJson.text(value))
								]);
							case CheckboxSetting(value): ScaffoldJson.object([
									ScaffoldJson.field("type", ScaffoldJson.text("checkbox")),
									ScaffoldJson.field("default", ScaffoldJson.boolean(value))
								]);
						}),
						ScaffoldJson.field("sanitize", sanitizeValue(setting.sanitize))
					])
			])),
			ScaffoldJson.field("source", sourceValue(page.location))
		]);
	}

	static function postTypeValue(postType:PluginPostType):JsonValue {
		final hidden = postType.hiddenFromVisitors ? [ScaffoldJson.field("hiddenFromVisitors", ScaffoldJson.boolean(true))] : [];
		return ScaffoldJson.object([
			ScaffoldJson.field("className", ScaffoldJson.text(postType.className)),
			ScaffoldJson.field("name", ScaffoldJson.text(postType.name)),
			ScaffoldJson.field("slug", ScaffoldJson.text(postType.slug)),
			ScaffoldJson.field("singular", ScaffoldJson.text(postType.singular)),
			ScaffoldJson.field("plural", ScaffoldJson.text(postType.plural)),
			ScaffoldJson.field("supports", ScaffoldJson.array([for (support in postType.supports) ScaffoldJson.text(support)])),
			ScaffoldJson.field("hierarchical", ScaffoldJson.boolean(postType.hierarchical)),
			ScaffoldJson.field("hasArchive", ScaffoldJson.boolean(postType.hasArchive)),
			ScaffoldJson.field("menuIcon", ScaffoldJson.text(postType.menuIcon)),
			ScaffoldJson.field("meta", ScaffoldJson.array([
				for (meta in postType.meta)
					ScaffoldJson.object([
						ScaffoldJson.field("field", ScaffoldJson.text(meta.field)),
						ScaffoldJson.field("key", ScaffoldJson.text(meta.key)),
						ScaffoldJson.field("label", ScaffoldJson.text(meta.label)),
						ScaffoldJson.field("kind",
							switch meta.kind {
								case StringMeta(value): ScaffoldJson.object([
										ScaffoldJson.field("type", ScaffoldJson.text("string")),
										ScaffoldJson.field("default", ScaffoldJson.text(value))
									]);
								case ChoiceMeta(value, words): ScaffoldJson.object([
										ScaffoldJson.field("type", ScaffoldJson.text("string")),
										ScaffoldJson.field("enum", ScaffoldJson.array([for (word in words) ScaffoldJson.text(word)])),
										ScaffoldJson.field("default", ScaffoldJson.text(value))
									]);
								case BoolMeta(value): ScaffoldJson.object([
										ScaffoldJson.field("type", ScaffoldJson.text("boolean")),
										ScaffoldJson.field("default", ScaffoldJson.boolean(value))
									]);
								case IntMeta(value): ScaffoldJson.object([
										ScaffoldJson.field("type", ScaffoldJson.text("integer")),
										ScaffoldJson.field("default", ScaffoldJson.number(value))
									]);
							}),
						ScaffoldJson.field("sanitize", sanitizeValue(meta.sanitize)),
						ScaffoldJson.field("capability", meta.capability == null ? NullValue : ScaffoldJson.text(meta.capability))
					])
			])),
			ScaffoldJson.field("source", sourceValue(postType.location))
		].concat(hidden));
	}

	static function sanitizeValue(callback:Null<PluginHookCallback>):JsonValue {
		return callback == null ? NullValue : ScaffoldJson.object([
			ScaffoldJson.field("className", ScaffoldJson.text(callback.className)),
			ScaffoldJson.field("methodName", ScaffoldJson.text(callback.methodName))
		]);
	}

	/** A source range as the published plan records it. */
	static function sourceValue(range:PluginSourceRange):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("path", ScaffoldJson.text(range.path)),
			ScaffoldJson.field("startLine", ScaffoldJson.number(range.startLine)),
			ScaffoldJson.field("startColumn", ScaffoldJson.number(range.startColumn)),
			ScaffoldJson.field("endLine", ScaffoldJson.number(range.endLine)),
			ScaffoldJson.field("endColumn", ScaffoldJson.number(range.endColumn))
		]);
	}

	static function noticeValue(plan:PluginPlan, notice:PluginAdminNotice):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("id", ScaffoldJson.text(wordpresshx.plan.PluginPlanRules.noticeId(plan.slug, notice.message.methodName))),
			ScaffoldJson.field("type", ScaffoldJson.text(notice.type)),
			ScaffoldJson.field("dismissible", ScaffoldJson.boolean(notice.dismissible)),
			ScaffoldJson.field("capability", notice.capability == null ? NullValue : ScaffoldJson.text(notice.capability)),
			ScaffoldJson.field("screens", ScaffoldJson.array([for (screen in notice.screens) ScaffoldJson.text(screen)])),
			ScaffoldJson.field("message", ScaffoldJson.object([
				ScaffoldJson.field("className", ScaffoldJson.text(notice.message.className)),
				ScaffoldJson.field("methodName", ScaffoldJson.text(notice.message.methodName)),
				ScaffoldJson.field("markup", ScaffoldJson.boolean(notice.message.returnType == HookMarkup)),
				ScaffoldJson.field("source", sourceValue(notice.message.location))
			]))
		]);
	}

	static function adminPageValue(page:PluginAdminPage):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("slug", ScaffoldJson.text(page.slug)),
			ScaffoldJson.field("title", ScaffoldJson.text(page.title)),
			ScaffoldJson.field("capability", ScaffoldJson.text(page.capability)),
			ScaffoldJson.field("body", ScaffoldJson.text(page.body.identity())),
			ScaffoldJson.field("loader", page.loader == null ? NullValue : ScaffoldJson.text(page.loader.identity())),
			ScaffoldJson.field("actions", ScaffoldJson.array([
				for (action in page.actions)
					ScaffoldJson.object([
						ScaffoldJson.field("name", ScaffoldJson.text(action.name)),
						ScaffoldJson.field("form", ScaffoldJson.text(action.form)),
						ScaffoldJson.field("capabilities", ScaffoldJson.array([
							for (capability in action.requiredCapabilities(page))
								ScaffoldJson.text(capability)
						])),
						ScaffoldJson.field("function", ScaffoldJson.text(action.handler.identity()))
					])
			])),
			ScaffoldJson.field("source", sourceValue(page.location))
		]);
	}

	static function lifecycleValue(callback:Null<PluginHookCallback>):JsonValue {
		return callback == null ? NullValue : ScaffoldJson.object([
			ScaffoldJson.field("className", ScaffoldJson.text(callback.className)),
			ScaffoldJson.field("methodName", ScaffoldJson.text(callback.methodName)),
			ScaffoldJson.field("source", sourceValue(callback.location))
		]);
	}

	static function introValue(intro:Null<PluginHookCallback>):JsonValue {
		if (intro == null) {
			return NullValue;
		}
		return ScaffoldJson.object([
			ScaffoldJson.field("className", ScaffoldJson.text(intro.className)),
			ScaffoldJson.field("methodName", ScaffoldJson.text(intro.methodName))
		]);
	}

	static function privateRuntimeValue(runtime:Null<PluginPrivateRuntime>):JsonValue {
		if (runtime == null) {
			return NullValue;
		}
		return ScaffoldJson.object([
			ScaffoldJson.field("classmapEntries", ScaffoldJson.number(runtime.classmapEntries)),
			ScaffoldJson.field("derivationSha256", ScaffoldJson.text(runtime.identity.derivationSha256)),
			ScaffoldJson.field("prefix", ScaffoldJson.text(runtime.identity.prefix)),
			ScaffoldJson.field("privateClasses", ScaffoldJson.array([for (privateClass in runtime.privateClasses) ScaffoldJson.text(privateClass)])),
			ScaffoldJson.field("privatePhpBytes", ScaffoldJson.number(runtime.privatePhpBytes)),
			ScaffoldJson.field("privatePhpFileCount", ScaffoldJson.number(runtime.privatePhpFileCount)),
			ScaffoldJson.field("stockFrontPackaged", ScaffoldJson.boolean(false)),
			ScaffoldJson.field("stockFrontSha256", ScaffoldJson.text(runtime.stockFrontSha256))
		]);
	}

	/** One block of the published plan receipt: its name, its attributes class, and a dynamic block's render function. */
	static function blockValue(block:PluginBlock):JsonValue {
		final render = block.render;
		return ScaffoldJson.object([
			ScaffoldJson.field("name", ScaffoldJson.text(block.name)),
			ScaffoldJson.field("attributes", ScaffoldJson.text(block.attributes)),
			ScaffoldJson.field("render", render == null ? NullValue : ScaffoldJson.object([
				ScaffoldJson.field("className", ScaffoldJson.text(render.className)),
				ScaffoldJson.field("methodName", ScaffoldJson.text(render.methodName)),
				ScaffoldJson.field("settings", ScaffoldJson.array([for (setting in render.settings) ScaffoldJson.text(setting.className)]))
			]))
		]);
	}

	/** The files that the editor build publishes for these blocks and the plan's editor entries. **/
	public static function blockFiles(plan:PluginPlan, blocks:Array<PluginEditorBlock>):Array<String> {
		return [
			for (block in blocks)
				"blocks/" + block.slug + "/block.json"
		].concat([
			for (block in blocks)
				if (block.style != null) "blocks/" + block.slug + "/" + PluginEditorBuild.BLOCK_STYLE
		])
			.concat(blocks.length == 0 ? [] : [PluginEditorBuild.EDITOR_ASSET, PluginEditorBuild.EDITOR_SCRIPT])
			.concat(plan.editor.length == 0 ? [] : [PluginEditorBuild.EXTENSIONS_ASSET, PluginEditorBuild.EXTENSIONS_SCRIPT])
			.concat(Lambda.exists(plan.blocks, block -> block.viewScript != null) ? [PluginEditorBuild.VIEW_ASSET, PluginEditorBuild.VIEW_SCRIPT] : []);
	}

	static function validate(files:Array<PluginEmittedFile>, plan:PluginPlan, runtime:Null<PluginPrivateRuntime>, markup:Null<PluginMarkupCompilation>,
			blocks:Array<PluginEditorBlock>, withBlockFiles:Bool):Void {
		final expected = runtime == null
			&& !plan.hasEditorScript()
			&& markup == null ? [plan.slug + ".php", "includes/Bootstrap.php", "includes/autoload.php"] : [
				plan.slug + ".php",
				"includes/Bootstrap.php",
				"includes/PrivateBridge.php",
				"includes/autoload.php",
				"includes/register-adapters.php"
			].concat(runtime != null
				|| (markup != null && PluginMarkupCompiler.needsMbstring(markup)) ? [PluginPhpTarget.RUNTIME_PATH] : [])
				.concat(runtime == null
					|| (plan.uninstallOptions().length == 0 && plan.lifecycle.uninstall == null) ? [] : [PluginUninstallAdapter.PATH]);
		final actual = [for (file in files) if (file.lane == PublicNative) file.relativePath];
		actual.sort(compareText);
		expected.sort(compareText);
		if (actual.join("\n") != expected.join("\n")) {
			invalid("structured public plugin file inventory differs");
		}
		final expectedMarkupFiles = markup == null ? [] : [for (file in markup.files) file.relativePath];
		final actualMarkupFiles = [for (file in files) if (file.lane == PublicMarkup) file.relativePath];
		expectedMarkupFiles.sort(compareText);
		actualMarkupFiles.sort(compareText);
		if (actualMarkupFiles.join("\n") != expectedMarkupFiles.join("\n")) {
			invalid("markup class file inventory differs from the reflaxe.php compilation");
		}
		final expectedBlockFiles = withBlockFiles ? blockFiles(plan, blocks) : [];
		final actualBlockFiles = [for (file in files) if (file.lane == BlockAsset) file.relativePath];
		actualBlockFiles.sort(compareText);
		expectedBlockFiles.sort(compareText);
		if (actualBlockFiles.join("\n") != expectedBlockFiles.join("\n")) {
			invalid("block asset file inventory differs from the editor's blocks");
		}
		final paths = new Map<String, Bool>();
		for (file in files) {
			if (paths.exists(file.relativePath)) {
				invalid("generated plugin file path is duplicated: " + file.relativePath);
			}
			paths.set(file.relativePath, true);
			// The editor build validated the official bundle and asset file; only their paths are checked here.
			if (file.lane == PluginReadme) {
				if (file.relativePath != "readme.txt" || file.authorSource == null) {
					invalid("a plugin readme must be a copy of the author's readme.txt");
				}
			} else if (file.lane != BlockAsset && file.lane != Notices) {
				if (StringTools.endsWith(file.relativePath, ".php")) {
					if (!StringTools.startsWith(file.bytes.toString("utf8"), "<?php\n")) {
						invalid("generated plugin file is not ordinary PHP: " + file.relativePath);
					}
				} else if (file.lane != PrivateManifest || !StringTools.startsWith(file.bytes.toString("utf8"), "{")) {
					invalid("generated plugin non-PHP file is outside the private manifest contract: " + file.relativePath);
				}
			}
			if (file.lane == PublicNative) {
				for (marker in FORBIDDEN_OUTPUT) {
					if (file.bytes.toString("utf8").indexOf(marker) >= 0) {
						invalid("public plugin file leaked a forbidden runtime/compiler marker");
					}
				}
				validatePublicAbi(file);
			}
			for (forbidden in ["stock-front.php", "composer.json", "composer.lock", "/vendor/"]) {
				if (file.relativePath.indexOf(forbidden) >= 0) {
					invalid("generated plugin retained a forbidden private package path: " + forbidden);
				}
			}
		}
		if (countLane(files, Notices) != 1) {
			invalid("a plugin must contain exactly one license file");
		}
		if (runtime == null
			&& files.length != expected.length
				+ actualBlockFiles.length
				+ actualMarkupFiles.length
				+ countLane(files, PluginReadme)
				+ 1) {
			invalid("plugin without private behavior can contain only public PHP, block files, a license file and an optional readme");
		}
		if (runtime != null
			&& (countLane(files, PrivateClassmap) != 1
				|| countLane(files, PrivateManifest) != 1
				|| countLane(files, PrivateRuntime) < 1)) {
			invalid("private plugin package omitted its runtime, class map, or inventory");
		}
	}

	static function validatePublicAbi(file:PluginEmittedFile):Void {
		for (line in file.bytes.toString("utf8").split("\n")) {
			final signature = line.indexOf("function ") >= 0
				|| StringTools.startsWith(StringTools.trim(line), "class ")
				|| StringTools.startsWith(StringTools.trim(line), "namespace ");
			if (signature && line.indexOf("wphx_internal") >= 0) {
				invalid("private compiler type crossed a public PHP signature");
			}
		}
	}

	static function countLane(files:Array<PluginEmittedFile>, lane:PluginArtifactLane):Int {
		var count = 0;
		for (file in files) {
			if (file.lane == lane) {
				count++;
			}
		}
		return count;
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	static function invalid(message:String):Void {
		throw new CliFailure("WPHX3304", message, 5, "php-emission", null, [
			"Report the typed plugin declaration and exact profile without publishing the partial artifact."
		]);
	}
}
