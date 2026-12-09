<?php

declare(strict_types=1);

// Test-only helper for the editor examples' WordPress check, run with PHP
// inside the WordPress container:
//
//   prepare <translator-login> <translator-password>
//       Serve the site as http://wordpress-mysql, the name the Playwright
//       container reaches it by; store a draft post and a draft page; and
//       create an administrator whose language is German (de_DE), with a
//       draft post of their own, which no other user's editor locks.
//   translate <domain> <msgid> <translation>
//       Store a German script translation of one message for the plugin
//       whose text domain is <domain>, for its script editor/extensions.js,
//       where WordPress looks for a language pack's file:
//       wp-content/languages/plugins/<domain>-de_DE-<md5 of editor/extensions.js>.json.
//   script <slug> <adapter-class> post|widgets
//       Call the generated adapter's enqueueEditorExtensions, which WordPress
//       calls on enqueue_block_editor_assets, as in the post editor or, with
//       wp-edit-widgets enqueued first, as in the widgets editor; print
//       whether it hooked that action and how it enqueued the plugin's editor
//       extensions script.
//
// The plugin itself is installed, activated and removed through WordPress's
// own installer and plugin functions (scripts/scaffold/plugin-zip-wordpress.php
// and compiler/wordpress/runtime/activate-plugin.php).

if ($argc < 2) {
    fwrite(STDERR, "usage: editor-examples-wordpress.php prepare <login> <password> | translate <domain> <msgid> <translation> | script <slug> <adapter-class> post|widgets\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mysql';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mysql';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

$command = $argv[1];
if ('prepare' === $command && 4 === $argc) {
    update_option('home', 'http://wordpress-mysql', false);
    update_option('siteurl', 'http://wordpress-mysql', false);
    update_user_option(1, 'show_welcome_panel', 0, true);
    $post_id = wp_insert_post(
        array(
            'post_title' => 'Typed release note',
            'post_content' => '<!-- wp:paragraph --><p>Editor check.</p><!-- /wp:paragraph -->',
            'post_status' => 'draft',
            'post_type' => 'post',
            'post_author' => 1,
        ),
        true
    );
    $page_id = wp_insert_post(
        array(
            'post_title' => 'Page without the sidebars',
            'post_content' => '<!-- wp:paragraph --><p>Post-type visibility check.</p><!-- /wp:paragraph -->',
            'post_status' => 'draft',
            'post_type' => 'page',
            'post_author' => 1,
        ),
        true
    );
    $translator = wp_insert_user(
        array(
            'user_login' => $argv[2],
            'user_pass' => $argv[3],
            'user_email' => $argv[2] . '@example.invalid',
            'role' => 'administrator',
            'locale' => 'de_DE',
        )
    );
    $translator_post_id = is_wp_error($translator) ? $translator : wp_insert_post(
        array(
            'post_title' => 'Übersetzte Notiz',
            'post_content' => '<!-- wp:paragraph --><p>Translation check.</p><!-- /wp:paragraph -->',
            'post_status' => 'draft',
            'post_type' => 'post',
            'post_author' => $translator,
        ),
        true
    );
    if (is_wp_error($post_id) || is_wp_error($page_id) || is_wp_error($translator) || is_wp_error($translator_post_id)) {
        fwrite(STDERR, "unable to prepare the editor examples' site\n");
        exit(1);
    }
    echo wp_json_encode(
        array(
            'home' => home_url(),
            'pageId' => $page_id,
            'postId' => $post_id,
            'translatorLocale' => get_user_locale($translator),
            'translatorPostId' => $translator_post_id,
            'wordpressVersion' => get_bloginfo('version'),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('translate' === $command && 5 === $argc) {
    $domain = $argv[2];
    if (1 !== preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $domain)) {
        fwrite(STDERR, "invalid text domain\n");
        exit(2);
    }
    // load_script_textdomain() names a plugin script's file after the md5 of
    // its path inside the plugin folder.
    $directory = WP_LANG_DIR . '/plugins';
    $path = $directory . '/' . $domain . '-de_DE-' . md5('editor/extensions.js') . '.json';
    if (!wp_mkdir_p($directory)) {
        fwrite(STDERR, "unable to create the language directory\n");
        exit(1);
    }
    $document = array(
        'domain' => 'messages',
        'locale_data' => array(
            'messages' => array(
                '' => array(
                    'domain' => 'messages',
                    'lang' => 'de_DE',
                    'plural-forms' => 'nplurals=2; plural=(n != 1);',
                ),
                $argv[3] => array($argv[4]),
            ),
        ),
    );
    file_put_contents($path, wp_json_encode($document, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE));
    echo wp_json_encode(array('file' => substr($path, strlen(WP_LANG_DIR) + 1)), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('script' === $command && 5 === $argc && in_array($argv[4], array('post', 'widgets'), true)) {
    $slug = $argv[2];
    $bridge = $argv[3];
    $handle = 'wphx-' . $slug . '-editor-extensions';
    // In a widgets editor, WordPress enqueues wp-edit-widgets before it fires enqueue_block_editor_assets.
    if ('widgets' === $argv[4]) {
        wp_enqueue_script('wp-edit-widgets');
    }
    $hooked = has_action('enqueue_block_editor_assets', array($bridge, 'enqueueEditorExtensions'));
    call_user_func(array($bridge, 'enqueueEditorExtensions'));
    $scripts = wp_scripts();
    $registered = $scripts->registered[$handle] ?? null;
    $same_file = array();
    foreach ($scripts->registered as $name => $script) {
        if (is_string($script->src) && str_ends_with($script->src, '/' . $slug . '/editor/extensions.js')) {
            $same_file[] = $name;
        }
    }
    echo wp_json_encode(
        array(
            'deps' => null === $registered ? null : $registered->deps,
            'enqueued' => wp_script_is($handle, 'enqueued'),
            'footer' => null === $registered ? null : $scripts->get_data($handle, 'group'),
            'handlesForTheFile' => $same_file,
            'hookedOnEditorAssets' => $hooked,
            'src' => null === $registered ? null : $registered->src,
            'textdomain' => null === $registered ? null : $registered->textdomain,
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

fwrite(STDERR, "unknown or malformed command\n");
exit(2);
