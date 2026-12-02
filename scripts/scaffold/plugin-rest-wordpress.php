<?php

declare(strict_types=1);

// Observe a generated REST plugin inside WordPress 7.0 through public APIs only.
//
//   users <bridge>    create an author and a subscriber with application passwords
//   routes <bridge>   report the rest_api_init registration and the stored routes
//   removal <bridge>  remove the registration before the REST server starts

if ($argc !== 3 || !in_array($argv[1], array('users', 'routes', 'removal'), true)) {
    fwrite(STDERR, "usage: plugin-rest-wordpress.php users|routes|removal <bridge-class>\n");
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
    foreach (array('author' => 'wordpresshx_author', 'subscriber' => 'wordpresshx_subscriber') as $role => $login) {
        $user_id = wp_insert_user(array(
            'user_login' => $login,
            'user_pass' => wp_generate_password(24),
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

// WordPress fires rest_api_init once, when the REST server is first created,
// so removing the registration first must leave no plugin routes.
$removed = remove_action('rest_api_init', $registration);
echo wp_json_encode(array(
    'removed' => $removed,
    'priorityAfterRemoval' => has_action('rest_api_init', $registration),
    'routes' => array_keys($plugin_routes()),
), JSON_UNESCAPED_SLASHES), "\n";
