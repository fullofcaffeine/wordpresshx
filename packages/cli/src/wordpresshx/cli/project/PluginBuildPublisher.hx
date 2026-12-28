package wordpresshx.cli.project;

import haxe.Exception;
import js.lib.Error;
import js.node.Buffer;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.ownership.ArtifactOwner;
import wordpresshx.cli.ownership.OwnershipContract;
import wordpresshx.cli.ownership.OwnershipFailure;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.ownership.OwnershipResult;
import wordpresshx.cli.ownership.StageSnapshot;
import wordpresshx.cli.ownership.StageValidator;
import wordpresshx.cli.project.PluginRestClient.PluginRestClientFile;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/** How a plugin generation differs from the live one (see `PluginBuildPublisher.compareWithLive`). */
enum PluginGenerationChange {
	/** No live generation, or one with other plugin files: publish, then reload. */
	PluginFilesChanged;

	/**
		The same plugin files, but another plan, emission record or ZIP, as when
		an added comment line moves the source positions the plan records:
		publish, without a reload.
	**/
	RecordsChanged;

	/** The same plugin files, ZIP, plan and emission record as the live generation, whose manifest digest this is: nothing to publish. */
	Unchanged(manifestDigest:String);
}

/** Publish one native plugin generation through the established owner protocol. */
class PluginBuildPublisher {
	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-plugin-build-";

	public static function plan(context:ProjectContext, emission:PluginEmission, stage:String = "metadata-emission"):Void {
		try {
			prepare(context, emission, null);
		} catch (failure:OwnershipFailure) {
			throw new CliFailure("WPHX3306", failure.message, 5, stage, failure.relativePath,
				["The typed plugin generation was rejected before staging or publication."], failure);
		}
	}

	/**
		Compare `emission` with the live generation, whose owned bytes are
		checked against its manifest first (WPHX1032 when they differ).

		The comparison covers what the build compiles: the plugin folder, its
		ZIP, its REST client, the plan and the emission record. It leaves out
		the files that record the inputs, not the output: the effective inputs
		(`.wphx/effective-inputs.json`, with the source fingerprint), the
		reproducibility report beside the ZIP, the PHP quality report and the
		ownership manifest itself. `wphx dev` publishes nothing for an
		`Unchanged` generation, so those files keep naming the inputs of the
		last generation it published until the next publish or `wphx build`.
	**/
	public static function compareWithLive(context:ProjectContext, emission:PluginEmission):PluginGenerationChange {
		final live = OwnershipPreflight.inspect(context);
		if (live == null) {
			return PluginFilesChanged;
		}
		final paths = OwnershipPaths.plugin(context.bootstrap, emission.slug);
		final metadataRoot = requiredRoot(context, paths.metadataRootId);
		final pluginPrefix = pluginPrefix(context, emission.slug);
		final liveFiles = new Map<String, String>();
		var livePluginFiles = 0;
		for (file in live.files) {
			liveFiles.set(file.path, file.contentSha256);
			if (StringTools.startsWith(file.path, pluginPrefix)) {
				livePluginFiles++;
			}
		}
		if (livePluginFiles != emission.files.length) {
			return PluginFilesChanged;
		}
		for (file in emission.files) {
			if (liveFiles.get(pluginPrefix + file.relativePath) != file.sha256) {
				return PluginFilesChanged;
			}
		}
		final provenance = [
			paths.metadataPath,
			paths.reproducibilityPath,
			metadataRoot.path + "/.wphx/php-quality.json"
		];
		final compiled = [metadataRoot.path + "/.wphx/" + emission.kind + "-plan.json" => emission.planSha256,
			metadataRoot.path
			+ "/.wphx/"
			+ emission.kind
			+ "-emission.json" => emission.resultSha256,
			paths.archivePath => OwnershipJson.digest(ReproducibleBuild.create(context, zipPayloads(emission), false).archiveBytes)
		];
		for (file in emission.client) {
			compiled.set(clientPath(context, emission, file), OwnershipJson.digest(file.bytes));
		}
		for (file in emission.sourceMaps) {
			compiled.set(sourceMapPath(context, emission, file), OwnershipJson.digest(file.bytes));
		}
		for (path => digest in compiled) {
			if (liveFiles.get(path) != digest) {
				return RecordsChanged;
			}
		}
		if (!liveFiles.exists(paths.metadataPath) || !liveFiles.exists(paths.reproducibilityPath)) {
			// Deleted by hand: publishing writes it again.
			return RecordsChanged;
		}
		for (path in liveFiles.keys()) {
			if (!StringTools.startsWith(path, pluginPrefix) && !compiled.exists(path) && provenance.indexOf(path) < 0) {
				// A file this build would not write, such as one of another lane: publishing removes it.
				return RecordsChanged;
			}
		}
		return Unchanged(live.manifestDigest);
	}

	/** Where the plugin folder's files live in the ownership manifest: `<wordpress output root>/<slug>/`. */
	public static function pluginPrefix(context:ProjectContext, slug:String):String {
		return requiredRoot(context, "wordpress").path + "/" + slug + "/";
	}

	/** Where a file of the REST client is published: in `<distribution root>/<slug>-client/`, which npm installs as the package of that name. */
	static function clientPath(context:ProjectContext, emission:PluginEmission, file:PluginRestClientFile):String {
		return context.bootstrap.distributionRoot + "/" + emission.slug + "-client/" + file.path;
	}

	/** Where a source map is published: in `<distribution root>/<slug>-source-maps/`, where ScriptTrace finds it. */
	static function sourceMapPath(context:ProjectContext, emission:PluginEmission, file:PluginRestClientFile):String {
		return context.bootstrap.distributionRoot + "/" + EditorSourceMap.folder(emission.slug) + "/" + file.path;
	}

	/**
		Publish `emission`. Without a `quality` result (a `wphx dev` build whose
		PHP quality gate runs after publication), the generation carries no PHP
		quality report and its manifest names no PHP quality validator.
	**/
	public static function publish(context:ProjectContext, emission:PluginEmission, quality:Null<PluginPhpQualityResult>):ProjectBuildResult {
		final generation = prepare(context, emission, quality);
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		final stageRoot = Path.join(temporaryRoot, "stage");
		final manifestPath = Path.join(temporaryRoot, "next-manifest.json");
		try {
			for (artifact in generation.artifacts) {
				write(stageRoot, artifact.path, artifact.bytes);
			}
			Fs.writeFileSync(manifestPath, OwnershipJson.encodeDocument(generation.manifest));
			final validators:Array<StageValidator> = [
				{
					validatorId: "wphx.deterministic-archive",
					run: root -> ReproducibleBuild.validateStage(root, generation.paths, context, generation.packagePayloads, false)
				},
				{
					validatorId: "wphx.effective-inputs",
					run: root -> validateExact(root, generation.paths.metadataPath, generation.effectiveBytes, "effective-input")
				},
				{
					validatorId: "wphx.plugin-public-php",
					run: root -> {
						validatePluginStage(root, generation.pluginBase, emission);
						for (file in emission.client) {
							validateExact(root, clientPath(context, emission, file), file.bytes, "REST client file");
						}
						for (file in emission.sourceMaps) {
							validateExact(root, sourceMapPath(context, emission, file), file.bytes, "source map");
						}
					}
				}
			];
			final checked = quality;
			if (checked != null) {
				validators.push({
					validatorId: "wphx.plugin-php-quality",
					run: root -> validateQualityStage(root, generation.pluginBase, generation.qualityPath, emission, checked)
				});
			}
			if (emission.hasPrivateRuntime) {
				validators.push({
					validatorId: "wphx.plugin-private-php",
					run: root -> validatePluginStage(root, generation.pluginBase, emission)
				});
			}
			final owner = new ArtifactOwner(context.bootstrap.root, generation.paths.layout);
			final outcome:OwnershipResult = owner.publish(manifestPath, stageRoot, validators);
			final digest = manifestDigest(generation.manifest);
			try {
				PluginArtifactPermissions.enforce(context.bootstrap.root, generation.pluginBase, emission.files);
			} catch (failure:Exception) {
				// The lock is free again, so another wphx may have published since. It sets the modes of its own files.
				if (BuildPublisher.currentManifestDigest(context) == digest) {
					throw failure;
				}
			}
			removeTemporary(temporaryRoot);
			return {
				outcome: outcome,
				manifestDigest: digest,
				reload: true,
				deferredQuality: null,
				phpStage: null,
				commentBlind: false
			};
		} catch (failure:OwnershipFailure) {
			removeTemporary(temporaryRoot);
			throw OwnershipPreflight.failure(context, "WPHX3306", failure);
		} catch (failure:Exception) {
			removeTemporary(temporaryRoot);
			throw failure;
		} catch (failure:Error) {
			removeTemporary(temporaryRoot);
			throw failure;
		}
	}

	static function prepare(context:ProjectContext, emission:PluginEmission, quality:Null<PluginPhpQualityResult>) {
		final paths = OwnershipPaths.plugin(context.bootstrap, emission.slug);
		final wordpressRoot = requiredRoot(context, "wordpress");
		final metadataRoot = requiredRoot(context, paths.metadataRootId);
		final pluginBase = wordpressRoot.path + "/" + emission.slug;
		final qualityPath = metadataRoot.path + "/.wphx/php-quality.json";
		final effectiveBytes = OwnershipJson.encodeDocument(context.effectiveInputs);
		// The installable ZIP holds exactly the emitted plugin files below one
		// top-level <slug>/ folder. It is built from this in-memory emission, never
		// from the live build tree, so hand-added or stale files cannot enter it.
		final packagePayloads = zipPayloads(emission);
		final reproducible = ReproducibleBuild.create(context, packagePayloads, false);
		final commonValidators = ["wphx.deterministic-archive", "wphx.plugin-public-php"];
		if (quality != null) {
			commonValidators.push("wphx.plugin-php-quality");
		}
		if (emission.hasPrivateRuntime) {
			commonValidators.push("wphx.plugin-private-php");
		}
		commonValidators.sort(compareText);
		// A copy of an author's file, such as a theme's hand-written template, is not checked by the PHP quality gate.
		final copyValidators = commonValidators.filter(id -> id != "wphx.plugin-php-quality");
		final artifacts:Array<PreparedArtifact> = [
			for (file in emission.files)
				{
					path: pluginBase + "/" + file.relativePath,
					rootId: wordpressRoot.id,
					bytes: file.bytes,
					kind: file.artifactKind(),
					projectionIds: [projectionId(file)],
					validatorIds: file.authorSource == null ? commonValidators : copyValidators,
					authorSource: file.authorSource
				}
		];
		artifacts.push({
			path: metadataRoot.path + "/.wphx/" + emission.kind + "-plan.json",
			rootId: metadataRoot.id,
			bytes: emission.planBytes,
			kind: "semantic." + emission.kind + "-plan.json",
			projectionIds: ["plan/" + emission.kind],
			validatorIds: ["wphx.plugin-public-php"]
		});
		artifacts.push({
			path: metadataRoot.path + "/.wphx/" + emission.kind + "-emission.json",
			rootId: metadataRoot.id,
			bytes: emission.resultBytes,
			kind: "semantic." + emission.kind + "-emission.json",
			projectionIds: ["emission/" + emission.kind],
			validatorIds: ["wphx.plugin-public-php"]
		});
		for (file in emission.client) {
			artifacts.push({
				path: clientPath(context, emission, file),
				rootId: paths.distributionRootId,
				bytes: file.bytes,
				kind: "package.rest-client." + file.path,
				projectionIds: ["package/rest-client/" + file.path],
				validatorIds: ["wphx.plugin-public-php"]
			});
		}
		for (file in emission.sourceMaps) {
			final php = StringTools.endsWith(file.path, ".php.map");
			artifacts.push({
				path: sourceMapPath(context, emission, file),
				rootId: paths.distributionRootId,
				bytes: file.bytes,
				kind: "package.source-map." + (php ? "php" : file.path),
				// The path of a PHP file has names of the project, which an ID does not take.
				projectionIds: [
					"package/source-map/" + (php ? "php/" + wordpresshx.cli.Content.digest(file.path).substr(0, 24) : file.path)
				],
				validatorIds: ["wphx.plugin-public-php"]
			});
		}
		if (quality != null) {
			artifacts.push({
				path: qualityPath,
				rootId: metadataRoot.id,
				bytes: quality.reportBytes,
				kind: "build.php-quality-report.json",
				projectionIds: ["metadata/php-quality"],
				validatorIds: ["wphx.plugin-php-quality"]
			});
		}
		artifacts.push({
			path: paths.metadataPath,
			rootId: paths.metadataRootId,
			bytes: effectiveBytes,
			kind: "build.effective-inputs.json",
			projectionIds: ["metadata/effective-inputs"],
			validatorIds: ["wphx.deterministic-archive", "wphx.effective-inputs"]
		});
		artifacts.push({
			path: paths.reproducibilityPath,
			rootId: paths.distributionRootId,
			bytes: reproducible.reportBytes,
			kind: "build.reproducibility-manifest.json",
			projectionIds: ["package/reproducibility-manifest"],
			validatorIds: ["wphx.deterministic-archive"]
		});
		artifacts.push({
			path: paths.archivePath,
			rootId: paths.distributionRootId,
			bytes: reproducible.archiveBytes,
			kind: "package.unsigned-wordpress-" + emission.kind + "-zip",
			projectionIds: ["package/unsigned-" + emission.kind + "-zip"],
			validatorIds: ["wphx.deterministic-archive", "wphx.plugin-public-php"]
		});
		artifacts.sort((left, right) -> compareText(left.path, right.path));
		return {
			paths: paths,
			pluginBase: pluginBase,
			qualityPath: qualityPath,
			artifacts: artifacts,
			packagePayloads: packagePayloads,
			effectiveBytes: effectiveBytes,
			manifest: manifest(context, emission, paths, artifacts, quality)
		};
	}

	/** The ZIP's entries: exactly the emitted plugin files, below one top-level `<slug>/` folder. */
	static function zipPayloads(emission:PluginEmission):Array<ReproduciblePayload> {
		return [
			for (file in emission.files)
				{path: emission.slug + "/" + file.relativePath, bytes: file.bytes}
		];
	}

	static function manifest(context:ProjectContext, emission:PluginEmission, paths:ProjectOwnershipPaths, artifacts:Array<PreparedArtifact>,
			quality:Null<PluginPhpQualityResult>):JsonValue {
		final lock = PluginLockReader.read(context);
		final sourceBytes = ProjectFiles.read(context.bootstrap.root, emission.sourcePath, emission.kind + " declaration", "artifact-validation");
		final sourceSpan = OwnershipJson.object([
			"path" => emission.sourcePath,
			"sourceSha256" => OwnershipJson.digest(sourceBytes),
			"start" => OwnershipJson.object(["offset" => 0, "line" => 1, "column" => 0]),
			"end" => endPosition(sourceBytes),
			"symbol" => "Site.definition"
		]);
		final ownerNodeId = emission.kind + "/" + emission.slug;
		final files:Array<JsonValue> = [
			for (artifact in artifacts)
				OwnershipJson.object([
					"path" => artifact.path,
					"rootId" => artifact.rootId,
					"contentSha256" => OwnershipJson.digest(artifact.bytes),
					"sizeBytes" => artifact.bytes.length,
					"kind" => artifact.kind,
					"ownerNodeId" => ownerNodeId,
					"projectionIds" => artifact.projectionIds,
					"sourceNodeIds" => [ownerNodeId],
					"sourceSpans" => [
						artifact.authorSource == null ? sourceSpan : authorSpan(artifact.authorSource, artifact.bytes, emission.kind)
					],
					"validatorIds" => artifact.validatorIds
				])
		];
		final validators:Array<JsonValue> = [
			validator("wphx.deterministic-archive", "@wordpress-hx/cli deterministic ZIP32 validator", DeterministicZip.FORMAT, lock, context,
				"complete-staged-tree"),
			validator("wphx.effective-inputs", "@wordpress-hx/cli effective-input validator", "v1", lock, context, "complete-staged-tree")
		];
		if (quality != null) {
			validators.push(OwnershipJson.object([
				"validatorId" => "wphx.plugin-php-quality",
				"tool" => "WordPressHx pinned generated-PHP quality gate",
				"version" => "sdk-026-v1",
				"toolSha256" => quality.policySha256,
				"configSha256" => quality.composerLockSha256,
				"scope" => "complete-staged-tree",
				"outcome" => "passed"
			]));
		}
		if (emission.hasPrivateRuntime) {
			validators.push(validator("wphx.plugin-private-php", "WordPressHx dependency-closed private PHP packager", "sdk-024-v1", lock, context,
				"complete-staged-tree"));
		}
		validators.push(validator("wphx.plugin-public-php", "WordPressHx structured public-PHP profile", "sdk-022-v1", lock, context, "complete-staged-tree"));
		final manifest = OwnershipJson.object([
			"schema" => OwnershipContract.MANIFEST_SCHEMA,
			"canonicalization" => OwnershipContract.CANONICALIZATION,
			"transactionProtocol" => OwnershipContract.TRANSACTION_PROTOCOL,
			"manifestDigestAlgorithm" => OwnershipContract.MANIFEST_DIGEST_ALGORITHM,
			"manifestDigest" => StringTools.lpad("", "0", 64),
			"locations" => OwnershipJson.object([
				"manifestPath" => paths.layout.manifestPath,
				"transactionRoot" => paths.layout.transactionRoot,
				"lockPath" => paths.layout.transactionRoot + "/lock",
				"journalPath" => paths.layout.transactionRoot + "/journal.json"
			]),
			"generator" => OwnershipJson.object([
				"sdkVersion" => lock.sdkVersion,
				"cliVersion" => lock.cliVersion,
				"generatorId" => "wordpress-hx.cli." + emission.kind + "-build",
				"generatorSourceSha256" => lock.sdkLockEntrySha256,
				"toolchainSha256" => lock.lockDigest
			]),
			"inputs" => OwnershipJson.object([
				"sourceTreeSha256" => context.fingerprint(),
				"semanticPlanSha256" => emission.planSha256,
				"emissionResultSha256s" => [emission.resultSha256],
				"generationSha256" => OwnershipJson.generationDigest(files),
				"profile" => OwnershipJson.object([
					"profileId" => emission.profile,
					"catalogRevision" => lock.catalogRevision,
					"catalogSha256" => lock.catalogSha256
				])
			]),
			"outputRoots" => OwnershipPaths.manifestRoots(context.bootstrap, paths),
			"validators" => validators,
			"files" => files
		]);
		final result = OwnershipJson.withDigest(manifest, "manifestDigest");
		OwnershipContract.validateManifest(OwnershipJson.closed(result));
		return result;
	}

	/**
		The source of a copy of an author's file, such as a theme's external
		template: the whole file at `path`, whose bytes the copy holds. The file
		stays the author's: it is in an asset root, never below an output root,
		so no generation writes or removes it, and `wphx inspect --why` on the
		copy names it.
	**/
	static function authorSpan(path:String, bytes:Buffer, kind:PluginEmission.DeployableKind):JsonValue {
		return OwnershipJson.object([
			"path" => path,
			"sourceSha256" => OwnershipJson.digest(bytes),
			"start" => OwnershipJson.object(["offset" => 0, "line" => 1, "column" => 0]),
			"end" => endPosition(bytes),
			"symbol" => kind == Plugin ? "readme.txt" : "Templates.external"
		]);
	}

	static function validator(id:String, tool:String, version:String, lock:PluginLockIdentity, context:ProjectContext, scope:String):JsonValue {
		return OwnershipJson.object([
			"validatorId" => id,
			"tool" => tool,
			"version" => version,
			"toolSha256" => lock.sdkLockEntrySha256,
			"configSha256" => OwnershipJson.digest(context.bootstrap.configBytes),
			"scope" => scope,
			"outcome" => "passed"
		]);
	}

	static function projectionId(file:PluginEmittedFile):String {
		return switch file.lane {
			case PublicNative: "php/plugin/" + file.role;
			case PublicMarkup: "php/plugin/markup/" + wordpresshx.cli.Content.digest(file.relativePath).substr(0, 24);
			case BlockAsset: "block/plugin/" + wordpresshx.cli.Content.digest(file.relativePath).substr(0, 24);
			case Notices: "notices/" + file.role;
			case PluginReadme: "author/plugin/readme";
			case ThemeNative: "theme/" + file.role;
			case ThemeMarkup: "php/theme/markup/" + wordpresshx.cli.Content.digest(file.relativePath).substr(0, 24);
			case ThemeAsset: "asset/theme/" + wordpresshx.cli.Content.digest(file.relativePath).substr(0, 24);
			case ThemeExternal: "author/theme/" + file.role;
			case _: "php/plugin/private/" + wordpresshx.cli.Content.digest(file.relativePath).substr(0, 24);
		};
	}

	static function requiredRoot(context:ProjectContext, id:String):ProjectOutputRoot {
		for (root in context.bootstrap.outputRoots) {
			if (root.id == id) {
				return root;
			}
		}
		throw new CliFailure("WPHX3307", "plugin build requires the declared output root " + id, 3, "configuration", "wordpress-hx.json");
	}

	static function endPosition(bytes:Buffer):JsonValue {
		var line = 1;
		var column = 0;
		for (index in 0...bytes.length) {
			if (bytes[index] == 0x0a) {
				line++;
				column = 0;
			} else {
				column++;
			}
		}
		return OwnershipJson.object(["offset" => bytes.length, "line" => line, "column" => column]);
	}

	static function manifestDigest(manifest:JsonValue):String {
		final value = JsonParser.parse(OwnershipJson.encode(manifest));
		return JsonReader.from(value, "plugin ownership manifest", "WPHX3308").string("manifestDigest", "WPHX3308");
	}

	static function validatePluginStage(snapshot:StageSnapshot, pluginBase:String, emission:PluginEmission):Void {
		for (file in emission.files) {
			validateExact(snapshot, pluginBase + "/" + file.relativePath, file.bytes, "plugin artifact");
		}
	}

	static function validateQualityStage(snapshot:StageSnapshot, pluginBase:String, qualityPath:String, emission:PluginEmission,
			quality:PluginPhpQualityResult):Void {
		validatePluginStage(snapshot, pluginBase, emission);
		validateExact(snapshot, qualityPath, quality.reportBytes, "PHP quality receipt");
	}

	static function validateExact(snapshot:StageSnapshot, relative:String, expected:Buffer, label:String):Void {
		final actual = snapshot.read(relative);
		if (actual == null) {
			throw new OwnershipFailure(label + " is missing from the complete stage", "plugin-stage-validator", relative);
		}
		if (actual.length != expected.length || OwnershipJson.digest(actual) != OwnershipJson.digest(expected)) {
			throw new OwnershipFailure(label + " bytes differ from the in-memory emission", "plugin-stage-validator", relative);
		}
	}

	static function write(stageRoot:String, relative:String, bytes:Buffer):Void {
		final absolute = Path.resolve(stageRoot, relative);
		ensureDirectory(Path.dirname(absolute));
		Fs.writeFileSync(absolute, bytes, {flag: "wx", mode: 0x1a4});
	}

	static function ensureDirectory(path:String):Void {
		if (Fs.existsSync(path)) {
			return;
		}
		final parent = Path.dirname(path);
		if (parent != path) {
			ensureDirectory(parent);
		}
		Fs.mkdirSync(path, 0x1c0);
	}

	static function removeTemporary(root:String):Void {
		final prefix = Path.join(Os.tmpdir(), TEMPORARY_PREFIX);
		if (!StringTools.startsWith(root, prefix) || !Fs.existsSync(root)) {
			return;
		}
		removeTree(root);
	}

	static function removeTree(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || stats.isFile()) {
			Fs.unlinkSync(path);
			return;
		}
		if (!stats.isDirectory()) {
			throw new CliFailure("WPHX3309", "private plugin stage changed to a special file", 70, "ownership-publish");
		}
		final names = Fs.readdirSync(path);
		names.sort(compareText);
		for (name in names) {
			removeTree(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
