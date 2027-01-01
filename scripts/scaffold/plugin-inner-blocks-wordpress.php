<?php

declare(strict_types=1);

// The WordPress side of test-plugin-inner-blocks.py, run in the WordPress
// container:
//
//   probe <plugin-slug>
//       For every block of the plugin, `parent`, `ancestor` and
//       `allowed_blocks` as WP_Block_Type holds them (null when block.json
//       leaves them out), and the same three as
//       get_block_editor_server_block_settings() gives the block editor; and
//       the names of all the blocks that WordPress itself registers (core/).
//   script-debug on|off
//       Add SCRIPT_DEBUG to wp-config.php, or remove it again. With it,
//       WordPress loads the development builds of its scripts, among them
//       React's, which reports React's warnings to the browser console.
//
// This harness only observes, apart from wp-config.php: the plugin's own
// generated PHP registers its blocks on init.

if ($argc !== 3 || !(('probe' === $argv[1] && preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $argv[2]))
    || ('script-debug' === $argv[1] && in_array($argv[2], array('on', 'off'), true)))) {
    fwrite(STDERR, "usage: plugin-inner-blocks-wordpress.php probe <plugin-slug> | script-debug on|off\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

if ('script-debug' === $argv[1]) {
    // The line goes above the image's "stop editing" line, so it is defined
    // before wp-settings.php runs (wp-config-docker.php in the image).
    $path = ABSPATH . 'wp-config.php';
    $line = "define( 'SCRIPT_DEBUG', true );\n";
    $anchor = "/* That's all, stop editing! Happy publishing. */";
    $config = str_replace($line, '', (string) file_get_contents($path));
    if (1 !== substr_count($config, $anchor)) {
        fwrite(STDERR, "wp-config.php has no single stop-editing line\n");
        exit(1);
    }
    if ('on' === $argv[2]) {
        $config = str_replace($anchor, $line . $anchor, $config);
    }
    file_put_contents($path, $config);
    // Apache's opcode cache looks for a changed file only once in this many seconds;
    // a request before that would still run without the change.
    sleep((int) ini_get('opcache.revalidate_freq') + 1);
    echo wp_json_encode(array('scriptDebug' => 'on' === $argv[2])), "\n";
    exit(0);
}

require_once ABSPATH . 'wp-admin/includes/post.php';

$slug = $argv[2];
$registry = WP_Block_Type_Registry::get_instance();
$editorSettings = get_block_editor_server_block_settings();
$blocks = array();
$core = array();
foreach ($registry->get_all_registered() as $name => $type) {
    if (0 === strpos($name, 'core/')) {
        $core[] = $name;
    }
    if (0 !== strpos($name, $slug . '/')) {
        continue;
    }
    $settings = $editorSettings[$name] ?? array();
    $blocks[$name] = array(
        'registered' => array(
            'parent' => $type->parent,
            'ancestor' => $type->ancestor,
            'allowedBlocks' => $type->allowed_blocks,
        ),
        'editor' => array(
            'parent' => $settings['parent'] ?? null,
            'ancestor' => $settings['ancestor'] ?? null,
            'allowedBlocks' => $settings['allowedBlocks'] ?? null,
        ),
    );
}
ksort($blocks);
sort($core);
// Only the first shelf inherits the card title. Let WordPress parse the comments and pass context down the tree.
$shelf = '<!-- wp:nested-cards/shelf /-->';
$card = '<!-- wp:nested-cards/card {"title":"Art \u0026 craft"} -->' . $shelf . '<!-- /wp:nested-cards/card -->';
$html = do_blocks($card . $shelf);
echo wp_json_encode(array('blocks' => $blocks, 'coreBlocks' => $core, 'shelves' => $html), JSON_UNESCAPED_SLASHES), "\n";
