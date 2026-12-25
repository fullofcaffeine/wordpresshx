<?php

declare(strict_types=1);

// Observe a generated REST plugin inside WordPress 7.0 through public APIs only.
//
//   users <bridge>    create an administrator, an author and a subscriber with application passwords
//                     and the password each logs in with at wp-login.php
//   routes <bridge>   report the rest_api_init registration and the stored routes
//   removal <bridge>  remove the registration before the REST server starts
//   hooks <bridge>    fire the plugin's declared filter and action the way other
//                     code does, with matching and with wrongly typed arguments;
//                     its Haxe callbacks fire hooks of the plugin in turn, to
//                     which plugin-rest-listener.php listens in the last steps
//   abilities <bridge> <cases>
//                     report the plugin's abilities, and call them as PHP code
//                     of another plugin does: <cases> is a JSON list of
//                     {user, ability, input}

if ($argc !== (($argv[1] ?? '') === 'abilities' ? 4 : 3) || !in_array($argv[1], array('users', 'routes', 'removal', 'hooks', 'abilities'), true)) {
    fwrite(STDERR, "usage: plugin-rest-wordpress.php users|routes|removal|hooks <bridge-class>, or abilities <bridge-class> <cases>\n");
    exit(2);
}

require '/var/www/html/wp-load.php';

$mode = $argv[1];
$bridge = $argv[2];
$registration = array($bridge, 'registerRestRoutes');
$prefix = '/typed-rest/v1/';

$plugin_routes = static function () use ($prefix): array {
    $routes = array();
    foreach (rest_get_server()->get_routes() as $route => $handlers) {
        if (strpos($route, $prefix) !== 0) {
            continue;
        }
        $routes[$route] = array();
        foreach ($handlers as $handler) {
            $routes[$route][] = array(
                'methods' => $handler['methods'],
                'callback' => $handler['callback'],
                'permission_callback' => $handler['permission_callback'] ?? null,
                'args' => $handler['args'],
            );
        }
    }
    return $routes;
};

if ($mode === 'users') {
    $credentials = array();
    foreach (array('administrator' => 'wordpresshx_administrator', 'author' => 'wordpresshx_author', 'subscriber' => 'wordpresshx_subscriber') as $role => $login) {
        $login_password = wp_generate_password(24, false);
        $user_id = wp_insert_user(array(
            'user_login' => $login,
            'user_pass' => $login_password,
            'user_email' => $login . '@example.invalid',
            'role' => $role,
        ));
        if (is_wp_error($user_id)) {
            fwrite(STDERR, $user_id->get_error_message() . "\n");
            exit(1);
        }
        $created = WP_Application_Passwords::create_new_application_password($user_id, array('name' => 'wordpresshx-rest-lane'));
        if (is_wp_error($created)) {
            fwrite(STDERR, $created->get_error_message() . "\n");
            exit(1);
        }
        $credentials[$role] = array(
            'login' => $login,
            'password' => $created[0],
            'loginPassword' => $login_password,
            'canEditPosts' => user_can($user_id, 'edit_posts'),
        );
    }
    echo wp_json_encode($credentials, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'routes') {
    global $wp_filter;
    $key = $bridge . '::registerRestRoutes';
    echo wp_json_encode(array(
        'registration' => array(
            'priority' => has_action('rest_api_init', $registration),
            'acceptedArgs' => $wp_filter['rest_api_init']->callbacks[10][$key]['accepted_args'] ?? null,
        ),
        'routes' => $plugin_routes(),
        'wordpressVersion' => get_bloginfo('version'),
    ), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'hooks') {
    global $wp_filter;
    $registration_of = static function (string $hook, string $method) use ($bridge, &$wp_filter): array {
        $priority = has_filter($hook, array($bridge, $method));
        return array(
            'priority' => $priority,
            'acceptedArgs' => $priority === false ? null : ($wp_filter[$hook]->callbacks[$priority][$bridge . '::' . $method]['accepted_args'] ?? null),
        );
    };
    $wrong = array();
    add_action('doing_it_wrong_run', static function ($function, $message, $version) use (&$wrong): void {
        $wrong[] = array('function' => $function, 'message' => $message, 'version' => $version);
    }, 10, 3);
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    $plugin_errors = array();
    $nested = array();
    set_error_handler(static function (int $level, string $message, string $file) use (&$plugin_errors): bool {
        if (strpos($file, '/wp-content/plugins/') !== false) {
            $plugin_errors[] = $message;
        }
        return false;
    });
    // Each step is what another plugin or a theme would write. A step that
    // throws is reported instead of ending the request.
    $steps = array(
        'titleBeforeSaves' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', 7),
        'saveSeven' => static fn () => do_action('typed_rest_todo_saved', 7, true),
        'saveEight' => static fn () => do_action('typed_rest_todo_saved', 8, false),
        'titleAfterSaves' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', 7),
        'titleWithTextId' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', '7'),
        'titleWithPaddedTextId' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', '07'),
        'titleWithoutId' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7'),
        // Another plugin's doing_it_wrong_run listener fires the filter with a
        // wrong value while the adapter reports one.
        'titleReportedInsideReport' => static function () use (&$nested) {
            $listener = static function () use (&$nested): void {
                $nested[] = apply_filters('typed_rest_todo_title', 'Inside', 'x');
            };
            add_action('doing_it_wrong_run', $listener, 20, 0);
            try {
                return apply_filters('typed_rest_todo_title', 'Todo 7', 'y');
            } finally {
                remove_action('doing_it_wrong_run', $listener, 20);
            }
        },
        'saveTextId' => static fn () => do_action('typed_rest_todo_saved', '9', true),
        'savePaddedTextId' => static fn () => do_action('typed_rest_todo_saved', '09', true),
        'saveWideId' => static fn () => do_action('typed_rest_todo_saved', 4294967301, true),
        'titleAfterWrongSaves' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', 7),
        // So far nothing listened to the hooks that the Haxe callbacks fire. Now another plugin does.
        'listen' => static function (): void {
            require '/opt/wordpresshx/plugin-rest-listener.php';
        },
        'heardTitle' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', 7),
        'heardTitleArray' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 8', 8),
        'heardTitleNothing' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 9', 9),
        'heardTitleThrows' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 10', 10),
        'heardSaveText' => static fn () => do_action('typed_rest_todo_saved', 7, true),
        'heardSaveWord' => static fn () => do_action('typed_rest_todo_saved', 8, true),
        'heardSaveWide' => static fn () => do_action('typed_rest_todo_saved', 9, true),
        'heardTitleAfterSaves' => static fn () => apply_filters('typed_rest_todo_title', 'Todo 7', 7),
    );
    $results = array();
    foreach ($steps as $name => $step) {
        $wrong = array();
        try {
            $results[$name] = array('value' => $step(), 'doingItWrong' => $wrong);
        } catch (\Throwable $error) {
            $results[$name] = array('error' => get_class($error) . ': ' . $error->getMessage());
        }
    }
    restore_error_handler();
    echo wp_json_encode(array(
        'registrations' => array(
            'typed_rest_todo_title' => $registration_of('typed_rest_todo_title', 'titleWithSaves'),
            'typed_rest_todo_saved' => $registration_of('typed_rest_todo_saved', 'countSave'),
        ),
        'steps' => $results,
        'nested' => $nested,
        'heard' => $GLOBALS['typed_rest_heard'],
        'pluginErrors' => $plugin_errors,
    ), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'abilities') {
    $wrong = array();
    add_action('doing_it_wrong_run', static function ($function, $message) use (&$wrong): void {
        $wrong[] = array('function' => $function, 'message' => $message);
    }, 10, 2);
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    $abilities = array();
    foreach (wp_get_abilities() as $name => $ability) {
        if (strpos($name, 'typed-rest/') !== 0) {
            continue;
        }
        $abilities[$name] = array(
            'category' => $ability->get_category(),
            'showInRest' => $ability->get_meta_item('show_in_rest'),
            'annotations' => $ability->get_meta_item('annotations'),
            'mcp' => $ability->get_meta_item('mcp'),
        );
    }
    $results = array();
    foreach (json_decode($argv[3], true) as $case) {
        $user = $case['user'] === null ? null : get_user_by('login', 'wordpresshx_' . $case['user']);
        wp_set_current_user($user === null ? 0 : $user->ID);
        $value = wp_get_ability($case['ability'])->execute($case['input']);
        $results[] = is_wp_error($value)
            ? array('error' => $value->get_error_code(), 'status' => $value->get_error_data()['status'] ?? null)
            : array('value' => $value);
    }
    $category = wp_get_ability_category('typed-rest');
    echo wp_json_encode(array(
        'category' => array('label' => $category->get_label(), 'described' => $category->get_description() !== ''),
        'abilities' => $abilities,
        'doingItWrong' => $wrong,
        'results' => $results,
    ), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

// WordPress fires rest_api_init once, when the REST server is first created,
// so removing the registration first must leave no plugin routes.
$removed = remove_action('rest_api_init', $registration);
echo wp_json_encode(array(
    'removed' => $removed,
    'priorityAfterRemoval' => has_action('rest_api_init', $registration),
    'routes' => array_keys($plugin_routes()),
), JSON_UNESCAPED_SLASHES), "\n";
