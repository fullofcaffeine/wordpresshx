package sdk041.fixture;

import js.Syntax;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.ownership.ArtifactOwner;
import wordpresshx.cli.ownership.OwnershipFailure;
import wordpresshx.cli.ownership.OwnershipJson;
import wordpresshx.cli.ownership.StageValidator;
import wordpresshx.cli.closedjson.JsonValue;

/** Subprocess entry used to prove the production Haxe ownership transaction. **/
class Main {
	static function main():Void {
		final nodeProcess = NodeGlobals.process();
		// Each call has a container of its own, so the process of an older lock is always gone.
		ArtifactOwner.otherRuns = (_, _) -> false;
		try {
			final arguments = nodeProcess.argv.slice(2);
			if (arguments.length < 2) {
				throw new OwnershipFailure("usage: ownership-fixture <command> <project> [arguments]", "usage");
			}
			final command = arguments[0];
			final adoptionLayout = command == "publish-adoption" || command == "clean-adoption" || command == "recover-adoption";
			final owner = new ArtifactOwner(arguments[1], adoptionLayout ? {
				manifestPath: "generated/_GeneratedFiles.json",
				transactionRoot: "generated/.wphx-transactions"
			} : null, checkpoint);
			final outcome:String = switch (command) {
				case "publish" | "publish-adoption":
					if (arguments.length != 4 && arguments.length != 5) {
						throw new OwnershipFailure("publish requires <manifest> <stage> [pass|fail]", "usage");
					}
					final validatorMode = arguments.length == 5 ? arguments[4] : "pass";
					final validators:Array<StageValidator> = [
						{
							validatorId: adoptionLayout ? "adoption.bundle" : "fixture.bytes",
							run: _ -> {
								if (validatorMode == "fail") {
									throw new OwnershipFailure("fixture validator failed", "fixture-validator");
								}
							}
						}
					];
					owner.publish(arguments[2], arguments[3], validators);
				case "clean" | "clean-adoption":
					if (arguments.length != 2) {
						throw new OwnershipFailure("clean takes no additional arguments", "usage");
					}
					owner.clean();
				case "forget-deleted":
					if (arguments.length != 2) {
						throw new OwnershipFailure("forget-deleted takes no additional arguments", "usage");
					}
					owner.forgetDeleted();
					"done";
				case "adopt":
					if (arguments.length < 3) {
						throw new OwnershipFailure("adopt requires exact paths", "usage");
					}
					owner.adoptGenerated(arguments.slice(2));
				case "recover" | "recover-adoption":
					if (arguments.length != 2) {
						throw new OwnershipFailure("recover takes no additional arguments", "usage");
					}
					owner.recover();
				case "inspect":
					if (arguments.length != 2) {
						throw new OwnershipFailure("inspect takes no additional arguments", "usage");
					}
					final manifest = owner.inspectCurrentManifest();
					final manifestValue:JsonValue = manifest == null ? NullValue : manifest;
					nodeProcess.stdout.write(OwnershipJson.encode(OwnershipJson.object(["manifest" => manifestValue])) + "\n");
					return;
				case _:
					throw new OwnershipFailure("unknown ownership fixture command", "usage");
			}
			nodeProcess.stdout.write(OwnershipJson.encode(OwnershipJson.object(["outcome" => OwnershipJson.text(outcome)])) + "\n");
		} catch (failure:OwnershipFailure) {
			final report = OwnershipJson.object([
				"code" => OwnershipJson.text(failure.code),
				"message" => OwnershipJson.text(failure.message),
				"path" => OwnershipJson.nullableText(failure.relativePath)
			]);
			nodeProcess.stderr.write(OwnershipJson.encode(report) + "\n");
			nodeProcess.exit(failure.code == "usage" ? 2 : 3);
		} catch (_:haxe.Exception) {
			nodeProcess.stderr.write('{"code":"unexpected","message":"unexpected ownership fixture failure","path":null}\n');
			nodeProcess.exit(4);
		}
	}

	static function checkpoint(name:String):Void {
		final configured:Null<String> = Syntax.code("process.env.WPHX_OWNERSHIP_FAULT");
		if (configured == null) {
			return;
		}
		final value:String = configured;
		final separator = value.indexOf(":");
		if (separator <= 0 || value.substr(separator + 1) != name) {
			return;
		}
		if (value.substr(0, separator) == "crash") {
			NodeGlobals.process().exit(91);
		}
		if (value.substr(0, separator) == "caught") {
			throw new OwnershipFailure("injected caught failure at " + name, "injected-failure");
		}
	}
}
