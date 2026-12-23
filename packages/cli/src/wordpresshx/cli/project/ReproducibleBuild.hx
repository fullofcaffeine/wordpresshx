package wordpresshx.cli.project;

import js.node.Buffer;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.ownership.StageSnapshot;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;

/** Canonical build report plus the exact normalized unsigned archive it binds. **/
class ReproducibleBuild {
	public static inline final SCHEMA = "wordpress-hx.reproducible-build.v1";
	public static inline final REPORT_ARCHIVE_PATH = "_wphx/reproducible-build.json";

	/**
		Build the report and the archive of `payloads`.

		With `reportInArchive`, the archive also carries the report at
		`REPORT_ARCHIVE_PATH`. The plugin lane passes false and keeps the report
		beside the ZIP. WordPress uses a ZIP's only top-level folder as the plugin;
		with the report as a second top-level folder, it looked for the plugin
		file at the ZIP root, found none, and refused the ZIP.
	**/
	public static function create(context:ProjectContext, payloads:Array<ReproduciblePayload>, reportInArchive:Bool = true):ReproducibleProducts {
		if (payloads.length == 0) {
			fail("a reproducible package requires at least one generated payload");
		}
		final sorted = payloads.copy();
		sorted.sort((left, right) -> ProjectJson.compareText(left.path, right.path));
		final reportEntries:Array<JsonValue> = [];
		final archiveEntries:Array<DeterministicZipEntry> = [];
		var previous:Null<String> = null;
		var previousFolded:Null<String> = null;
		for (payload in sorted) {
			ProjectContract.relativePath(payload.path, "reproducible payload path");
			final folded = payload.path.toLowerCase();
			if (payload.path == REPORT_ARCHIVE_PATH
				|| (previous != null && ProjectJson.compareText(previous, payload.path) >= 0)
				|| previousFolded == folded) {
				fail("reproducible payload paths are duplicate, colliding, or reserved", payload.path);
			}
			previous = payload.path;
			previousFolded = folded;
			reportEntries.push(OwnershipJson.object([
				"path" => payload.path,
				"sha256" => OwnershipJson.digest(payload.bytes),
				"sizeBytes" => payload.bytes.length,
				"mode" => DeterministicZip.FILE_MODE
			]));
			archiveEntries.push({path: payload.path, bytes: payload.bytes});
		}
		final profile = ProjectContract.fieldObject(context.lock, "profile", "project lock");
		final report = OwnershipJson.object([
			"schema" => SCHEMA,
			"canonicalization" => "wordpress-hx.canonical-json.v1",
			"fingerprint" => context.fingerprint(),
			"project" => OwnershipJson.object([
				"id" => ProjectContract.string(context.bootstrap.config, "projectId", "project configuration"),
				"profileId" => context.profileId(),
				"profileCatalogSha256" => ProjectContract.string(profile, "catalogSha256", "project lock.profile", "profile-resolution"),
				"toolchainSha256" => ProjectContract.string(context.lock, "lockDigest", "project lock", "profile-resolution")
			]),
			"normalization" => OwnershipJson.object([
				"archiveFormat" => DeterministicZip.FORMAT,
				"entryOrder" => "portable-ascii-path-ascending",
				"fileMode" => DeterministicZip.FILE_MODE,
				"directoryMode" => DeterministicZip.DIRECTORY_MODE,
				"modifiedAt" => DeterministicZip.MODIFIED_AT,
				"compression" => DeterministicZip.COMPRESSION,
				"extraFields" => false,
				"archiveComment" => false
			]),
			"entries" => reportEntries
		]);
		final reportBytes = OwnershipJson.encodeDocument(report);
		if (reportInArchive) {
			archiveEntries.push({path: REPORT_ARCHIVE_PATH, bytes: reportBytes});
		}
		archiveEntries.sort((left, right) -> ProjectJson.compareText(left.path, right.path));
		final archiveBytes = DeterministicZip.create(archiveEntries);
		final allNames = [for (entry in archiveEntries) entry.path];
		return {
			report: report,
			reportBytes: reportBytes,
			archiveBytes: archiveBytes,
			archiveEntries: allNames
		};
	}

	public static function validateStage(snapshot:StageSnapshot, paths:ProjectOwnershipPaths, context:ProjectContext, payloads:Array<ReproduciblePayload>,
			reportInArchive:Bool = true):Void {
		final expected = create(context, payloads, reportInArchive);
		final reportBytes = readStage(snapshot, paths.reproducibilityPath);
		final archiveBytes = readStage(snapshot, paths.archivePath);
		final report = OwnershipJson.parseCanonical(reportBytes, "staged reproducibility report");
		if (OwnershipJson.encode(report) != OwnershipJson.encode(expected.report)
			|| reportBytes.length != expected.reportBytes.length
			|| OwnershipJson.digest(reportBytes) != OwnershipJson.digest(expected.reportBytes)) {
			fail("staged reproducibility report differs from the canonical generation", paths.reproducibilityPath);
		}
		if (archiveBytes.length != expected.archiveBytes.length
			|| OwnershipJson.digest(archiveBytes) != OwnershipJson.digest(expected.archiveBytes)) {
			fail("staged unsigned archive differs from its canonical entry set", paths.archivePath);
		}
	}

	static function readStage(snapshot:StageSnapshot, relative:String):Buffer {
		final value = snapshot.read(relative);
		return value == null ? fail("staged reproducibility artifact is missing", relative) : value;
	}

	static function fail<T>(message:String, ?path:String):T {
		throw new CliFailure("WPHX3201", message, 5, "artifact-validation", path, [
			"Run a clean build and inspect the first differing report entry before publication."
		]);
	}
}
