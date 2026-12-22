# shellcheck shell=bash
# Shared build for the server HXX gates. Source it; it defines
# server_hxx_compile and checks the toolchain once.
#
# The build runs from packages/hxx so its scoped Lix files resolve the pinned
# tink_hxx parser. reflaxe is added as its exact Haxelib release, with the two
# macros its haxelib extraParams.hxml declares.

server_hxx_package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for command_name in haxelib lix node npm; do
	if ! command -v "${command_name}" >/dev/null 2>&1; then
		echo "server HXX build requires ${command_name}" >&2
		exit 1
	fi
done
# Call the npm Lix shim directly, as the SDK-080 gate does: a plain `haxe`
# on PATH may be a Haxe install that ignores the scoped Lix files (CI puts
# setup-haxe's binary first).
server_hxx_lix_package="$(npm root --global)/lix/package.json"
server_hxx_haxe="$(npm prefix --global)/bin/haxe"
if [[ ! -f "${server_hxx_lix_package}" ]] \
	|| [[ ! -x "${server_hxx_haxe}" ]] \
	|| [[ "$(node -p 'require(process.argv[1]).version' "${server_hxx_lix_package}")" != "15.12.4" ]] \
	|| [[ "$(lix --version)" != "15.12.2" ]]; then
	echo "server HXX build requires npm package Lix 15.12.4 (CLI reports 15.12.2)" >&2
	exit 1
fi
if [[ "$(cd "${server_hxx_package_root}" && "${server_hxx_haxe}" --version)" != "4.3.7" ]]; then
	echo "server HXX build requires Lix-scoped Haxe 4.3.7" >&2
	exit 1
fi
server_hxx_reflaxe_root="$(haxelib libpath reflaxe:4.0.0-beta)"
if [[ ! -f "${server_hxx_reflaxe_root}haxelib.json" ]]; then
	echo "server HXX build requires: haxelib install reflaxe 4.0.0-beta" >&2
	exit 1
fi
(
	cd "${server_hxx_package_root}"
	bash "${server_hxx_package_root}/../../scripts/ci/fetch.sh" lix --silent download
)

# Turns inline markup in the compiled program into ServerMarkup.
server_hxx_enable=(--macro 'wordpress.hx.hxx.ServerHxx.enable()')

# server_hxx_compile <source root> <output directory> [extra Haxe arguments...]
#
# Compiles the application in <source root> (main class server_hxx.Main)
# through reflaxe.php into <output directory>.
server_hxx_compile() {
	local source_root="$1"
	local output_root="$2"
	shift 2
	(
		cd "${server_hxx_package_root}"
		"${server_hxx_haxe}" \
			-lib tink_hxx \
			-cp src \
			-cp ../../compiler/reflaxe.php/src \
			-cp "${server_hxx_reflaxe_root}src" \
			-D reflaxe=4.0.0-beta \
			--macro 'nullSafety("reflaxe")' \
			--macro 'reflaxe.ReflectCompiler.Start()' \
			-cp "${source_root}" \
			-main server_hxx.Main \
			-D reflaxe_php_profile=php74-modern-v1 \
			-D "reflaxe_php_source_root=${source_root}" \
			-D "reflaxe_php_output=${output_root}" \
			"$@" \
			--macro 'reflaxe.php.compiler.CompilerInit.Start()'
	)
}

# The fixture plugin: nothing calls TodoCard from main (registering hooks is
# separate work), so name the module to type and emit it.
server_hxx_compile_fixture() {
	local output_root="$1"
	server_hxx_compile "$(git -C "${server_hxx_package_root}" rev-parse --show-toplevel)/fixtures/server-hxx/src" "${output_root}" \
		"${server_hxx_enable[@]}" server_hxx.TodoCard server_hxx.TodoList server_hxx.TodoForm
}
