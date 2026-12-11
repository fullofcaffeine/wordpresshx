<?php

declare(strict_types=1);

use Composer\InstalledVersions;

const REPORT_SCHEMA = 'wordpress-hx.php-quality-run.v1';
const POLICY_ID = 'wp70-release-generated-php-v1';
const PRIVATE_PREFIX = 'private/wordpresshx/';
const POLICY_PATHS = array(
	'composer.json',
	'composer.lock',
	'phpcs-compat-private.xml',
	'phpcs-compat.xml',
	'phpcs-public.xml',
	'phpstan-private.neon',
	'phpstan-public.neon',
	'run.php',
	'toolchain.json',
);
// How long a run waits for another run that uses the same cache before it runs without the cache.
const CACHE_LOCK_WAIT_SECONDS = 10;

$tool_root = __DIR__;
$stage_root = null;
$given_stage_root = null;
$temporary_root = null;
$cache_root = null;
$cache_stage = null;
$cache_lock = null;
$phpstan_cache = null;

try {
	if (PHP_VERSION_ID < 70400) {
		throw new RuntimeException('the PHP quality runner requires PHP 7.4 or newer');
	}
	$usage = 'usage: php run.php <complete-plugin-stage> [--cache=<directory>]';
	if (($argc !== 2 && $argc !== 3) || !is_string($argv[1]) || $argv[1] === '') {
		throw new RuntimeException($usage);
	}
	$stage_root = resolve_directory($argv[1], 'complete plugin stage');
	$given_stage_root = $stage_root;
	$cache_option = null;
	if ($argc === 3) {
		if (!is_string($argv[2]) || strpos($argv[2], '--cache=') !== 0 || strlen($argv[2]) === strlen('--cache=')) {
			throw new RuntimeException($usage);
		}
		$cache_option = resolve_directory(substr($argv[2], strlen('--cache=')), 'PHP quality cache');
	}
	$toolchain_path = $tool_root . '/toolchain.json';
	$toolchain = read_json_object($toolchain_path, 'PHP quality toolchain');
	validate_toolchain($toolchain);
	$autoload_path = $tool_root . '/vendor/autoload.php';
	require_exact_file($autoload_path, 'installed Composer tool graph');
	require $autoload_path;

	$expected_versions = array(
		'dealerdirect/phpcodesniffer-composer-installer' => '1.2.1',
		'php-stubs/wordpress-stubs' => '7.0.0',
		'phpcompatibility/php-compatibility' => '9.3.5',
		'phpcompatibility/phpcompatibility-paragonie' => '1.3.4',
		'phpcompatibility/phpcompatibility-wp' => '2.1.8',
		'phpcsstandards/phpcsextra' => '1.5.1',
		'phpcsstandards/phpcsutils' => '1.2.3',
		'phpstan/phpstan' => '2.2.5',
		'squizlabs/php_codesniffer' => '3.13.6',
		'wp-coding-standards/wpcs' => '3.4.1',
	);
	validate_installed_versions($expected_versions);
	$policy_sha256 = digest_files($tool_root, POLICY_PATHS);

	$php_files = collect_php_files($stage_root);
	if (count($php_files) < 3) {
		throw new RuntimeException('generated plugin stage must contain at least three PHP files');
	}
	$public_files = array();
	$private_files = array();
	foreach ($php_files as $relative => $absolute) {
		if (strpos($relative, PRIVATE_PREFIX) === 0) {
			$private_files[$relative] = $absolute;
		} else {
			$public_files[$relative] = $absolute;
		}
	}
	if (count($public_files) < 3) {
		throw new RuntimeException('generated plugin stage omitted its native public PHP boundary');
	}

	// With a cache directory (wphx passes one below the project's state root),
	// PHPStan analyses a copy of the stage at a fixed place in it and keeps its
	// tmpDir there: the parsed WordPress stubs, its compiled configuration, and
	// a result cache per analysis that is used only for exactly the files it
	// was made from (see prepare_result_cache). Every other step checks the
	// given stage. The lock keeps two runs from using the cache at once; the
	// tools inherit it, so a PHPStan that outlives this process (its parent was
	// stopped) keeps it until it ends. A cache that cannot be used for any
	// reason leaves the run to PHPStan without one.
	if ($cache_option !== null && cache_paths_are_plain($cache_option, $tool_root)) {
		$cache_lock = acquire_cache_lock($cache_option);
		if ($cache_lock !== null) {
			try {
				$cache_stage = copy_stage($given_stage_root, $cache_option);
				$phpstan_cache = prepare_phpstan_cache($cache_option, $policy_sha256);
				$cache_root = $cache_option;
			} catch (Throwable $_cache_failure) {
				release_cache_lock($cache_lock);
				$cache_lock = null;
				$phpstan_cache = null;
			}
		}
	}

	$temporary_root = create_private_temporary_directory();
	foreach ($php_files as $relative => $absolute) {
		run_command(array(PHP_BINARY, '-l', $absolute), $tool_root, 'PHP syntax lint for ' . $relative, array(0));
	}
	validate_duplicate_symbols($php_files);

	$format_root = $temporary_root . '/format';
	$format_files = copy_files($public_files, $format_root);
	$phpcbf = $tool_root . '/vendor/bin/phpcbf';
	require_exact_file($phpcbf, 'PHPCBF executable');
	run_command(
		array_merge(
			array(PHP_BINARY, $phpcbf, '--no-colors', '--standard=' . $tool_root . '/phpcs-public.xml', '--basepath=' . $format_root),
			array_keys($format_files)
		),
		$format_root,
		'deterministic PHP formatter',
		array(0, 1, 2)
	);
	foreach ($public_files as $relative => $absolute) {
		if (hash_file('sha256', $absolute) !== hash_file('sha256', $format_files[$relative])) {
			throw new RuntimeException('generated public PHP is not formatter-stable: ' . $relative);
		}
	}

	$phpcs = $tool_root . '/vendor/bin/phpcs';
	require_exact_file($phpcs, 'PHPCS executable');
	run_command(
		array_merge(
			array(PHP_BINARY, $phpcs, '--no-colors', '--report=full', '--standard=' . $tool_root . '/phpcs-public.xml', '--basepath=' . $stage_root),
			array_values($public_files)
		),
		$tool_root,
		'WordPress Coding Standards',
		array(0)
	);
	run_command(
		array_merge(
			array(PHP_BINARY, $phpcs, '--no-colors', '--report=full', '--standard=' . $tool_root . '/phpcs-compat.xml', '--basepath=' . $stage_root),
			array_values($public_files)
		),
		$tool_root,
		'public PHP 7.4 compatibility',
		array(0)
	);
	if (count($private_files) > 0) {
		run_command(
			array_merge(
				array(PHP_BINARY, $phpcs, '--no-colors', '--report=full', '--standard=' . $tool_root . '/phpcs-compat-private.xml', '--basepath=' . $stage_root),
				array_values($private_files)
			),
			$tool_root,
			'private PHP 7.4 compatibility',
			array(0)
		);
	}

	$classmap_path = $stage_root . '/' . PRIVATE_PREFIX . 'classmap.php';
	$classmap = count($private_files) === 0 ? array() : validate_classmap($stage_root, $classmap_path, $private_files);

	$phpstan = $tool_root . '/vendor/bin/phpstan';
	require_exact_file($phpstan, 'PHPStan executable');
	// Parsing the 5.5 MB WordPress 7.0 stubs from a cold PHPStan cache takes
	// most of this analysis's memory: about 490 MB for a plugin with hooks,
	// routes, a block and a settings page, measured on PHP 8.3 and 8.4. 768M
	// leaves room above that; 512M did not on CI's runners.
	$public_phpstan = array(PHP_BINARY, $phpstan, 'analyse', '--no-progress', '--memory-limit=768M', '--error-format=raw');
	$private_phpstan = array(PHP_BINARY, $phpstan, 'analyse', '--no-progress', '--memory-limit=512M', '--error-format=raw');
	$public_uncached = array_merge($public_phpstan, array('--configuration=' . $tool_root . '/phpstan-public.neon'));
	if (count($classmap) > 0) {
		$public_uncached[] = '--autoload-file=' . write_phpstan_autoload($temporary_root, $classmap_path);
	}
	$public_uncached = array_merge($public_uncached, array_values($public_files));
	$private_uncached = array_merge($private_phpstan, array('--configuration=' . $tool_root . '/phpstan-private.neon'), array_values($private_files));

	$public_cached = null;
	$private_cached = null;
	$public_digest = '';
	$private_digest = '';
	if ($cache_root !== null && $cache_stage !== null && $phpstan_cache !== null) {
		try {
			// PHPStan keeps no result cache when it is given only files, so each
			// analysis also gets the directory its files are in. The files are
			// given as well, which keeps the analysed set exactly the run's own
			// split even for a file that PHPStan's directory search skips (a dot
			// file). The public analysis leaves the private directory out of its
			// search and reaches the private classes through its autoload file,
			// as without the cache; so its results depend on the private files
			// too, and its result cache is keyed by every PHP file.
			$public_cached = array_merge($public_phpstan, array('--configuration=' . write_phpstan_config(
				$cache_root,
				'public',
				$tool_root . '/phpstan-public.neon',
				$phpstan_cache,
				count($private_files) > 0 ? $cache_stage . '/' . PRIVATE_PREFIX : null
			)));
			if (count($classmap) > 0) {
				$autoload_path = $cache_root . '/phpstan-autoload.php';
				write_cache_file($cache_root, $autoload_path, phpstan_autoload_source($cache_stage . '/' . PRIVATE_PREFIX . 'classmap.php'));
				$public_cached[] = '--autoload-file=' . $autoload_path;
			}
			$public_cached = array_merge($public_cached, array($cache_stage), array_values(cache_stage_paths($cache_stage, $public_files)));
			$private_cached = array_merge(
				$private_phpstan,
				array('--configuration=' . write_phpstan_config($cache_root, 'private', $tool_root . '/phpstan-private.neon', $phpstan_cache, null)),
				array($cache_stage . '/' . rtrim(PRIVATE_PREFIX, '/')),
				array_values(cache_stage_paths($cache_stage, $private_files))
			);
			// The digests of the copies that PHPStan reads.
			$public_digest = files_digest(cache_stage_paths($cache_stage, $php_files));
			$private_digest = files_digest(cache_stage_paths($cache_stage, $private_files));
		} catch (Throwable $_cache_failure) {
			$public_cached = null;
			$private_cached = null;
		}
	}
	run_phpstan($public_cached, $public_uncached, $tool_root, 'PHPStan public level 6', $cache_root, $phpstan_cache, 'public', $public_digest);
	if (count($private_files) > 0) {
		run_phpstan($private_cached, $private_uncached, $tool_root, 'PHPStan private level 0', $cache_root, $phpstan_cache, 'private', $private_digest);
	}

	$autoload_probe = write_autoload_probe($temporary_root, $stage_root, $classmap_path, count($private_files) > 0);
	run_command(array(PHP_BINARY, $autoload_probe), $tool_root, 'generated autoload closure', array(0));

	$report = array(
		'autoloadMode' => count($private_files) > 0 ? 'authoritative-private-classmap' : 'native-require-closure',
		'classmapEntries' => count($classmap),
		'composerLockSha256' => hash_file('sha256', $tool_root . '/composer.lock'),
		'formatChangedFiles' => 0,
		'phpFileCount' => count($php_files),
		'phpStanPrivateLevel' => count($private_files) > 0 ? 0 : -1,
		'phpStanPublicLevel' => 6,
		'policyId' => POLICY_ID,
		'policySha256' => $policy_sha256,
		'privatePhpFileCount' => count($private_files),
		'publicPhpFileCount' => count($public_files),
		'schema' => REPORT_SCHEMA,
		'status' => 'passed',
		'wordpressStubsSha256' => hash_file('sha256', $tool_root . '/vendor/php-stubs/wordpress-stubs/wordpress-stubs.php'),
	);
	ksort($report, SORT_STRING);
	foreach ($report as $name => $value) {
		if (is_int($value)) {
			echo $name . '=' . (string) $value . "\n";
		} elseif (is_string($value)) {
			echo $name . '=' . $value . "\n";
		} else {
			throw new RuntimeException('quality report contains an unsupported scalar');
		}
	}
	remove_tree($temporary_root);
	$temporary_root = null;
	release_cache_lock($cache_lock);
} catch (Throwable $failure) {
	$message = $failure->getMessage();
	release_cache_lock($cache_lock);
	$private_paths = array();
	foreach (array($stage_root, $given_stage_root, $cache_stage, $cache_root, $tool_root, $temporary_root) as $private_path) {
		if (is_string($private_path) && $private_path !== '') {
			$private_paths[] = $private_path;
			$canonical_path = realpath($private_path);
			if (is_string($canonical_path) && $canonical_path !== $private_path) {
				$private_paths[] = $canonical_path;
			}
		}
	}
	usort($private_paths, static function (string $left, string $right): int {
		return strlen($right) <=> strlen($left);
	});
	if ($temporary_root !== null && is_dir($temporary_root)) {
		remove_tree($temporary_root);
	}
	foreach ($private_paths as $private_path) {
		$message = str_replace($private_path, '<private-root>', $message);
	}
	$message = preg_replace('/[\r\n]+/', ' | ', $message);
	fwrite(STDERR, 'WPHX3400 ' . trim((string) $message) . "\n");
	exit(6);
}

function resolve_directory(string $path, string $label): string
{
	$resolved = realpath($path);
	if ($resolved === false || !is_dir($resolved) || is_link($path)) {
		throw new RuntimeException($label . ' must be a real directory');
	}
	return $resolved;
}

function require_exact_file(string $path, string $label): void
{
	if (!is_file($path) || is_link($path)) {
		throw new RuntimeException($label . ' is missing or is not a regular file');
	}
}

/** @return array<string, mixed> */
function read_json_object(string $path, string $label): array
{
	require_exact_file($path, $label);
	$value = json_decode((string) file_get_contents($path), true, 512, JSON_THROW_ON_ERROR);
	if (!is_array($value) || array_values($value) === $value) {
		throw new RuntimeException($label . ' must be a JSON object');
	}
	return $value;
}

/** @param array<string, mixed> $toolchain */
function validate_toolchain(array $toolchain): void
{
	if (($toolchain['schema'] ?? null) !== 'wordpress-hx.php-quality-toolchain.v1'
		|| ($toolchain['policyId'] ?? null) !== POLICY_ID) {
		throw new RuntimeException('PHP quality toolchain identity is invalid');
	}
}

/** @param array<string, string> $expected */
function validate_installed_versions(array $expected): void
{
	foreach ($expected as $package => $version) {
		if (!InstalledVersions::isInstalled($package)) {
			throw new RuntimeException('installed PHP quality graph omitted ' . $package);
		}
		$actual = InstalledVersions::getPrettyVersion($package);
		if (!is_string($actual) || ltrim($actual, 'v') !== ltrim($version, 'v')) {
			throw new RuntimeException('installed PHP quality graph has the wrong version for ' . $package);
		}
	}
}

/** @return array<string, string> */
function collect_php_files(string $root): array
{
	$result = array();
	$iterator = new RecursiveIteratorIterator(
		new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS),
		RecursiveIteratorIterator::SELF_FIRST
	);
	foreach ($iterator as $item) {
		/** @var SplFileInfo $item */
		if ($item->isLink()) {
			throw new RuntimeException('generated plugin stage contains a symbolic link');
		}
		if ($item->isDir()) {
			continue;
		}
		if (!$item->isFile()) {
			throw new RuntimeException('generated plugin stage contains a special file');
		}
		$absolute = $item->getPathname();
		$relative = str_replace(DIRECTORY_SEPARATOR, '/', substr($absolute, strlen($root) + 1));
		if (substr($relative, -4) === '.php') {
			$result[$relative] = $absolute;
		}
	}
	ksort($result, SORT_STRING);
	return $result;
}

function create_private_temporary_directory(): string
{
	$root = rtrim(sys_get_temp_dir(), DIRECTORY_SEPARATOR)
		. DIRECTORY_SEPARATOR
		. 'wordpresshx-php-quality-'
		. bin2hex(random_bytes(12));
	if (!mkdir($root, 0700) || !is_dir($root)) {
		throw new RuntimeException('could not create the private PHP quality stage');
	}
	$canonical = realpath($root);
	if (!is_string($canonical)) {
		throw new RuntimeException('could not resolve the private PHP quality stage');
	}
	return $canonical;
}

/**
 * @param array<string, string> $files
 * @return array<string, string>
 */
function copy_files(array $files, string $destination_root): array
{
	$result = array();
	foreach ($files as $relative => $source) {
		$destination = $destination_root . '/' . $relative;
		$directory = dirname($destination);
		if (!is_dir($directory) && !mkdir($directory, 0700, true) && !is_dir($directory)) {
			throw new RuntimeException('could not create the private formatter stage');
		}
		if (!copy($source, $destination)) {
			throw new RuntimeException('could not copy generated PHP into the formatter stage');
		}
		chmod($destination, 0600);
		$result[$relative] = $destination;
	}
	return $result;
}

/**
 * @param list<string> $command
 * @param list<int> $accepted_statuses
 */
function run_command(array $command, string $cwd, string $label, array $accepted_statuses): void
{
	$descriptors = array(
		0 => array('pipe', 'r'),
		1 => array('pipe', 'w'),
		2 => array('pipe', 'w'),
	);
	$pipes = array();
	$process = proc_open($command, $descriptors, $pipes, $cwd, null, array('bypass_shell' => true));
	if (!is_resource($process)) {
		throw new RuntimeException('could not start ' . $label);
	}
	fclose($pipes[0]);
	$stdout = stream_get_contents($pipes[1]);
	$stderr = stream_get_contents($pipes[2]);
	fclose($pipes[1]);
	fclose($pipes[2]);
	$status = proc_close($process);
	if (!in_array($status, $accepted_statuses, true)) {
		$transcript = trim((string) $stdout . "\n" . (string) $stderr);
		throw new RuntimeException($label . ' failed' . ($transcript === '' ? '' : ': ' . $transcript));
	}
}

/**
 * @param array<string, string> $private_files
 * @return array<string, string>
 */
function validate_classmap(string $stage_root, string $classmap_path, array $private_files): array
{
	require_exact_file($classmap_path, 'private PHP classmap');
	$classmap = require $classmap_path;
	if (!is_array($classmap) || count($classmap) === 0) {
		throw new RuntimeException('private PHP classmap must be a non-empty array');
	}
	$runtime_root = realpath($stage_root . '/' . PRIVATE_PREFIX . 'runtime');
	if ($runtime_root === false || !is_dir($runtime_root)) {
		throw new RuntimeException('private PHP runtime root is missing');
	}
	$normalized = array();
	$mapped_paths = array();
	foreach ($classmap as $class_name => $mapped_path) {
		if (!is_string($class_name)
			|| preg_match('/^[A-Za-z_][A-Za-z0-9_]*(?:\\\\[A-Za-z_][A-Za-z0-9_]*)*$/D', $class_name) !== 1
			|| !is_string($mapped_path)) {
			throw new RuntimeException('private PHP classmap contains an invalid entry');
		}
		$resolved = realpath($mapped_path);
		if ($resolved === false
			|| !is_file($resolved)
			|| is_link($mapped_path)
			|| strpos($resolved, $runtime_root . DIRECTORY_SEPARATOR) !== 0) {
			throw new RuntimeException('private PHP classmap entry escapes its runtime root');
		}
		$canonical = strtolower($class_name);
		if (isset($normalized[$canonical]) || isset($mapped_paths[$resolved])) {
			throw new RuntimeException('private PHP classmap contains a duplicate symbol or file');
		}
		$symbols = declared_symbols($resolved);
		if (!isset($symbols['class:' . $canonical])) {
			throw new RuntimeException('private PHP classmap key does not match its declaration');
		}
		$normalized[$canonical] = $resolved;
		$mapped_paths[$resolved] = true;
	}
	foreach ($private_files as $relative => $absolute) {
		if ($relative === PRIVATE_PREFIX . 'classmap.php' || substr($relative, -15) === '/_polyfills.php') {
			continue;
		}
		foreach (declared_symbols($absolute) as $symbol => $_file) {
			if (strpos($symbol, 'class:') === 0 && !isset($normalized[substr($symbol, 6)])) {
				throw new RuntimeException('private PHP declaration is absent from its authoritative classmap');
			}
		}
	}
	ksort($classmap, SORT_STRING);
	return $classmap;
}

/** @param array<string, string> $php_files */
function validate_duplicate_symbols(array $php_files): void
{
	$symbols = array();
	foreach ($php_files as $relative => $absolute) {
		foreach (declared_symbols($absolute) as $symbol => $_file) {
			if (isset($symbols[$symbol])) {
				throw new RuntimeException('duplicate PHP symbol ' . $symbol . ' in ' . $symbols[$symbol] . ' and ' . $relative);
			}
			$symbols[$symbol] = $relative;
		}
	}
}

/** @return array<string, string> */
function declared_symbols(string $path): array
{
	$tokens = token_get_all((string) file_get_contents($path));
	$symbols = array();
	$namespace = '';
	$brace_depth = 0;
	$class_depths = array();
	$await_class_brace = false;
	$count = count($tokens);
	for ($index = 0; $index < $count; $index++) {
		$token = $tokens[$index];
		if (is_string($token)) {
			if ($token === '{') {
				$brace_depth++;
				if ($await_class_brace) {
					$class_depths[] = $brace_depth;
					$await_class_brace = false;
				}
			} elseif ($token === '}') {
				if (count($class_depths) > 0 && end($class_depths) === $brace_depth) {
					array_pop($class_depths);
				}
				$brace_depth--;
			}
			continue;
		}
		$id = $token[0];
		if ($id === T_NAMESPACE) {
			$parts = array();
			for ($cursor = $index + 1; $cursor < $count; $cursor++) {
				$candidate = $tokens[$cursor];
				if (is_string($candidate) && ($candidate === ';' || $candidate === '{')) {
					break;
				}
				if (is_array($candidate)
					&& ($candidate[0] === T_STRING
						|| $candidate[0] === T_NS_SEPARATOR
						|| (defined('T_NAME_QUALIFIED') && $candidate[0] === constant('T_NAME_QUALIFIED')))) {
					$parts[] = $candidate[1];
				}
			}
			$namespace = implode('', $parts);
			continue;
		}
		if ($id === T_CLASS || $id === T_INTERFACE || $id === T_TRAIT) {
			$previous = previous_significant_token($tokens, $index);
			if ($id === T_CLASS && ($previous === T_NEW || $previous === T_DOUBLE_COLON)) {
				continue;
			}
			$name = next_named_token($tokens, $index);
			if ($name === null) {
				throw new RuntimeException('named PHP class-like declaration is missing its identifier');
			}
			$qualified = $namespace === '' ? $name : $namespace . '\\' . $name;
			$symbols['class:' . strtolower($qualified)] = $path;
			$await_class_brace = true;
			continue;
		}
		if ($id === T_FUNCTION && count($class_depths) === 0) {
			$name = next_named_token($tokens, $index);
			if ($name !== null) {
				$qualified = $namespace === '' ? $name : $namespace . '\\' . $name;
				$symbols['function:' . strtolower($qualified)] = $path;
			}
		}
	}
	return $symbols;
}

/** @param list<array{0:int, 1:string, 2:int}|string> $tokens */
function previous_significant_token(array $tokens, int $index): ?int
{
	for ($cursor = $index - 1; $cursor >= 0; $cursor--) {
		$token = $tokens[$cursor];
		if (is_string($token)) {
			return null;
		}
		if ($token[0] !== T_WHITESPACE && $token[0] !== T_COMMENT && $token[0] !== T_DOC_COMMENT) {
			return $token[0];
		}
	}
	return null;
}

/** @param list<array{0:int, 1:string, 2:int}|string> $tokens */
function next_named_token(array $tokens, int $index): ?string
{
	$count = count($tokens);
	for ($cursor = $index + 1; $cursor < $count; $cursor++) {
		$token = $tokens[$cursor];
		if (is_string($token)) {
			if ($token === '(') {
				return null;
			}
			continue;
		}
		if ($token[0] === T_STRING) {
			return $token[1];
		}
		if ($token[0] !== T_WHITESPACE && $token[0] !== T_COMMENT && $token[0] !== T_DOC_COMMENT) {
			return null;
		}
	}
	return null;
}

function write_phpstan_autoload(string $temporary_root, string $classmap_path): string
{
	$path = $temporary_root . '/phpstan-autoload.php';
	write_private_file($path, phpstan_autoload_source($classmap_path));
	return $path;
}

function phpstan_autoload_source(string $classmap_path): string
{
	return "<?php\n\ndeclare(strict_types=1);\n\n"
		. '$class_map = require ' . var_export($classmap_path, true) . ";\n"
		. "spl_autoload_register(\n"
		. "\tstatic function ( string \$class_name ) use ( \$class_map ): void {\n"
		. "\t\tif ( isset( \$class_map[ \$class_name ] ) ) {\n"
		. "\t\t\trequire_once \$class_map[ \$class_name ];\n"
		. "\t\t}\n"
		. "\t}\n"
		. ");\n";
}

function write_autoload_probe(string $temporary_root, string $stage_root, string $classmap_path, bool $has_private_runtime): string
{
	$path = $temporary_root . '/autoload-probe.php';
	$source = "<?php\n\ndeclare(strict_types=1);\n\n"
		. "function add_action( \$hook, \$callback, \$priority, \$accepted_args ) {\n"
		. "\treturn true;\n"
		. "}\n"
		. "function add_filter( \$hook, \$callback, \$priority, \$accepted_args ) {\n"
		. "\treturn true;\n"
		. "}\n"
		// The private runtime loader starts only on a UTF-8 site (WPHX5207).
		. "function get_option( \$option, \$default_value = false ) {\n"
		. "\treturn 'blog_charset' === \$option ? 'UTF-8' : \$default_value;\n"
		. "}\n"
		. "function is_utf8_charset( \$blog_charset = null ) {\n"
		. "\treturn 'UTF-8' === \$blog_charset;\n"
		. "}\n"
		. "define( 'ABSPATH', __DIR__ );\n"
		. '$status = require ' . var_export($stage_root . '/includes/autoload.php', true) . ";\n";
	if ($has_private_runtime) {
		$source .= "if ( true !== \$status ) { exit( 10 ); }\n"
			. '$class_map = require ' . var_export($classmap_path, true) . ";\n"
			. "foreach ( array_keys( \$class_map ) as \$class_name ) {\n"
			. "\tif ( ! class_exists( \$class_name ) && ! interface_exists( \$class_name ) && ! trait_exists( \$class_name ) ) { exit( 11 ); }\n"
			. "}\n";
	} else {
		$source .= "if ( 1 !== \$status && true !== \$status ) { exit( 12 ); }\n";
	}
	$source .= "fwrite( STDOUT, \"autoload-ok\\n\" );\n";
	write_private_file($path, $source);
	return $path;
}

function write_private_file(string $path, string $source): void
{
	if (file_put_contents($path, $source, LOCK_EX) === false) {
		throw new RuntimeException('could not write a private PHP quality probe');
	}
	chmod($path, 0600);
}

/**
 * One PHPStan analysis: with the cache when there is a cached command,
 * otherwise the uncached one. A failing cached analysis is checked once more
 * with the uncached command on the given stage, and that verdict counts: so
 * the cache can never fail a run (PHPStan exits 1 for a damaged container
 * cache as for a finding). When the uncached run passes, the cache was wrong
 * and is removed.
 *
 * @param list<string>|null $cached
 * @param list<string> $uncached
 */
function run_phpstan(?array $cached, array $uncached, string $tool_root, string $label, ?string $cache_root, ?string $phpstan_cache, string $name, string $digest): void
{
	if ($cached === null || $cache_root === null || $phpstan_cache === null) {
		run_command($uncached, $tool_root, $label, array(0));
		return;
	}
	$key = prepare_result_cache($cache_root, $phpstan_cache, $name, $digest);
	try {
		run_command($cached, $tool_root, $label, array(0));
	} catch (RuntimeException $failure) {
		run_command($uncached, $tool_root, $label, array(0));
		remove_cache_path($cache_root, $phpstan_cache);
		make_private_directory($phpstan_cache);
		return;
	} finally {
		// PHPStan has written its result cache for exactly these files (or
		// nothing, if it stopped); either is right for the next run with them.
		if (is_dir($phpstan_cache)) {
			write_cache_file($cache_root, $key, $digest . "\n");
		}
	}
}

/**
 * PHPStan's result cache for one analysis, used only for exactly the files it
 * was made from. PHPStan analyses again only the files that changed and the
 * files that it records as using them, and it does not record every use: a
 * callable in a string or a global constant, for example. So when the
 * analysed files' digest differs from the one recorded beside the result
 * cache, the result cache is removed first and PHPStan analyses all files
 * (with its parsed stubs and compiled configuration still cached). The
 * record is removed before the result cache and written only after PHPStan
 * ends, so a run that stops in between leaves no record and the next run
 * starts afresh. Returns the record's path.
 */
function prepare_result_cache(string $cache_root, string $phpstan_cache, string $name, string $digest): string
{
	$key = $phpstan_cache . '/result-' . $name . '.key';
	$result = $phpstan_cache . '/result-' . $name . '.php';
	$recorded = is_file($key) && !is_link($key) ? file_get_contents($key) : false;
	if ($recorded !== $digest . "\n") {
		foreach (array($key, $result) as $path) {
			if (file_exists($path) || is_link($path)) {
				remove_cache_path($cache_root, $path);
			}
		}
	}
	return $key;
}

/**
 * The digest of PHP files: each one's stage-relative path and SHA-256.
 *
 * @param array<string, string> $files
 */
function files_digest(array $files): string
{
	$context = hash_init('sha256');
	foreach ($files as $relative => $absolute) {
		$sha256 = hash_file('sha256', $absolute);
		if (!is_string($sha256)) {
			throw new RuntimeException('could not read generated PHP for its digest');
		}
		hash_update($context, $relative . "\0" . $sha256 . "\0");
	}
	return hash_final($context);
}

/**
 * `$files` (stage-relative path => path) with the paths of the cache's copy of the stage.
 *
 * @param array<string, string> $files
 * @return array<string, string>
 */
function cache_stage_paths(string $cache_stage, array $files): array
{
	$paths = array();
	foreach (array_keys($files) as $relative) {
		$paths[$relative] = $cache_stage . '/' . $relative;
	}
	return $paths;
}

/**
 * Whether the cache can hold PHPStan's configuration: PHPStan's configuration
 * reads `%name%` in a path as a parameter, and an excluded path with `*`, `?`,
 * `[` or `]` as a pattern. A cache or tool path with them runs without the cache.
 */
function cache_paths_are_plain(string $cache_root, string $tool_root): bool
{
	return preg_match('/[%*?\[\]]/', $cache_root) !== 1 && strpos($tool_root, '%') === false;
}

/**
 * An exclusive lock on the cache, or null when another run keeps it for
 * CACHE_LOCK_WAIT_SECONDS or it cannot be opened; the run then uses no cache.
 *
 * @return resource|null
 */
function acquire_cache_lock(string $cache_root)
{
	$path = $cache_root . '/lock';
	if (is_link($path) || (file_exists($path) && !is_file($path))) {
		return null;
	}
	$handle = @fopen($path, 'c');
	if ($handle === false) {
		return null;
	}
	$deadline = microtime(true) + CACHE_LOCK_WAIT_SECONDS;
	while (!flock($handle, LOCK_EX | LOCK_NB)) {
		if (microtime(true) >= $deadline) {
			fclose($handle);
			return null;
		}
		usleep(100000);
	}
	return $handle;
}

/** @param resource|null $handle */
function release_cache_lock($handle): void
{
	if (is_resource($handle)) {
		flock($handle, LOCK_UN);
		fclose($handle);
	}
}

/** Replace the cache's stage with a copy of the complete stage; returns the copy's root. */
function copy_stage(string $source_root, string $cache_root): string
{
	$destination_root = $cache_root . '/stage';
	if (file_exists($destination_root) || is_link($destination_root)) {
		remove_cache_path($cache_root, $destination_root);
	}
	make_private_directory($destination_root);
	$iterator = new RecursiveIteratorIterator(
		new RecursiveDirectoryIterator($source_root, FilesystemIterator::SKIP_DOTS),
		RecursiveIteratorIterator::SELF_FIRST
	);
	foreach ($iterator as $item) {
		/** @var SplFileInfo $item */
		if ($item->isLink()) {
			throw new RuntimeException('generated plugin stage contains a symbolic link');
		}
		$destination = $destination_root . '/' . substr($item->getPathname(), strlen($source_root) + 1);
		if ($item->isDir()) {
			make_private_directory($destination);
			continue;
		}
		if (!$item->isFile()) {
			throw new RuntimeException('generated plugin stage contains a special file');
		}
		if (!copy($item->getPathname(), $destination)) {
			throw new RuntimeException('could not copy the generated plugin into the PHP quality cache');
		}
		chmod($destination, 0600);
	}
	return resolve_directory($destination_root, 'cached plugin stage');
}

/**
 * The PHPStan tmpDir of this policy below the cache. Its name holds the policy
 * digest, so a cache written under another policy (another run.php, PHPStan
 * configuration, ruleset or tool lock) is never read; such caches are removed.
 */
function prepare_phpstan_cache(string $cache_root, string $policy_sha256): string
{
	$name = 'phpstan-' . substr($policy_sha256, 0, 16);
	$entries = scandir($cache_root);
	if ($entries === false) {
		throw new RuntimeException('could not inspect the PHP quality cache');
	}
	foreach ($entries as $entry) {
		if (preg_match('/^phpstan-[0-9a-f]{16}$/D', $entry) === 1 && $entry !== $name) {
			remove_cache_path($cache_root, $cache_root . '/' . $entry);
		}
	}
	$path = $cache_root . '/' . $name;
	if (is_link($path) || (file_exists($path) && !is_dir($path))) {
		remove_cache_path($cache_root, $path);
	}
	if (!is_dir($path)) {
		make_private_directory($path);
	}
	return $path;
}

/** A PHPStan configuration that includes the policy's and keeps its caches below the PHP quality cache. */
function write_phpstan_config(string $cache_root, string $name, string $policy_config, string $phpstan_cache, ?string $excluded_directory): string
{
	$source = "includes:\n\t- " . neon_string($policy_config) . "\n"
		. "parameters:\n"
		. "\ttmpDir: " . neon_string($phpstan_cache) . "\n"
		. "\tresultCachePath: " . neon_string($phpstan_cache . '/result-' . $name . '.php') . "\n";
	if ($excluded_directory !== null) {
		$source .= "\texcludePaths:\n\t\tanalyseAndScan:\n\t\t\t- " . neon_string($excluded_directory) . "\n";
	}
	$path = $cache_root . '/phpstan-' . $name . '.neon';
	write_cache_file($cache_root, $path, $source);
	return $path;
}

/** A double-quoted NEON string, which takes JSON's escapes. */
function neon_string(string $value): string
{
	return json_encode($value, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
}

function make_private_directory(string $path): void
{
	if (!is_dir($path) && !@mkdir($path, 0700) && !is_dir($path)) {
		throw new RuntimeException('could not create a PHP quality cache directory');
	}
}

/** Write a file in the cache, replacing whatever is there (a link is removed, not followed). */
function write_cache_file(string $cache_root, string $path, string $source): void
{
	if (file_exists($path) || is_link($path)) {
		remove_cache_path($cache_root, $path);
	}
	write_private_file($path, $source);
}

/** Remove a file or directory tree inside the cache, never the cache's lock or anything outside it. */
function remove_cache_path(string $cache_root, string $path): void
{
	// Callers name cache paths as `$cache_root . '/' . $name`.
	$prefix = $cache_root . '/';
	if (strpos($path, $prefix) !== 0 || $path === $prefix . 'lock' || strpos(substr($path, strlen($prefix)), '..') !== false) {
		throw new RuntimeException('refusing to remove an unexpected PHP quality cache path');
	}
	if (is_link($path) || is_file($path)) {
		if (!unlink($path)) {
			throw new RuntimeException('could not remove a PHP quality cache file');
		}
		return;
	}
	if (is_dir($path)) {
		remove_tree_child($path);
	}
}

/** @param list<string> $relative_paths */
function digest_files(string $root, array $relative_paths): string
{
	$context = hash_init('sha256');
	foreach ($relative_paths as $relative) {
		$path = $root . '/' . $relative;
		require_exact_file($path, 'PHP quality policy input');
		hash_update($context, $relative . "\0" . hash_file('sha256', $path) . "\0");
	}
	return hash_final($context);
}

function remove_tree(string $root): void
{
	$system_temporary_root = realpath(sys_get_temp_dir());
	if (!is_string($system_temporary_root)) {
		throw new RuntimeException('could not resolve the system temporary directory');
	}
	$prefix = rtrim($system_temporary_root, DIRECTORY_SEPARATOR) . DIRECTORY_SEPARATOR . 'wordpresshx-php-quality-';
	if (strpos($root, $prefix) !== 0 || !is_dir($root) || is_link($root)) {
		throw new RuntimeException('refusing to remove an unexpected PHP quality path');
	}
	$entries = scandir($root);
	if ($entries === false) {
		throw new RuntimeException('could not inspect the private PHP quality path');
	}
	foreach ($entries as $entry) {
		if ($entry === '.' || $entry === '..') {
			continue;
		}
		$path = $root . DIRECTORY_SEPARATOR . $entry;
		if (is_link($path) || is_file($path)) {
			if (!unlink($path)) {
				throw new RuntimeException('could not remove a private PHP quality file');
			}
		} elseif (is_dir($path)) {
			remove_tree_child($path);
		} else {
			throw new RuntimeException('private PHP quality path changed to a special file');
		}
	}
	if (!rmdir($root)) {
		throw new RuntimeException('could not remove the private PHP quality directory');
	}
}

function remove_tree_child(string $root): void
{
	$entries = scandir($root);
	if ($entries === false) {
		throw new RuntimeException('could not inspect a private PHP quality subdirectory');
	}
	foreach ($entries as $entry) {
		if ($entry === '.' || $entry === '..') {
			continue;
		}
		$path = $root . DIRECTORY_SEPARATOR . $entry;
		if (is_link($path) || is_file($path)) {
			if (!unlink($path)) {
				throw new RuntimeException('could not remove a private PHP quality file');
			}
		} elseif (is_dir($path)) {
			remove_tree_child($path);
		} else {
			throw new RuntimeException('private PHP quality path changed to a special file');
		}
	}
	if (!rmdir($root)) {
		throw new RuntimeException('could not remove a private PHP quality subdirectory');
	}
}
