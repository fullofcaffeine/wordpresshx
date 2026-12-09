<?php

declare(strict_types=1);

// Run WordPress 7.0's own code paths that fire the core hooks of the typed-core
// test plugin, inside the WordPress container, and print what came back:
//
//   core-hooks-wordpress.php <bridge-class>
//       wp_insert_post() fires save_post, the_content() and wp_trim_excerpt()
//       apply the_content and excerpt_length, comments_open() applies
//       comments_open, and get_the_title() applies the_title. The plugin
//       registered a typed Haxe callback on each through CoreHooks. Every
//       _doing_it_wrong() report is recorded: the generated adapter reports a
//       call whose arguments do not have the contract's types, so an empty
//       list means core passed what the contracts say.
//   core-hooks-wordpress.php <bridge-class> debug
//       With WP_DEBUG on, _doing_it_wrong() translates its message (gettext)
//       and calls wp_trigger_error() (wp_trigger_error_run), both hooks with
//       a typed callback of the plugin. Another plugin's gettext filter
//       returns null while __() runs, then another plugin fires
//       wp_trigger_error_run with a number as the function name. The
//       request must end, with one report per mismatch.

if ($argc < 2 || $argc > 3 || ($argc === 3 && $argv[2] !== 'debug')) {
    fwrite(STDERR, "usage: core-hooks-wordpress.php <bridge-class> [debug]\n");
    exit(2);
}
$debug = $argc === 3;
if ($debug) {
    // wp-config.php defines WP_DEBUG from WORDPRESS_DEBUG; this definition comes first.
    ini_set('display_errors', '0');
    define('WP_DEBUG', true);
    define('WP_DEBUG_DISPLAY', false);
    define('WP_DEBUG_LOG', false);
}

require '/var/www/html/wp-load.php';

$bridge = $argv[1];
$reports = array();
add_action('doing_it_wrong_run', static function ($function) use (&$reports): void {
    $reports[] = $function;
}, 10, 1);

if ($debug) {
    $notices = 0;
    set_error_handler(static function (int $level) use (&$notices): bool {
        if ($level === E_USER_NOTICE) {
            $notices++;
        }
        return true;
    });
    $null = static function () {
        return null;
    };
    add_filter('gettext', $null, 5);
    $translated = __('Core hooks probe');
    remove_filter('gettext', $null, 5);
    do_action('wp_trigger_error_run', 5, 'Core hooks probe message', E_USER_NOTICE);
    $footer = apply_filters('the_content', '');
    restore_error_handler();
    echo wp_json_encode(
        array('translated' => $translated, 'reports' => $reports, 'footer' => $footer, 'notices' => $notices),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

$registration_of = static function (string $hook, string $method) use ($bridge): array {
    global $wp_filter;
    $priority = has_filter($hook, array($bridge, $method));
    return array(
        'priority' => $priority,
        'acceptedArgs' => $priority === false ? null : ($wp_filter[$hook]->callbacks[$priority][$bridge . '::' . $method]['accepted_args'] ?? null),
    );
};

$insert = static function (string $title): int {
    $id = wp_insert_post(
        array(
            'post_title' => $title,
            'post_content' => 'One two three four five six seven eight nine ten eleven twelve',
            'post_status' => 'publish',
            'comment_status' => 'open',
        ),
        true
    );
    if (is_wp_error($id)) {
        fwrite(STDERR, $id->get_error_message() . "\n");
        exit(1);
    }
    return $id;
};

$first = $insert('Core hooks');
$GLOBALS['post'] = get_post($first);
setup_postdata($GLOBALS['post']);
ob_start();
the_content();
$content = (string) ob_get_clean();
$excerpt = wp_trim_excerpt('', $GLOBALS['post']);
$title = get_the_title($first);
$second = $insert('Second post');

echo wp_json_encode(
    array(
        'registrations' => array(
            'the_content' => $registration_of('the_content', 'addFooter'),
            'save_post' => $registration_of('save_post', 'rememberSave'),
            'excerpt_length' => $registration_of('excerpt_length', 'shorterExcerpt'),
            'comments_open' => $registration_of('comments_open', 'closeComments'),
            'the_title' => $registration_of('the_title', 'markTitle'),
            'gettext' => $registration_of('gettext', 'keepTranslation'),
            'wp_trigger_error_run' => $registration_of('wp_trigger_error_run', 'countError'),
            'add_term_relationship' => $registration_of('add_term_relationship', 'rememberTerm'),
            'added_term_relationship' => $registration_of('added_term_relationship', 'rememberAddedTerm'),
        ),
        'first' => $first,
        'second' => $second,
        'content' => $content,
        'excerpt' => $excerpt,
        'title' => $title,
        'firstOpen' => comments_open($first),
        'secondOpen' => comments_open($second),
        'reports' => $reports,
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
