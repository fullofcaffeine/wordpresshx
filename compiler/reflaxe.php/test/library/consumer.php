<?php
/**
 * Loads two builds of the same Haxe library, each in its own namespace, into
 * one PHP process and calls both. A library build has no bootstrap file, so
 * this loads the files its manifest lists in loadOrder. Expected output:
 * expected.stdout.
 */

declare(strict_types=1);

function load_library(string $root): void
{
    $manifest = json_decode((string) file_get_contents($root . '/reflaxe.php-artifacts.json'), true, 16, JSON_THROW_ON_ERROR);
    foreach ($manifest['loadOrder'] as $path) {
        require_once $root . '/' . $path;
    }
}

load_library($argv[1]);
load_library($argv[2]);

echo \Acme\First\Hx_7_library_6_Labels::badge('café', 41), "\n";
echo \Acme\Second\Hx_7_library_6_Labels::badge('tea', 2147483647), "\n";
echo \Acme\First\Hx_7_library_6_Labels::measured('A🚀'), "\n";
echo \Acme\Second\Hx_7_library_7_Counter::next(-1), "\n";
