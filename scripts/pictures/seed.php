<?php

declare(strict_types=1);

// The content of the site in the README's pictures, a small food blog:
//
//   content               serve the site as http://localhost, set its title and
//                         its writer's name, and write its posts and pages
//   layout plain|group    the published post, with its recipe card alone or
//                         inside WordPress's own Group block with a border
//   menu                  give the active classic theme a menu

$_SERVER['HTTP_HOST'] = 'localhost';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'localhost';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
kses_remove_filters();

function picture_insert(array $fields): int
{
    $id = wp_insert_post(wp_slash($fields + array('post_author' => 1, 'post_status' => 'publish', 'comment_status' => 'closed', 'ping_status' => 'closed')), true);
    if (is_wp_error($id)) {
        fwrite(STDERR, $id->get_error_message() . "\n");
        exit(1);
    }
    return $id;
}

function picture_paragraph(string $text): string
{
    return "<!-- wp:paragraph -->\n<p>" . $text . "</p>\n<!-- /wp:paragraph -->\n\n";
}

function picture_list(string $title, array $items, bool $ordered = false): string
{
    $tag = $ordered ? 'ol' : 'ul';
    $html = "<!-- wp:heading -->\n<h2 class=\"wp-block-heading\">" . $title . "</h2>\n<!-- /wp:heading -->\n\n"
        . '<!-- wp:list ' . ($ordered ? '{"ordered":true} ' : '') . "-->\n<" . $tag . ' class="wp-block-list">';
    foreach ($items as $item) {
        $html .= "<!-- wp:list-item -->\n<li>" . $item . "</li>\n<!-- /wp:list-item -->";
    }
    return $html . '</' . $tag . ">\n<!-- /wp:list -->\n\n";
}

function picture_post(string $middle): string
{
    return picture_paragraph('Ricotta keeps these pancakes soft, and lemon zest keeps them bright. The batter can wait in the fridge while the coffee brews.')
        . $middle
        . picture_list('Ingredients', array('250 g ricotta', '3 eggs, separated', '120 ml milk', '100 g flour', '1 teaspoon baking powder', 'The zest and juice of one lemon'))
        . picture_list('Method', array('Mix the ricotta, egg yolks, milk, zest and juice.', 'Stir in the flour and the baking powder.', 'Whip the egg whites and fold them in.', 'Fry on a medium heat, two minutes on each side.'), true);
}

const PICTURE_CARD = '<!-- wp:recipe-cards/recipe {"dish":"Lemon ricotta pancakes","minutes":35,"vegetarian":true} /-->' . "\n\n";
const PICTURE_TITLE = 'A slow Sunday breakfast';

$mode = $argv[1] ?? '';
if ('content' === $mode) {
    foreach (array('home' => 'http://localhost', 'siteurl' => 'http://localhost', 'blogname' => 'The Lemon Table', 'blogdescription' => 'Simple cooking for busy people', 'show_avatars' => 0, 'admin_email_lifespan' => time() + YEAR_IN_SECONDS) as $name => $value) {
        update_option($name, $value);
    }
    // No request to WordPress.org from this site: no update notice and no remote pattern in a picture.
    wp_mkdir_p(WPMU_PLUGIN_DIR);
    file_put_contents(
        WPMU_PLUGIN_DIR . '/pictures-offline.php',
        <<<'PHP'
<?php
foreach (array('update_core', 'update_plugins', 'update_themes') as $name) {
    add_filter('pre_site_transient_' . $name, static fn() => (object) array('last_checked' => time(), 'version_checked' => wp_get_wp_version(), 'updates' => array(), 'response' => array(), 'translations' => array(), 'checked' => array()));
}
add_filter('should_load_remote_block_patterns', '__return_false');
PHP
    );
    wp_update_user(array('ID' => 1, 'display_name' => 'Maya', 'nickname' => 'Maya', 'first_name' => 'Maya'));
    update_user_meta(1, $GLOBALS['wpdb']->get_blog_prefix() . 'persisted_preferences', array('core/edit-post' => array('welcomeGuide' => false), 'core' => array('enableChoosePatternModal' => false, 'fixedToolbar' => true), '_modified' => gmdate('c')));
    foreach (get_posts(array('post_type' => array('post', 'page'), 'post_status' => 'any', 'numberposts' => -1, 'fields' => 'ids')) as $old) {
        wp_delete_post($old, true);
    }
    foreach (array('Recipes', 'About') as $order => $page) {
        picture_insert(array('post_type' => 'page', 'post_title' => $page, 'menu_order' => $order, 'post_content' => picture_paragraph('Simple cooking for busy people, from a small kitchen with a big table.')));
    }
    $term = wp_insert_term('Breakfast', 'category');
    $breakfast = is_wp_error($term) ? 1 : (int) $term['term_id'];
    foreach (array(
        array('Bread that waits for you', '2026-11-21 08:00:00', 'Mix the dough at night, leave it in the fridge, and bake it when you want it.'),
        array('Roast tomato soup for two', '2026-11-28 08:00:00', 'One tray, one pot and forty minutes, most of them without you.'),
        array('What to cook in December', '2026-12-05 08:00:00', 'Squash, leeks, pears and the first good oranges.'),
    ) as $post) {
        picture_insert(array('post_title' => $post[0], 'post_date' => $post[1], 'post_content' => picture_paragraph($post[2])));
    }
    $post = picture_insert(array('post_title' => PICTURE_TITLE, 'post_date' => '2026-12-13 08:00:00', 'post_category' => array($breakfast), 'post_content' => picture_post(PICTURE_CARD)));
    $draft = picture_insert(array('post_title' => PICTURE_TITLE, 'post_status' => 'draft', 'post_category' => array($breakfast), 'post_content' => picture_post("<!-- wp:paragraph -->\n<p></p>\n<!-- /wp:paragraph -->\n\n")));
    echo wp_json_encode(array('post' => $post, 'draft' => $draft)), "\n";
    exit(0);
}

if ('layout' === $mode) {
    $group = '<!-- wp:group {"style":{"spacing":{"padding":{"top":"var:preset|spacing|40","right":"var:preset|spacing|40","bottom":"var:preset|spacing|40","left":"var:preset|spacing|40"}},"border":{"width":"1px","radius":"8px"}},"borderColor":"accent-6","layout":{"type":"constrained"}} -->' . "\n"
        . '<div class="wp-block-group has-border-color has-accent-6-border-color" style="border-width:1px;border-radius:8px;padding-top:var(--wp--preset--spacing--40);padding-right:var(--wp--preset--spacing--40);padding-bottom:var(--wp--preset--spacing--40);padding-left:var(--wp--preset--spacing--40)">'
        . trim(PICTURE_CARD) . "</div>\n<!-- /wp:group -->\n\n";
    $posts = get_posts(array('title' => PICTURE_TITLE, 'post_status' => 'publish'));
    $id = wp_update_post(wp_slash(array('ID' => $posts[0]->ID, 'post_content' => picture_post('group' === $argv[2] ? $group : PICTURE_CARD))));
    echo wp_json_encode(array('post' => $id)), "\n";
    exit(0);
}

if ('menu' === $mode) {
    require_once ABSPATH . 'wp-admin/includes/nav-menu.php';
    $menu = wp_create_nav_menu('Main');
    wp_update_nav_menu_item($menu, 0, array('menu-item-title' => 'Home', 'menu-item-url' => home_url('/'), 'menu-item-status' => 'publish'));
    foreach (get_pages(array('sort_column' => 'menu_order')) as $page) {
        wp_update_nav_menu_item($menu, 0, array('menu-item-object-id' => $page->ID, 'menu-item-object' => 'page', 'menu-item-type' => 'post_type', 'menu-item-status' => 'publish'));
    }
    set_theme_mod('nav_menu_locations', array('primary' => $menu));
    echo wp_json_encode(array('menu' => $menu)), "\n";
    exit(0);
}

fwrite(STDERR, "usage: seed.php content | layout plain|group | menu\n");
exit(2);
