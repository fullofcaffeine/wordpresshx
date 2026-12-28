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
	'wordpress-compat.stub',
);
const EXTERN_CONFIGURATION = 'phpstan-extern-php.neon';
// How long a run waits for another run that uses the same cache before it runs without the cache.
const CACHE_LOCK_WAIT_SECONDS = 10;
const PHPSTAN_MEMORY_LIMIT = '768M';
// The exit status for NoVerdict. The CLI's PluginPhpQuality.hx knows this number.
const NO_VERDICT_STATUS = 7;

/** A tool stopped before it judged the PHP, which says nothing about the PHP. */
final class NoVerdict extends RuntimeException
{
}

$tool_root = __DIR__;
$stage_root = null;
$temporary_root = null;
$cache_root = null;
$cache_stage = null;
$cache_lock = null;
$phpstan_cache = null;

try {
	if (PHP_VERSION_ID < 70400) {
		throw new RuntimeException('the PHP quality runner requires PHP 7.4 or newer');
	}
	$usage = 'usage: php run.php <complete-plugin-stage> [--cache=<directory>] [--custom-capabilities=<name>,...] [--extern-php=<directory>]';
	$options = array('cache' => null, 'custom-capabilities' => null, 'extern-php' => null);
	foreach (array_slice($argv, 2) as $argument) {
		if (preg_match('/^--(cache|custom-capabilities|extern-php)=(.+)$/Ds', $argument, $option) !== 1 || $options[$option[1]] !== null) {
			throw new RuntimeException($usage);
		}
		$options[$option[1]] = $option[2];
	}
	if ($argc < 2 || $argv[1] === '') {
		throw new RuntimeException($usage);
	}
	$stage_root = resolve_directory($argv[1], 'complete plugin stage');
	$cache_option = null;
	if ($options['cache'] !== null) {
		// A cache directory that is not there (or not a real directory) only means no cache.
		$cache_option = is_dir($options['cache']) && !is_link($options['cache']) ? realpath($options['cache']) : false;
		$cache_option = is_string($cache_option) ? $cache_option : null;
	}
	$custom_capabilities = $options['custom-capabilities'] === null ? array() : explode(',', $options['custom-capabilities']);
	foreach ($custom_capabilities as $capability) {
		if (preg_match('/^[a-z][a-z0-9_]*$/D', $capability) !== 1) {
			throw new RuntimeException($usage);
		}
	}
	// PHP of other plugins, whose functions and classes the author's code uses. PHPStan reads it and does not check it.
	$extern_root = $options['extern-php'] === null ? null : resolve_directory($options['extern-php'], 'extern PHP directory');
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
	// PHPStan keeps its own cache there: the parsed WordPress stubs and its
	// compiled configuration, which take most of its time when cold. PHPStan
	// still analyses every file each time and keeps no result cache (it is
	// given files and --debug), so the cache holds no verdict. PHPStan keeps
	// caches per analysed file, keyed by path and never pruned, and keys its
	// compiled configuration by the autoload file's path; so it analyses a
	// copy of the stage at a fixed place in the cache, with a fixed autoload
	// file, and the cache does not grow with each run. The lock keeps two runs from
	// using the cache at once; the tools inherit it, so a PHPStan that
	// outlives this process (its parent was stopped) keeps it until it ends.
	// A cache that cannot be used for any reason (also a path with `%`, which
	// PHPStan's configuration reads as a parameter) leaves the run to PHPStan
	// without it.
	if ($cache_option !== null && strpos($cache_option, '%') === false) {
		$cache_lock = acquire_cache_lock($cache_option);
		if ($cache_lock !== null) {
			try {
				with_errors_as_exceptions(static function () use ($stage_root, $extern_root, $cache_option, $tool_root, &$cache_stage, &$phpstan_cache): void {
					$cache_stage = copy_tree($stage_root, $cache_option, 'stage');
					if ($extern_root !== null) {
						remove_cache_path($cache_option, $cache_option . '/' . EXTERN_CONFIGURATION);
						write_extern_configuration($cache_option, $tool_root . '/phpstan-private.neon', copy_tree($extern_root, $cache_option, 'extern-php'));
					}
					$phpstan_cache = prepare_phpstan_cache($cache_option, digest_files($tool_root, POLICY_PATHS));
				});
				$cache_root = $cache_option;
			} catch (Throwable $_cache_failure) {
				release_cache_lock($cache_lock);
				$cache_lock = null;
				$cache_stage = null;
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
	$public_standard = $tool_root . '/phpcs-public.xml';
	if (count($custom_capabilities) > 0) {
		$public_standard = write_custom_capabilities_standard($temporary_root, $public_standard, $custom_capabilities);
	}
	run_command(
		array_merge(
			array(PHP_BINARY, $phpcs, '--no-colors', '--report=full', '--standard=' . $public_standard, '--basepath=' . $stage_root),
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
	$autoload_bootstrap = null;
	if (count($classmap) > 0) {
		$autoload_bootstrap = write_phpstan_autoload($temporary_root, $classmap_path);
	}

	$phpstan = $tool_root . '/vendor/bin/phpstan';
	require_exact_file($phpstan, 'PHPStan executable');
	// Both analyses read the 5.5 MB WordPress 7.0 stubs, which take most of
	// their memory until PHPStan's cache holds them: 317 MB for one private
	// file that names a WordPress class. Measured on PHP 8.4 for a plugin with
	// a post type and 38 private files: private 517 MB with an empty cache,
	// 548 MB after the public analysis filled part of it, 317 MB with a full
	// one; public 430 MB, and about 490 MB for a plugin with hooks, routes, a
	// block and a settings page. 768M leaves room above that; 512M did not.
	// `-v` adds the kind of each finding, such as `[identifier=function.notFound]`, which wphx reads to write WPHX3404.
	// Without it PHPStan adds the kind only when it sees that an AI agent runs it.
	$public_phpstan = array(
		PHP_BINARY,
		$phpstan,
		'analyse',
		'--debug',
		'--no-progress',
		'-v',
		'--memory-limit=' . PHPSTAN_MEMORY_LIMIT,
		'--error-format=raw',
		'--configuration=' . $tool_root . '/phpstan-public.neon',
	);
	$private_phpstan = array(
		PHP_BINARY,
		$phpstan,
		'analyse',
		'--debug',
		'--no-progress',
		'-v',
		'--memory-limit=' . PHPSTAN_MEMORY_LIMIT,
		'--error-format=raw',
	);
	$public_uncached = array_merge(
		$public_phpstan,
		$autoload_bootstrap === null ? array() : array('--autoload-file=' . $autoload_bootstrap),
		array_values($public_files)
	);
	$private_configuration = $tool_root . '/phpstan-private.neon';
	$private_uncached = array_merge(
		$private_phpstan,
		array('--configuration=' . ($extern_root === null ? $private_configuration : write_extern_configuration($temporary_root, $private_configuration, $extern_root))),
		array_values($private_files)
	);
	// The same commands on the cache's copy of the stage, with PHPStan's
	// tmpDir (sys_get_temp_dir() . '/phpstan') in the cache.
	$public_cached = null;
	$private_cached = null;
	$cache_environment = null;
	if ($cache_root !== null && $cache_stage !== null && $phpstan_cache !== null) {
		try {
			$cached_autoload = null;
			if ($autoload_bootstrap !== null) {
				$cached_autoload = $cache_root . '/phpstan-autoload.php';
				$autoload_source = phpstan_autoload_source($cache_stage . '/' . PRIVATE_PREFIX . 'classmap.php');
				$cache_for_writes = $cache_root;
				with_errors_as_exceptions(static function () use ($cache_for_writes, $cached_autoload, $autoload_source): void {
					write_cache_file($cache_for_writes, $cached_autoload, $autoload_source);
				});
			}
			$public_cached = array_merge(
				$public_phpstan,
				$cached_autoload === null ? array() : array('--autoload-file=' . $cached_autoload),
				cache_stage_paths($cache_stage, $public_files)
			);
			$private_cached = array_merge(
				$private_phpstan,
				array('--configuration=' . ($extern_root === null ? $private_configuration : $cache_root . '/' . EXTERN_CONFIGURATION)),
				cache_stage_paths($cache_stage, $private_files)
			);
			$cache_environment = environment_with_temporary_directory($phpstan_cache);
		} catch (Throwable $_cache_failure) {
			$public_cached = null;
			$private_cached = null;
		}
	}
	run_phpstan($public_cached, $cache_environment, $public_uncached, $tool_root, 'PHPStan public level 6', $cache_root, $phpstan_cache);
	if (count($private_files) > 0) {
		run_phpstan($private_cached, $cache_environment, $private_uncached, $tool_root, 'PHPStan private level 0', $cache_root, $phpstan_cache);
	}

	$autoload_probe = write_autoload_probe($temporary_root, $stage_root, $classmap_path, count($private_files) > 0, $public_files);
	run_command(array(PHP_BINARY, $autoload_probe), $tool_root, 'generated autoload closure', array(0));

	$policy_sha256 = digest_files($tool_root, POLICY_PATHS);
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
	foreach (array($stage_root, $cache_stage, $cache_root, $tool_root, $temporary_root) as $private_path) {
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
	$no_verdict = $failure instanceof NoVerdict;
	fwrite(STDERR, ($no_verdict ? 'WPHX3402 ' : 'WPHX3400 ') . trim((string) $message) . "\n");
	exit($no_verdict ? NO_VERDICT_STATUS : 6);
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
 * @param array<string, string>|null $environment null for this process's environment
 */
function run_command(array $command, string $cwd, string $label, array $accepted_statuses, ?array $environment = null): void
{
	list($status, $stdout, $stderr) = run_process($command, $cwd, $label, $environment);
	if (!in_array($status, $accepted_statuses, true)) {
		$transcript = trim($stdout . "\n" . $stderr);
		throw new RuntimeException($label . ' failed' . ($transcript === '' ? '' : ': ' . $transcript));
	}
}

/**
 * @param list<string> $command
 * @param array<string, string>|null $environment null for this process's environment
 * @return array{0: int, 1: string, 2: string} exit status, standard output and standard error
 */
function run_process(array $command, string $cwd, string $label, ?array $environment): array
{
	$descriptors = array(
		0 => array('pipe', 'r'),
		1 => array('pipe', 'w'),
		2 => array('pipe', 'w'),
	);
	$pipes = array();
	$process = proc_open($command, $descriptors, $pipes, $cwd, $environment, array('bypass_shell' => true));
	if (!is_resource($process)) {
		throw new RuntimeException('could not start ' . $label);
	}
	fclose($pipes[0]);
	$stdout = stream_get_contents($pipes[1]);
	$stderr = stream_get_contents($pipes[2]);
	fclose($pipes[1]);
	fclose($pipes[2]);
	return array(proc_close($process), (string) $stdout, (string) $stderr);
}

/**
 * One PHPStan process. Its findings are lines `<file>:<line>:<message>`. When
 * it fails without one it has not judged the PHP: it ran out of memory, read
 * no valid configuration, crashed or was stopped.
 *
 * @param list<string> $command
 * @param array<string, string>|null $environment
 */
function run_phpstan_process(array $command, string $cwd, string $label, ?array $environment = null): void
{
	list($status, $stdout, $stderr) = run_process($command, $cwd, $label, $environment);
	if ($status === 0) {
		return;
	}
	// --debug also prints the path of each file that PHPStan reads.
	$lines = array_filter(
		explode("\n", $stdout),
		static function (string $line): bool {
			return trim($line) !== '' && !is_file(trim($line));
		}
	);
	// Where PHP has Xdebug, PHPStan first writes a note about it, in a block of lines that start with `!`. It is not the reason.
	$transcript = trim((string) preg_replace(
		'/^\h*!\h+\[NOTE\] The Xdebug PHP extension.*(?:\R\h*!.*)*/m',
		'',
		implode("\n", $lines) . "\n" . $stderr
	));
	// `?:?:<message>` is an error that belongs to no file. The findings are all that the author needs: on standard error
	// PHPStan adds general advice when an AI agent runs it.
	if (count(preg_grep('/^(?!\?:).+:\d+:/', $lines)) > 0) {
		throw new RuntimeException($label . ' failed: ' . trim(implode("\n", $lines)));
	}
	if (preg_match('/Allowed memory size of|configured PHP memory limit/', $transcript) === 1) {
		throw new NoVerdict(
			$label . ' needed more than the ' . PHPSTAN_MEMORY_LIMIT . ' of memory that wphx allows it, so it stopped without a verdict. '
			. 'This is a limit of wphx, not a mistake in the project, and php.ini does not change it.'
		);
	}
	throw new NoVerdict(
		$label . ' stopped without a verdict (exit status ' . (string) $status . '). '
		. 'This is a fault of wphx, its installation or this machine, not a finding about the project. '
		. ($transcript === '' ? 'PHPStan wrote no message.' : 'PHPStan wrote: ' . $transcript)
	);
}

/**
 * @param array<string, string> $private_files
 * @return array<string, string>
 */
function validate_classmap(string $stage_root, string $classmap_path, array $private_files): array
{
	require_exact_file($classmap_path, 'private PHP classmap');
	// The file gives the class map only where WordPress is loaded.
	if (!defined('ABSPATH')) {
		define('ABSPATH', $stage_root . '/');
	}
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
		if ($relative === PRIVATE_PREFIX . 'classmap.php') {
			continue;
		}
		foreach (declared_symbols($absolute) as $symbol => $_name) {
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
		foreach (declared_symbols($absolute) as $symbol => $_name) {
			if (isset($symbols[$symbol])) {
				throw new RuntimeException('duplicate PHP symbol ' . $symbol . ' in ' . $symbols[$symbol] . ' and ' . $relative);
			}
			$symbols[$symbol] = $relative;
		}
	}
}

/** @return array<string, string> The name of each declared class and function, by its kind and lower-case name. */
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
			$symbols['class:' . strtolower($qualified)] = $qualified;
			$await_class_brace = true;
			continue;
		}
		if ($id === T_FUNCTION && count($class_depths) === 0) {
			$name = next_named_token($tokens, $index);
			if ($name !== null) {
				$qualified = $namespace === '' ? $name : $namespace . '\\' . $name;
				$symbols['function:' . strtolower($qualified)] = $qualified;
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

/**
 * `$standard` with the names that WordPress.WP.Capabilities then knows besides
 * WordPress's own: the custom capabilities that this project declares. The
 * sniff still reports every other unknown capability.
 *
 * @param list<string> $capabilities
 */
function write_custom_capabilities_standard(string $temporary_root, string $standard, array $capabilities): string
{
	$path = $temporary_root . '/phpcs-public-custom-capabilities.xml';
	$elements = '';
	foreach ($capabilities as $capability) {
		$elements .= '<element value="' . $capability . '"/>';
	}
	write_private_file(
		$path,
		'<?xml version="1.0"?><ruleset name="WordPressHx generated public PHP with custom capabilities">'
		. '<rule ref="' . htmlspecialchars($standard, ENT_QUOTES | ENT_XML1) . '"/>'
		. '<rule ref="WordPress.WP.Capabilities"><properties><property name="custom_capabilities" type="array">'
		. $elements
		. '</property></properties></rule></ruleset>'
	);
	return $path;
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
		// Each private class file ends before its class when WordPress is not loaded.
		. "define( 'ABSPATH', __DIR__ );\n"
		. '$class_map = require ' . var_export($classmap_path, true) . ";\n"
		. "spl_autoload_register(\n"
		. "\tstatic function ( string \$class_name ) use ( \$class_map ): void {\n"
		. "\t\tif ( isset( \$class_map[ \$class_name ] ) ) {\n"
		. "\t\t\trequire_once \$class_map[ \$class_name ];\n"
		. "\t\t}\n"
		. "\t}\n"
		. ");\n";
}

/**
 * A program that loads the plugin's or theme's loader and then every class of
 * its public and private files. The loader reads a markup class only when a
 * request uses it, so a class that it does not know would otherwise fail
 * first on a site.
 *
 * @param array<string, string> $public_files
 */
function write_autoload_probe(string $temporary_root, string $stage_root, string $classmap_path, bool $has_private_runtime, array $public_files): string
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
	$public_classes = array();
	foreach ($public_files as $absolute) {
		foreach (declared_symbols($absolute) as $symbol => $name) {
			if (strpos($symbol, 'class:') === 0) {
				$public_classes[] = $name;
			}
		}
	}
	$source .= 'foreach ( ' . var_export($public_classes, true) . " as \$class_name ) {\n"
		. "\tif ( ! class_exists( \$class_name ) && ! interface_exists( \$class_name ) && ! trait_exists( \$class_name ) ) { fwrite( STDERR, 'the loader does not find ' . \$class_name ); exit( 13 ); }\n"
		. "}\n";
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
 * otherwise the uncached one. A failing cached analysis runs once more
 * without the cache, on the given stage, and that verdict counts: so the
 * cache can never fail a run (PHPStan exits 1 for a damaged compiled
 * configuration as for a finding). When that run passes, the cache was
 * wrong, and it is removed if it can be.
 *
 * @param list<string>|null $cached
 * @param array<string, string>|null $environment
 * @param list<string> $uncached
 */
function run_phpstan(?array $cached, ?array $environment, array $uncached, string $tool_root, string $label, ?string $cache_root, ?string $phpstan_cache): void
{
	if ($cached === null || $environment === null || $cache_root === null || $phpstan_cache === null) {
		run_phpstan_process($uncached, $tool_root, $label);
		return;
	}
	try {
		run_phpstan_process($cached, $tool_root, $label, $environment);
	} catch (RuntimeException $failure) {
		run_phpstan_process($uncached, $tool_root, $label);
		try {
			with_errors_as_exceptions(static function () use ($cache_root, $phpstan_cache): void {
				remove_cache_path($cache_root, $phpstan_cache);
				make_private_directory($phpstan_cache);
			});
		} catch (Throwable $_cleanup_failure) {
			// The next failing cached run checks again without the cache.
		}
	}
}

/**
 * This process's environment with every temporary directory variable set to
 * `$directory`, so that PHPStan's tmpDir is `$directory . '/phpstan'`.
 *
 * @return array<string, string>
 */
function environment_with_temporary_directory(string $directory): array
{
	$environment = array();
	foreach (getenv() as $name => $value) {
		if (is_string($name) && is_string($value)) {
			$environment[$name] = $value;
		}
	}
	foreach (array('TMPDIR', 'TMP', 'TEMP') as $name) {
		$environment[$name] = $directory;
	}
	return $environment;
}

/**
 * The paths of `$files` in the cache's copy of the stage.
 *
 * @param array<string, string> $files
 * @return list<string>
 */
function cache_stage_paths(string $cache_stage, array $files): array
{
	$paths = array();
	foreach (array_keys($files) as $relative) {
		$paths[] = $cache_stage . '/' . $relative;
	}
	return $paths;
}

/**
 * Run `$work` with PHP warnings and notices thrown as exceptions, so that a
 * cache problem neither prints to the output (wphx fails a run that writes
 * to standard error) nor goes unnoticed.
 */
function with_errors_as_exceptions(callable $work): void
{
	set_error_handler(static function (int $severity, string $message): bool {
		throw new ErrorException($message, 0, $severity);
	});
	try {
		$work();
	} finally {
		restore_error_handler();
	}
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
	while (!@flock($handle, LOCK_EX | LOCK_NB)) {
		if (microtime(true) >= $deadline) {
			@fclose($handle);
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
		@flock($handle, LOCK_UN);
		@fclose($handle);
	}
}

/**
 * The private analysis's configuration with the PHP in `$extern_root` to read, in `$directory`.
 * PHPStan says nothing about a file that it cannot parse, and then knows none of its functions. So it reads PHP as
 * new as the PHP that runs it, whose `php -l` the files have passed; that the generated PHP runs on PHP 7.4 is
 * PHPCompatibility's to check.
 * In the cache it has a fixed path, so PHPStan's compiled configuration stays warm.
 */
function write_extern_configuration(string $directory, string $base, string $extern_root): string
{
	$path = $directory . '/' . EXTERN_CONFIGURATION;
	$flags = JSON_THROW_ON_ERROR | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE;
	// In a parameter, `%name%` stands for another parameter, and `%%` for a percent sign.
	write_private_file($path, "includes:\n\t- " . json_encode($base, $flags)
		. "\nparameters:\n\tphpVersion: " . PHP_VERSION_ID . "\n\tscanDirectories:\n\t\t- " . json_encode(str_replace('%', '%%', $extern_root), $flags) . "\n");
	return $path;
}

/** Replace the cache's directory `$name` with a copy of the complete `$source_root`; returns the copy's root. */
function copy_tree(string $source_root, string $cache_root, string $name): string
{
	$destination_root = $cache_root . '/' . $name;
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
	return resolve_directory($destination_root, 'cached ' . $name . ' directory');
}

/**
 * PHPStan's temporary directory for this policy, in the cache. Its name holds
 * the policy digest, so a cache written under another policy (another
 * run.php, PHPStan configuration, ruleset or tool lock) is never read; such
 * directories are removed.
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
	make_private_directory($path);
	return $path;
}

function make_private_directory(string $path): void
{
	if (!is_dir($path) && !mkdir($path, 0700) && !is_dir($path)) {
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
