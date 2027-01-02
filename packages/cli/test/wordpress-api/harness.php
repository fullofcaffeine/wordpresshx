<?php

declare(strict_types=1);

// Stand-ins for the WordPress functions and class that wordpresshx.api calls,
// for test-wordpress-api.py. Each returns a fixed value per argument,
// including values of the wrong type that a filter, the object cache or
// another plugin could produce, and records its call. The script then runs
// apitest.Driver, compiled by the stock Haxe PHP target (its index.php is the
// first argument), and prints the recorded calls as its last line.
//
// A PHP notice, warning or error fails the run.

set_error_handler(
    static function (int $severity, string $message, string $file, int $line): bool {
        fwrite(STDERR, "PHP diagnostic {$severity}: {$message} at {$file}:{$line}\n");
        exit(3);
    }
);

final class WP_Post
{
    public $ID;
    public $post_type;
    public $post_status;
    public $post_title;
    public $post_name;
    public $post_date;
    public $post_date_gmt;
    public $post_content = '';
    public $post_author = 7;
    public $post_parent = 0;
    public $post_excerpt = '';
    public $post_modified;
    public $post_modified_gmt;
    public $menu_order;
    public $filter = 'raw';

    public function __construct($id, $type, $status, $title, $name, $date_gmt = null, $date = null)
    {
        $this->ID = $id;
        $this->post_type = $type;
        $this->post_status = $status;
        $this->post_title = $title;
        $this->post_name = $name;
        $this->post_date_gmt = $date_gmt;
        $this->post_date = $date;
    }
}

final class WP_Term
{
    public $term_id;
    public $name;
    public $slug;
    public $parent;

    public function __construct($id, $name, $slug, $parent)
    {
        $this->term_id = $id;
        $this->name = $name;
        $this->slug = $slug;
        $this->parent = $parent;
    }
}

final class WP_Error
{
    private $code;

    public function __construct($code = '')
    {
        $this->code = $code;
    }

    public function get_error_code()
    {
        return $this->code;
    }
}

// Properties that other code unset: the title, and the ID.
$GLOBALS['wordpresshx_no_title'] = new WP_Post(22, 'post', 'publish', 'unset title', 'y');
unset($GLOBALS['wordpresshx_no_title']->post_title);
$GLOBALS['wordpresshx_no_id'] = new WP_Post(23, 'post', 'publish', 'unset id', 'u');
unset($GLOBALS['wordpresshx_no_id']->ID);

// What each `new WP_Query` finds, in the order the driver runs its queries:
// the posts, and found_posts as a filter could leave it.
$GLOBALS['wordpresshx_queries'] = array(
    // posts typed: values of every wrong type.
    array(
        array(
            new WP_Post(3, 'post', 'publish', 'Lemon <b>pancakes</b> & "syrup"', 'lemon'),
            // An ID that is a numeric string, not an int.
            new WP_Post('4', 'post', 'publish', 'string id', 's'),
            // IDs outside Haxe's Int, and the largest one inside it.
            new WP_Post(PHP_INT_MAX, 'post', 'publish', 'huge', 'h'),
            new WP_Post(2147483648, 'post', 'publish', 'just too large', 'j'),
            new WP_Post(2147483647, 'post', 'publish', 'largest', 'l'),
            new WP_Post(0, 'post', 'publish', 'zero', 'z'),
            // A title and a slug of the wrong type.
            new WP_Post(5, 'post', 'publish', array('array title'), 42),
            $GLOBALS['wordpresshx_no_title'],
            $GLOBALS['wordpresshx_no_id'],
            // Types and statuses outside PostType and PostStatus.
            new WP_Post(6, 'attachment', 'inherit', 'photo', 'p'),
            new WP_Post(16, 'post', 'trash', 'trashed', 't'),
            new WP_Post(18, 'wphx_book', 'publish', 'book', 'b'),
            new WP_Post(19, null, 'publish', 'no type', 'n'),
            // A draft the user may not read, and a private post they may, for which this list of published posts did not ask.
            new WP_Post(17, 'post', 'draft', 'secret', 'd'),
            new WP_Post(9, 'post', 'private', 'mine', 'm'),
            // Items that are not WP_Post objects.
            (object) array('ID' => 20, 'post_type' => 'post', 'post_status' => 'publish', 'post_title' => 'plain object', 'post_name' => 'x'),
            null,
            'a string',
            21,
        ),
        19,
    ),
    // pages draft.
    array(array(new WP_Post(30, 'page', 'draft', 'page draft', 'pd')), 1),
    // posts private: the private 9 is readable; the draft 17, which a filter could add, is not.
    array(array(new WP_Post(9, 'post', 'private', 'mine', 'm'), new WP_Post(17, 'post', 'draft', 'secret', 'd')), 2),
    // list default: two tasks, a post of another type, an item that is not a post, and a draft the user may
    // not read; a pre_get_posts action made the page size 2.
    array(
        array(
            new WP_Post(56, 'api_test_task', 'publish', 'Fifty-six', 'fifty-six', '2026-12-01 08:00:00', '2026-12-01 02:00:00'),
            new WP_Post(57, 'api_test_task', 'publish', 'Fifty-seven', 'fifty-seven'),
            new WP_Post(60, 'post', 'publish', 'a post', 'p'),
            (object) array('ID' => 62),
            new WP_Post(61, 'api_test_task', 'draft', 'not yours', 'n'),
        ),
        5,
        array('posts_per_page' => 2),
    ),
    // list draft: posts that are not an array, as a posts_results filter could leave them.
    array(false, 0),
    // list past the end: no post on page 3, and WordPress counts none.
    array(array(), 0),
    // The count without the page.
    array(array(), 2),
    // list pinned: a found_posts outside Haxe's Int.
    array(array(new WP_Post(58, 'api_test_task', 'publish', 'Fifty-eight', 'fifty-eight', '2026-12-02 10:00:00', '2026-12-02 04:00:00')), 2147483648),
    // list due: page 2, with posts, is not counted again; a page size that is not an int counts as the one asked for.
    array(array(new WP_Post(59, 'api_test_task', 'publish', 'Fifty-nine', 'fifty-nine', 'garbage', 'garbage')), 11, array('posts_per_page' => '3')),
    // list empty slug: no term filter.
    array(array(), 0),
    // The lists without a total: a task, and a page past the end, which is not counted.
    array(array(new WP_Post(59, 'api_test_task', 'publish', 'Fifty-nine', 'fifty-nine')), 0),
    array(array(), 0),
    // list post: a post, a page, and a private post the user may read, in a list of published posts.
    array(
        array(
            new WP_Post(3, 'post', 'publish', 'Three', 'three'),
            new WP_Post(6, 'page', 'publish', 'Six', 'six'),
            new WP_Post(9, 'post', 'private', 'mine', 'm'),
        ),
        3,
    ),
    // find by the due "Friday": a post without that value, as when a pre_get_posts action drops the condition, a post
    // without any, then the post.
    array(
        array(
            new WP_Post(56, 'api_test_task', 'publish', 'Fifty-six', 'fifty-six'),
            new WP_Post(58, 'api_test_task', 'publish', 'Fifty-eight', 'fifty-eight'),
            new WP_Post(50, 'api_test_task', 'private', 'Fifty', 'fifty'),
        ),
        0,
    ),
    // find by the slug "hidden", for the user, who may not read the draft; a post with another slug.
    array(array(new WP_Post(52, 'api_test_task', 'draft', 'Hidden', 'hidden'), new WP_Post(53, 'api_test_task', 'draft', 'Mine', 'mine')), 0),
    // The same for anyone; first a post of another type and one in the trash.
    array(
        array(
            new WP_Post(51, 'post', 'publish', 'Plain', 'hidden'),
            new WP_Post(55, 'api_test_task', 'trash', 'Trashed', 'hidden'),
            new WP_Post(52, 'api_test_task', 'draft', 'Hidden', 'hidden'),
        ),
        0,
    ),
    // find page by the slug "about".
    array(array(new WP_Post(6, 'page', 'draft', 'About', 'about')), 0),
    // The list of drafts for anyone: page 2 is empty, and nothing counts them.
    array(array(), 0),
    // The list of private posts, with a public one, as when a pre_get_posts action drops the status.
    array(array(new WP_Post(16, 'post', 'publish', 'public', 'p'), new WP_Post(17, 'post', 'private', 'secret', 'd'), new WP_Post(15, 'post', 'trash', 'gone', 'g')), 2),
    // The list with a status that is null when the code runs: published posts.
    array(array(new WP_Post(16, 'post', 'publish', 'public', 'p'), new WP_Post(17, 'post', 'private', 'secret', 'd')), 1),
    // apitest.Parts: the tasks with every part; page 2 of the posts with their authors; the drafts with their images; the tasks below 301.
    array(array(wordpresshx_part(301), wordpresshx_part(302), wordpresshx_part(303)), 0),
    array(array(wordpresshx_part(305), wordpresshx_part(306)), 4),
    array(array(wordpresshx_part(307)), 0),
    array(array(wordpresshx_part(302)), 0),
    // apitest.Lists, one for each query that it runs: the posts, and what WordPress counts of them.
    array(array(wordpresshx_part(303), wordpresshx_part(301)), 0),
    array(array(wordpresshx_part(303), wordpresshx_part(301)), 2),
    array(array(wordpresshx_part(301)), 5),
    array(array(wordpresshx_part(302)), 0),
    array(array(wordpresshx_part(303)), 0),
    array(array(wordpresshx_part(302)), 0),
    array(array(wordpresshx_part(301), wordpresshx_part(302), wordpresshx_part(303)), 3),
    array(array(wordpresshx_part(301), wordpresshx_part(307)), 0),
    array(array(wordpresshx_part(307), wordpresshx_part(301)), 0),
    array(array(wordpresshx_part(301)), 0),
    array(array(), 0),
    array(array(), 4),
    array(array(wordpresshx_part(307), new WP_Post(17, 'api_test_task', 'pending', 'waiting', 'w')), 0),
    // - Queries whose filters another plugin suppressed: one with posts, and one past the last page with its count.
    array(array(wordpresshx_part(301), wordpresshx_part(307)), 9, array('posts_per_page' => 10, 'suppress_filters' => true)),
    array(array(), 0, array('posts_per_page' => 10, 'suppress_filters' => true)),
    array(array(wordpresshx_part(301)), 9, array('posts_per_page' => 1, 'suppress_filters' => true)),
    // - Queries whose status another plugin changed: 301 is published, 307 a draft, 13 a published page.
    array(array(wordpresshx_part(301), wordpresshx_part(307)), 0),
    array(array(wordpresshx_part(301), wordpresshx_part(307)), 0),
    array(array(new WP_Post(13, 'page', 'publish', 'Shown', 's')), 0),
    // apitest.Choices: one list of every loan, then the lists with a filter, whose posts the stand-in does not choose.
    array(array_map('wordpresshx_loan', range(401, 409)), 0),
    array(array(wordpresshx_loan(407)), 0),
    array(array(wordpresshx_loan(401)), 0),
    array(array(wordpresshx_loan(408)), 0),
    array(array(wordpresshx_loan(409)), 0),
);

function wordpresshx_loan($id)
{
    return new WP_Post($id, 'api_test_loan', 'publish', 'Loan ' . $id, 'loan-' . $id);
}

/** The database; a site can have any prefix. */
final class wpdb
{
    public $posts = 'site_posts';
}
$GLOBALS['wpdb'] = new wpdb();

/** The posts of apitest.Parts, with the columns as WordPress gives them: the author as text, the others as numbers. */
function wordpresshx_part($id)
{
    $columns = array(
        // type, status, author, parent, menu_order, excerpt, post_modified_gmt, post_modified
        301 => array('api_test_task', 'publish', '7', 0, 3, 'Own <b>words</b>', '2026-12-20 10:00:00', '2026-12-20 04:00:00'),
        // A user who was deleted; a password; a draft's zeros, for which the site's clock counts.
        302 => array('api_test_task', 'publish', '99', 0, -2, 'locked', '0000-00-00 00:00:00', '2026-12-20 04:00:00'),
        // No author, no excerpt of its own, no date at all.
        303 => array('api_test_task', 'publish', '0', 0, 0, '', '0000-00-00 00:00:00', '0000-00-00 00:00:00'),
        // A page without an excerpt, whose content has a block that shows its own excerpt.
        304 => array('page', 'draft', '8', 12, 1, '', '2026-12-20 10:00:00', ''),
        // Values that no column holds, as a filter can leave them.
        305 => array('post', 'publish', '99999999999', array(1), 2.5, '', 5, null),
        // A name that a filter made a number.
        306 => array('post', 'publish', 8, 0, 0, '', '2026-12-20 10:00:00', ''),
        307 => array('api_test_task', 'draft', '7', 0, 0, '', '2026-12-20 10:00:00', ''),
    );
    list($type, $status, $author, $parent, $order, $excerpt, $modified_gmt, $modified) = $columns[$id];
    $post = new WP_Post($id, $type, $status, 'Part ' . $id, 'part-' . $id);
    $post->post_author = $author;
    $post->post_parent = $parent;
    $post->menu_order = $order;
    $post->post_excerpt = $excerpt;
    $post->post_modified_gmt = $modified_gmt;
    $post->post_modified = $modified;
    return $post;
}

// The featured image of each of them: 90 is a picture, 91 a PDF, 92 an SVG, whose size WordPress does not know.
function get_post_thumbnail_id($post)
{
    return array(301 => 90, 302 => 91, 307 => '92')[$post] ?? false;
}

function wp_get_attachment_image_src($attachment_id, $size)
{
    switch ($attachment_id) {
        case 90:
            return array('https://example.test/jam-' . $size . '.jpg', 300, 200, true);
        case 92:
            return array('https://example.test/drawing.svg', '', null, false);
        default:
            return false;
    }
}

function get_the_post_thumbnail($post, $size)
{
    wordpresshx_record('get_the_post_thumbnail', array($post, $size));
    return '<img ' . $post . ' ' . $size . '>';
}

function _prime_post_caches($ids, $update_term_cache, $update_meta_cache)
{
    wordpresshx_record('_prime_post_caches', array($ids, $update_term_cache, $update_meta_cache));
}

function cache_users($user_ids)
{
    wordpresshx_record('cache_users', array($user_ids));
}

function get_the_author_meta($field, $user_id)
{
    wordpresshx_record('get_the_author_meta', array($field, $user_id));
    return 7 === $user_id ? 'Ada <b>L</b>' : 5;
}

final class WP_Query
{
    public $posts;
    public $found_posts = 0;
    public $query_vars = array();

    public function __construct($args)
    {
        if (array() !== $args) {
            $this->query($args);
        }
    }

    public function query($args)
    {
        wordpresshx_record('WP_Query', array($args));
        $answer = array_shift($GLOBALS['wordpresshx_queries']);
        // A pre_get_posts action can change what was asked.
        $asked = $answer[2] ?? $args;
        // The conditions as the filters of a query that suppresses none leave them, and those of a query inside it.
        foreach (empty($asked['suppress_filters']) ? $GLOBALS['wordpresshx_filters']['posts_where'] ?? array() : array() as $filter) {
            $inner = new WP_Query(array());
            wordpresshx_record('posts_where', array($filter(' AND 1=1', $this), $filter(' AND 2=2', $inner)));
        }
        $this->posts = $answer[0];
        $this->found_posts = $answer[1];
        $this->query_vars = $asked;
        return $this->posts;
    }
}

// The post type and the taxonomy that are not registered yet, as before init.
function post_type_exists($post_type)
{
    wordpresshx_record('post_type_exists', array($post_type));
    return !in_array($post_type, array('api_test_note', 'api_test_linked'), true);
}

function taxonomy_exists($taxonomy)
{
    wordpresshx_record('taxonomy_exists', array($taxonomy));
    return 'api_test_label' !== $taxonomy;
}

// The current user of each call: a user for the four lists of drafts and private posts, then a visitor.
$GLOBALS['wordpresshx_users'] = array(7, 7, 7, 7, 0);

function get_current_user_id()
{
    wordpresshx_record('get_current_user_id', array());
    // Then the user of apitest.PostFields.
    return array_shift($GLOBALS['wordpresshx_users']) ?? 7;
}

// The stored post meta, by "<post id>/<meta key>"; a key that is not here has no row.
$GLOBALS['wordpresshx_meta'] = array(
    '50/_api_test_due' => 'Friday',
    '50/_api_test_done' => '1',
    '50/_api_test_estimate' => '42',
    '50/api_pinned' => '0',
    // Values of other forms, which read as the defaults.
    '53/_api_test_due' => array('a'),
    '53/_api_test_done' => 'yes',
    '53/_api_test_estimate' => '042',
    '53/api_pinned' => 'true',
    // The PHP types that a filter or update_post_meta's own callers can leave.
    '54/_api_test_done' => true,
    '54/_api_test_estimate' => 5,
    '54/api_pinned' => 0,
    '56/_api_test_due' => 'x',
    '56/_api_test_done' => '',
    '56/_api_test_estimate' => '-7',
    '56/api_pinned' => 1,
    '57/_api_test_due' => '',
    '57/_api_test_done' => 1,
    '57/_api_test_estimate' => 2147483648,
    '57/api_pinned' => false,
    // A row whose value is SQL NULL, as an import can leave it.
    '58/_api_test_due' => null,
    '58/_api_test_done' => '0',
    '58/_api_test_estimate' => '2147483647',
    '58/api_pinned' => '',
    '59/_api_test_due' => ' Friday',
    '59/_api_test_done' => 0,
    '59/_api_test_estimate' => '+5',
    '90/_wp_attachment_image_alt' => ' A <i>jar</i> of "jam" ',
    // Words of a closed set, and what other code can leave in its place. 407 has no row.
    '401/_api_test_level' => 'high',
    '402/_api_test_level' => 'High',
    '403/_api_test_level' => 'high ',
    '404/_api_test_level' => array('high'),
    '405/_api_test_level' => '',
    '406/_api_test_level' => 'top',
    '408/_api_test_level' => 'middle',
    '409/_api_test_level' => true,
    '401/_api_test_kind' => 'book',
    '402/_api_test_kind' => 'film',
    // An import can leave a list.
    '92/_wp_attachment_image_alt' => array('x'),
);

function get_metadata_raw($meta_type, $object_id, $meta_key = '', $single = false)
{
    wordpresshx_record('get_metadata_raw', array($meta_type, $object_id, $meta_key, $single));
    if ('_thumbnail_id' === $meta_key) {
        return $GLOBALS['wordpresshx_thumbnails'][$object_id] ?? null;
    }
    return $GLOBALS['wordpresshx_meta'][$object_id . '/' . $meta_key] ?? null;
}

// The meta functions as WordPress 7.0's wp-includes/meta.php runs them: the slashes removed, the
// value sanitized once by each function, a filter that can answer in place of the write, false for a
// value that is stored already, and update_post_meta's call of add_post_meta when there is no row.
$GLOBALS['wordpresshx_filters'] = array();

function add_filter($hook_name, $callback, $priority = 10, $accepted_args = 1)
{
    if (PHP_INT_MAX !== $priority) {
        fwrite(STDERR, "add_filter is not after the filters of other plugins\n");
        exit(3);
    }
    $GLOBALS['wordpresshx_filters'][$hook_name][] = $callback;
    return true;
}

function remove_filter($hook_name, $callback, $priority = 10)
{
    $found = array_search($callback, $GLOBALS['wordpresshx_filters'][$hook_name], true);
    if (false === $found) {
        fwrite(STDERR, "remove_filter has another callback than add_filter\n");
        exit(3);
    }
    unset($GLOBALS['wordpresshx_filters'][$hook_name][$found]);
    return true;
}

function wp_slash($value)
{
    return addslashes($value);
}

function wordpresshx_sanitize_meta($key, $value)
{
    wordpresshx_record('sanitize', array($key, $value));
    switch ($key) {
        case '_api_test_due':
            return trim($value);
        case '_api_test_estimate':
            // The generated callback of an Int gives an int.
            return (int) $value;
        default:
            return $value;
    }
}

function wordpresshx_filter_meta($hook, $post_id, $key, $value)
{
    // The answers of another plugin's filter, which stores nothing. The API's own filter runs after it.
    $answers = array('58/_api_test_estimate' => false, '54/api_pinned' => true, '52/_api_test_estimate' => 0);
    $check = $answers[$post_id . '/' . $key] ?? null;
    foreach ($GLOBALS['wordpresshx_filters'][$hook] as $callback) {
        $check = $callback($check, $post_id, $key, $value);
    }
    return $check;
}

function update_post_meta($post_id, $meta_key, $meta_value)
{
    wordpresshx_record('update_post_meta', array($post_id, $meta_key, $meta_value));
    $value = wordpresshx_sanitize_meta($meta_key, stripslashes($meta_value));
    $check = wordpresshx_filter_meta('update_post_metadata', $post_id, $meta_key, $value);
    if (null !== $check) {
        return (bool) $check;
    }
    $row = $post_id . '/' . $meta_key;
    if (!array_key_exists($row, $GLOBALS['wordpresshx_meta'])) {
        return add_post_meta($post_id, $meta_key, $meta_value);
    }
    if ('58/_api_test_done' === $row) {
        // The database refuses this one.
        return false;
    }
    $changed = $GLOBALS['wordpresshx_meta'][$row] !== (string) $value;
    $GLOBALS['wordpresshx_meta'][$row] = (string) $value;
    return $changed;
}

function add_post_meta($post_id, $meta_key, $meta_value, $unique = false)
{
    wordpresshx_record('add_post_meta', array($post_id, $meta_key, $meta_value, $unique));
    $value = wordpresshx_sanitize_meta($meta_key, stripslashes($meta_value));
    $check = wordpresshx_filter_meta('add_post_metadata', $post_id, $meta_key, $value);
    if (null !== $check) {
        return $check;
    }
    if ('52/api_pinned' === $post_id . '/' . $meta_key) {
        // Another request added the row after this one read the post's meta into its cache.
        $GLOBALS['wordpresshx_meta']['52/api_pinned'] = '1';
        $GLOBALS['wordpresshx_stale'] = true;
        return false;
    }
    $GLOBALS['wordpresshx_meta'][$post_id . '/' . $meta_key] = (string) $value;
    return 901;
}

function metadata_exists($meta_type, $object_id, $meta_key)
{
    wordpresshx_record('metadata_exists', array($meta_type, $object_id, $meta_key));
    return array_key_exists($object_id . '/' . $meta_key, $GLOBALS['wordpresshx_meta']) && !isset($GLOBALS['wordpresshx_stale']);
}

function wp_cache_delete($key, $group = '')
{
    wordpresshx_record('wp_cache_delete', array($key, $group));
    unset($GLOBALS['wordpresshx_stale']);
    return true;
}

function get_edit_post_link(WP_Post $post, $context = 'display')
{
    wordpresshx_record('get_edit_post_link', array($post->ID, $context));
    if (!current_user_can('edit_post', $post->ID)) {
        return null;
    }
    // A filter can read the same link, throw, or return something other than a URL.
    if (54 === $post->ID) {
        throw new RuntimeException('a link filter failed');
    }
    if (57 === $post->ID) {
        return 57;
    }
    static $inside = false;
    if ($inside) {
        throw new RuntimeException('the edit link called itself');
    }
    $inside = true;
    try {
        return 'https://example.test/edit/' . $post->ID . \wphx_internal\ptest\apitest\Contents::edit($post->ID);
    } finally {
        $inside = false;
    }
}

function get_permalink($post = 0)
{
    wordpresshx_record('get_permalink', array($post));
    if (429 < $post && 434 > $post) {
        // The post_type_link filter of a plugin, which apitest.Passed holds; it stops the run that never ends.
        static $depth = 0;
        if (4 < ++$depth) {
            fwrite(STDERR, "get_permalink runs inside itself without end\n");
            exit(3);
        }
        try {
            return \wphx_internal\ptest\apitest\Passed::address('https://example.test/?p=' . $post, wordpresshx_post($post));
        } finally {
            --$depth;
        }
    }
    switch ($post) {
        case 54:
            return false;
        case 56:
            // A post_type_link filter can return anything.
            return 56;
        default:
            return 'https://example.test/?p=' . $post;
    }
}

function get_gmt_from_date($date_string, $format = 'Y-m-d H:i:s')
{
    wordpresshx_record('get_gmt_from_date', array($date_string));
    // The site is six hours behind UTC.
    return '' === $date_string ? '1970-01-01 00:00:00' : gmdate($format, strtotime($date_string . ' UTC') + 6 * 3600);
}

function get_date_from_gmt($date_string, $format = 'Y-m-d H:i:s')
{
    return gmdate($format, strtotime($date_string . ' UTC') - 6 * 3600);
}

function wp_date($format, $timestamp)
{
    return '' === $format ? false : gmdate($format, $timestamp - 6 * 3600);
}

function get_post_field($field, $post, $context)
{
    wordpresshx_record('get_post_field', array($field, $post, $context));
    return (string) ($GLOBALS['wordpresshx_posts'][$post]->{$field} ?? '');
}

function get_the_terms($post, $taxonomy)
{
    wordpresshx_record('get_the_terms', array($post, $taxonomy));
    switch ($post) {
        case 50:
            return array(
                new WP_Term(5, 'Kitchen &amp; bath', 'kitchen', 0),
                new WP_Term(6, 'Sub', 'sub', 5),
                (object) array('term_id' => 9),
                // A term_id that is a numeric string, and a name and a parent of other types.
                new WP_Term('7', 'string id', 's', 0),
                new WP_Term(8, array('n'), 'x', '2'),
            );
        case 54:
            return false;
        case 53:
            return new WP_Error();
        default:
            // A get_the_terms filter can return anything.
            return 'oops';
    }
}

function is_wp_error($thing)
{
    return $thing instanceof WP_Error;
}

$GLOBALS['wordpresshx_calls'] = array();

function wordpresshx_record(string $name, array $arguments): void
{
    $GLOBALS['wordpresshx_calls'][] = array($name, $arguments);
}

function get_post($id)
{
    // As WordPress: 0 is the post of the page that it shows, here one in the trash.
    $id = 0 === $id ? 55 : $id;
    wordpresshx_record('get_post', array($id));
    $post = wordpresshx_post($id);
    if (null !== $post) {
        $post->post_content = 'text \\ of "' . $id . '"';
    }
    return $post;
}

function wordpresshx_post($id)
{
    if (array_key_exists($id, $GLOBALS['wordpresshx_posts'])) {
        // A post that this run wrote.
        $post = $GLOBALS['wordpresshx_posts'][$id];
        return null === $post ? null : clone $post;
    }
    if (300 < $id && 308 > $id) {
        return wordpresshx_part($id);
    }
    switch ($id) {
        case 7:
            return new WP_Post(7, 'post', 'publish', 'Seven', 'seven');
        case 10:
            return new WP_Post(10, 'revision', 'inherit', 'revision', 'r');
        case 11:
            return new WP_Post(11, 'attachment', 'inherit', 'image', 'i');
        case 12:
            return new WP_Post(12, 'wphx_book', 'publish', 'book', 'b');
        case 13:
            return new WP_Post(13, 'post', 'draft', 'draft', 'd');
        case 14:
            return new WP_Post(14, 'post', 'future', 'soon', 's', '2026-12-18 09:30:00');
        case 15:
            return new WP_Post(15, 'post', 'trash', 'gone', 'g');
        case 50:
            return new WP_Post(50, 'api_test_task', 'publish', 'Write <b>docs</b>', 'write-docs', '2026-12-18 09:30:00', '2026-12-18 03:30:00');
        case 51:
            return new WP_Post(51, 'post', 'publish', 'Plain', 'plain');
        case 52:
            return new WP_Post(52, 'api_test_task', 'draft', 'Hidden', 'hidden');
        case 53:
            // A draft without a date of its own: post_date_gmt is zero.
            return new WP_Post(53, 'api_test_task', 'draft', 'Mine', 'mine', '0000-00-00 00:00:00', '2026-12-18 03:30:00');
        case 54:
            return new WP_Post(54, 'api_test_task', 'publish', 'No link', 'no-link');
        case 55:
            return new WP_Post(55, 'api_test_task', 'trash', 'Trashed', 'trashed');
        case 60:
        case 61:
        case 62:
        case 63:
            // 62 is below 61, which is below 60; the user may not read 63.
            $post = new WP_Post($id, 'api_test_task', 63 === $id ? 'private' : 'publish', 'Task ' . $id, 'task-' . $id);
            $post->post_parent = 60 < $id && 63 > $id ? $id - 1 : 0;
            return $post;
        case 80:
        case 81:
        case 82:
            return new WP_Post($id, 'attachment', 'inherit', 'Image ' . $id, 'image-' . $id);
        case 430:
        case 431:
        case 432:
        case 433:
            return new WP_Post($id, 'api_test_task', 'publish', 'Linked ' . $id, 'linked');
        case 426:
            $post = new WP_Post(426, 'api_test_task', 'publish', 'AT&T <b>', 'at-t');
            $post->post_excerpt = 'A & T';
            return $post;
        case 57:
            return new WP_Post(57, 'api_test_task', 'publish', 'Fifty-seven', 'fifty-seven');
        case 58:
            return new WP_Post(58, 'api_test_task', 'publish', 'Fifty-eight', 'fifty-eight');
        default:
            return 70 <= $id && 80 > $id ? new WP_Post($id, 'api_test_task', 'publish', 'One of ten', 'ten') : null;
    }
}

function current_user_can($capability, ...$args)
{
    wordpresshx_record('current_user_can', array_merge(array($capability), $args));
    if (isset($GLOBALS['wordpresshx_may'])) {
        return in_array(implode(':', array_merge(array($capability), $args)), $GLOBALS['wordpresshx_may'], true);
    }
    if ('edit_post' === $capability) {
        return in_array($args[0], array(50, 54, 57, 58), true);
    }
    if ('edit_post_meta' === $capability) {
        return array(57, '_api_test_estimate') !== $args;
    }
    // 15 is trashed: the read rule allows it, but its status is not in PostStatus.
    return 'read_post' === $capability && in_array($args[0] ?? null, array(9, 14, 15, 30, 53), true);
}

function get_option($option, $default = false)
{
    wordpresshx_record('get_option', array($option, $default));
    switch ($option) {
        case 'blogname':
            return 'Harness & <Co>';
        case 'blogdescription':
            // An option_blogdescription filter can return anything.
            return 42;
        case 'date_format':
            return 'F j, Y';
        case 'time_format':
            return 'g:i a';
        default:
            return $default;
    }
}

// The stand-ins for the writes of a post itself, which apitest.PostWrites calls. A post that a write changed is in
// wordpresshx_posts, null when it was deleted.
$GLOBALS['wordpresshx_posts'] = array();
$GLOBALS['wordpresshx_terms'] = array();
$GLOBALS['wordpresshx_next_id'] = 200;
define('EMPTY_TRASH_DAYS', 30);

final class WP_Post_Type
{
    public $cap;

    public function __construct(array $cap)
    {
        $this->cap = (object) $cap;
    }
}

final class WP_Taxonomy
{
    public $cap;

    public function __construct(array $cap)
    {
        $this->cap = (object) $cap;
    }
}

/** A status as text that code outside the type system gave, as decoded JSON can. */
function wordpresshx_status(string $status): string
{
    return $status;
}

/** A post type as text that code outside the type system gave. */
function wordpresshx_type(string $type): string
{
    return $type;
}

/** A post as a hook of WordPress passes it, for apitest.Passed. */
function wordpresshx_passed(string $name): WP_Post
{
    $zeros = '0000-00-00 00:00:00';
    switch ($name) {
        case 'task':
            $post = new WP_Post(420, 'api_test_task', 'publish', 'Fix <script>x</script> &amp; "go"', 'fix', '2026-12-01 08:00:00', '2026-12-01 02:00:00');
            $post->post_content = '<!-- wp:html --><script>x</script><!-- /wp:html -->';
            $post->post_excerpt = 'It\'s <b>short</b>';
            $post->post_modified_gmt = '2026-12-02 08:00:00';
            // A WP_Post holds the author as text.
            $post->post_author = '8';
            $post->post_parent = 419;
            $post->menu_order = 3;
            $GLOBALS['wordpresshx_meta']['420/_api_test_due'] = 'Friday';
            return $post;
        case 'draft':
            return new WP_Post(421, 'api_test_task', 'draft', 'Mine', '', $zeros, '2026-12-01 02:00:00');
        case 'trash':
            return new WP_Post(422, 'api_test_task', 'trash', 'Gone', 'gone__trashed');
        case 'new':
            return new WP_Post(423, 'api_test_task', 'auto-draft', 'Auto Draft', '', $zeros, '2026-12-01 02:00:00');
        case 'edited':
        case 'sample':
        case 'removed':
            // As get_post() with the filter 'edit' for the classic edit screen; 'sample' marks a post whose slug is a proposal.
            $post = new WP_Post('removed' === $name ? 427 : 426, 'api_test_task', 'publish', 'AT&amp;T &lt;b&gt;', 'proposal');
            $post->post_content = '&lt;p&gt;AT&amp;T&lt;/p&gt;';
            $post->post_excerpt = 'A &amp; T';
            $post->filter = 'sample' === $name ? 'sample' : 'edit';
            return $post;
        case 'page':
            return new WP_Post(424, 'page', 'private', 'About', 'about');
        default:
            // Columns that other code gave values of other types, or removed.
            $post = new WP_Post('425', null, array('publish'), 42, 7);
            $post->post_author = '2147483648';
            $post->menu_order = 1.5;
            unset($post->post_content);
            return $post;
    }
}

/** What the next query of apitest.HiddenReads finds: tasks of wordpresshx_part. */
function wordpresshx_found(string $ids): void
{
    $posts = array_map(static fn ($id) => wordpresshx_part((int) $id), explode(' ', $ids));
    $GLOBALS['wordpresshx_queries'] = array(array($posts, count($posts)));
}

/** Who asks from here on in apitest.Lists: the user, 0 for a visitor, and what current_user_can allows. */
function wordpresshx_as(int $user, string $allowed): void
{
    $GLOBALS['wordpresshx_users'] = 7 === $user ? array() : array_fill(0, 20, $user);
    $GLOBALS['wordpresshx_may'] = explode(' ', $allowed);
}

function wordpresshx_may(string $allowed): void
{
    $GLOBALS['wordpresshx_first_seen'] = $GLOBALS['wordpresshx_first_seen'] ?? count($GLOBALS['wordpresshx_calls']);
    $GLOBALS['wordpresshx_may'] = explode(' ', $allowed);
    $GLOBALS['wordpresshx_seen'] = count($GLOBALS['wordpresshx_calls']);
}

/** Another plugin, or the clock, gave the post this status and these dates. */
function wordpresshx_dated(int $id, string $status, string $date, string $date_gmt): void
{
    $GLOBALS['wordpresshx_posts'][$id]->post_status = $status;
    $GLOBALS['wordpresshx_posts'][$id]->post_date = $date;
    $GLOBALS['wordpresshx_posts'][$id]->post_date_gmt = $date_gmt;
}

/** The calls since the last answer that check or change something, one per line, without the reads. */
function wordpresshx_since(): string
{
    $lines = '';
    foreach (array_slice($GLOBALS['wordpresshx_calls'], $GLOBALS['wordpresshx_seen']) as list($name, $arguments)) {
        if (1 === preg_match('/^(current_user_can|user_can|wp_|update_post_meta|add_post_meta|set_post_thumbnail|delete_post_thumbnail)/', $name)) {
            $lines .= "\n  " . $name . ' ' . json_encode($arguments, JSON_UNESCAPED_SLASHES);
        }
    }
    $GLOBALS['wordpresshx_seen'] = count($GLOBALS['wordpresshx_calls']);
    return $lines;
}

/** 0 for the first post that is read, as in a plugins_loaded callback, then 1. */
function did_action($hook_name)
{
    static $calls = 0;
    if ('setup_theme' !== $hook_name) {
        fwrite(STDERR, "did_action of another action\n");
        exit(3);
    }
    return min(1, $calls++);
}

function sanitize_key($key)
{
    return is_scalar($key) ? preg_replace('/[^a-z0-9_\\-]/', '', strtolower($key)) : '';
}

function sanitize_title($title)
{
    wordpresshx_record('sanitize_title', array($title));
    return str_replace(' ', '-', strtolower(trim($title)));
}

function sanitize_meta($meta_key, $meta_value, $object_type, $object_subtype)
{
    $owner = in_array($meta_key, array('_api_test_level', '_api_test_kind'), true) ? 'api_test_loan' : 'api_test_task';
    if ('post' !== $object_type || $owner !== $object_subtype) {
        fwrite(STDERR, "sanitize_meta of another post type\n");
        exit(3);
    }
    return wordpresshx_sanitize_meta($meta_key, $meta_value);
}

function post_password_required($post)
{
    wordpresshx_record('post_password_required', array($post));
    return 57 === $post || 302 === $post;
}

/** Tasks have no page of their own; the posts and pages of WordPress do. */
function is_post_type_viewable($post_type)
{
    wordpresshx_record('is_post_type_viewable', array($post_type));
    return 'api_test_task' !== $post_type;
}

function setup_postdata($post)
{
    wordpresshx_record('setup_postdata', array($post->ID));
    return true;
}

/** the_content: a block in the content of 50 renders 50 again, and 7, whose content it shows. */
/** What the callbacks of other plugins make of the plugin's own filters (apitest.Fires): the value itself, unless the case names another. */
function wordpresshx_heard(string $hook_name, $value)
{
    if ('throws' === $value) {
        throw new RuntimeException('a callback failed');
    }
    $answers = array(
        'api_test_caption' => array(
            'html' => '<b>html</b>',
            'null' => null,
            'int' => 5,
            'array' => array('x'),
            'object' => new stdClass(),
            'report throws' => false,
        ),
        // 1 stays as it is.
        'api_test_limit' => array(
            2 => 20,
            3 => '-30',
            4 => '040',
            5 => ' 5',
            6 => 2147483647,
            7 => 2147483648,
            8 => '-2147483649',
            9 => 9.0,
            10 => true,
            11 => null,
            12 => '99999999999999999999',
        ),
        'api_test_visibility' => array(1 => false, 0 => 0),
    );
    $key = is_bool($value) ? (int) $value : $value;
    return array_key_exists($key, $answers[$hook_name]) ? $answers[$hook_name][$key] : $value;
}

function do_action($hook_name, ...$arguments)
{
    wordpresshx_record('do_action', array($hook_name, ...$arguments));
}

function _doing_it_wrong($function_name, $message, $version)
{
    wordpresshx_record('_doing_it_wrong', array($function_name, $message, $version));
    if (false !== strpos($message, 'boolean, not a string')) {
        throw new RuntimeException('an error handler threw');
    }
    if (false !== strpos($message, 'NULL, not a string')) {
        // Another plugin listens to the report, and leads back to the filter.
        wordpresshx_record('inside', array(\wphx_internal\ptest\apitest\Fires::inside()));
    }
}

function apply_filters($hook_name, $value, ...$arguments)
{
    if (0 === strpos($hook_name, 'api_test_')) {
        wordpresshx_record('apply_filters', array($hook_name, $value, ...$arguments));
        return wordpresshx_heard($hook_name, $value);
    }
    wordpresshx_record('apply_filters', array($hook_name, $value, $GLOBALS['post']->ID));
    if ('get_the_excerpt' === $hook_name) {
        // WordPress makes an excerpt of the content for a post without one. A block in the content of 304 shows its excerpt.
        return '' === $value ? 'words of ' . $GLOBALS['post']->ID . (304 === $GLOBALS['post']->ID ? ' [' . apitest_nested_part(304) . ']' : '') : $value;
    }
    if (50 === $GLOBALS['post']->ID) {
        return $value . '[' . apitest_nested(50) . '|' . apitest_nested(7) . '|' . $GLOBALS['post']->ID . ']';
    }
    if (54 === $GLOBALS['post']->ID) {
        throw new RuntimeException('a block failed');
    }
    if (70 <= $GLOBALS['post']->ID && 80 > $GLOBALS['post']->ID) {
        // Each of ten posts shows all ten. Without the limit, that is almost a million renderings.
        if (++$GLOBALS['wordpresshx_renderings'] > 1000) {
            fwrite(STDERR, "posts that show each other were rendered more than 1000 times\n");
            exit(3);
        }
        return implode(' ', array_map(static fn(int $id): string => 'null' === apitest_nested($id) ? '-' : (string) $id, range(70, 79)));
    }
    // A filter can return anything.
    return 53 === $GLOBALS['post']->ID ? 5 : '<p>' . $value . '</p>';
}

$GLOBALS['wordpresshx_renderings'] = 0;

function wordpresshx_renderings(): int
{
    return $GLOBALS['wordpresshx_renderings'];
}

function get_post_type_object($post_type)
{
    // A post type with capability names of its own.
    return 'api_test_task' === $post_type
        ? new WP_Post_Type(array('create_posts' => 'create_tasks', 'edit_posts' => 'edit_tasks', 'publish_posts' => 'publish_tasks', 'edit_published_posts' => 'publish_done_tasks', 'edit_others_posts' => 'edit_others_tasks', 'edit_private_posts' => 'edit_private_tasks', 'read_private_posts' => 'read_private_tasks'))
        : null;
}

function get_taxonomy($taxonomy)
{
    return 'api_test_topic' === $taxonomy ? new WP_Taxonomy(array('assign_terms' => 'assign_topics')) : false;
}

function is_object_in_taxonomy($object_type, $taxonomy)
{
    return 'api_test_topic' === $taxonomy;
}

function get_term_by($field, $value, $taxonomy)
{
    $ids = array('kitchen' => 5, 'sub' => 6, 'lost' => 9);
    return isset($ids[$value]) ? new WP_Term($ids[$value], $value, $value, 0) : false;
}

function wp_set_object_terms($object_id, $terms, $taxonomy)
{
    wordpresshx_record('wp_set_object_terms', array($object_id, $terms, $taxonomy));
    // The database does not add the row of term 9, which WordPress does not report.
    $GLOBALS['wordpresshx_terms'][$object_id] = array_diff($terms, array(9));
    return $terms;
}

function is_object_in_term($object_id, $taxonomy, $term)
{
    return in_array($term, $GLOBALS['wordpresshx_terms'][$object_id] ?? array(), true);
}

function wordpresshx_save(int $id, array $postarr)
{
    $errors = array(
        'refused by the database' => 'db_insert_error',
        'refused by a plugin' => 'My Plugin: <script>no</script>',
        'refused by nobody' => '',
        // WordPress's own answer for a post without a title, content and excerpt.
        'empty' => 'empty_content',
    );
    if (isset($errors[$postarr['post_title'] ?? ''])) {
        return new WP_Error($errors[$postarr['post_title']]);
    }
    $post = get_post($id) ?? new WP_Post($id, $postarr['post_type'], 'draft', '', '');
    foreach (array('post_title', 'post_name', 'post_status') as $field) {
        // Another plugin's filter lets no post wait for review.
        if (isset($postarr[$field]) && 'pending' !== $postarr[$field]) {
            $post->{$field} = stripslashes($postarr[$field]);
        }
    }
    foreach (array('post_author', 'post_parent', 'post_date', 'post_date_gmt') as $field) {
        $post->{$field} = $postarr[$field] ?? $post->{$field};
    }
    // As wp_insert_post does for a status that needs a date.
    if ('0000-00-00 00:00:00' === $post->post_date_gmt && !in_array($post->post_status, array('draft', 'pending'), true)) {
        $post->post_date_gmt = get_gmt_from_date($post->post_date);
    }
    if ('trashed by a plugin' === $post->post_title) {
        $post->post_status = 'trash';
    }
    $GLOBALS['wordpresshx_posts'][$id] = $post;
    return $id;
}

function wp_insert_post($postarr, $wp_error = false, $fire_after_hooks = true)
{
    wordpresshx_record('wp_insert_post', array($postarr, $wp_error, $fire_after_hooks));
    return wordpresshx_save($GLOBALS['wordpresshx_next_id']++, $postarr);
}

function wp_update_post($postarr, $wp_error = false, $fire_after_hooks = true)
{
    wordpresshx_record('wp_update_post', array($postarr, $wp_error, $fire_after_hooks));
    return wordpresshx_save($postarr['ID'], $postarr);
}

function wp_after_insert_post($post, $update, $post_before)
{
    wordpresshx_record('wp_after_insert_post', array($post, $update, null === $post_before ? null : $post_before->post_title));
}

function wp_trash_post($post_id)
{
    wordpresshx_record('wp_trash_post', array($post_id));
    if (58 !== $post_id) {
        $post = get_post($post_id);
        $post->post_status = 'trash';
        $GLOBALS['wordpresshx_posts'][$post_id] = $post;
    }
    // A filter kept 58, and answers as if it had moved it.
    return get_post($post_id);
}

function wp_untrash_post($post_id)
{
    wordpresshx_record('wp_untrash_post', array($post_id));
    $post = get_post($post_id);
    $post->post_status = 'draft';
    $GLOBALS['wordpresshx_posts'][$post_id] = $post;
    return $post;
}

function is_post_type_hierarchical($post_type)
{
    return 'api_test_task' === $post_type;
}

function post_type_supports($post_type, $feature)
{
    return 'thumbnail' === $feature;
}

function get_post_ancestors($post)
{
    $above = array();
    while (0 !== $post = get_post($post)->post_parent) {
        $above[] = $post;
    }
    return $above;
}

function get_userdata($user_id)
{
    if (99 === $user_id) {
        // WordPress asks the database each time for a user who was deleted.
        wordpresshx_record('get_userdata', array($user_id));
    }
    return in_array($user_id, array(7, 8, 9), true) ? new stdClass() : false;
}

function user_can($user, $capability)
{
    wordpresshx_record('user_can', array($user, $capability));
    return 8 === $user && 'edit_tasks' === $capability;
}

function wp_get_attachment_image($attachment_id, $size)
{
    // 81 is a PDF.
    return 81 === $attachment_id ? '' : '<img>';
}

function set_post_thumbnail($post, $thumbnail_id)
{
    wordpresshx_record('set_post_thumbnail', array($post, $thumbnail_id));
    $GLOBALS['wordpresshx_thumbnails'][$post] = (string) $thumbnail_id;
    return true;
}

function delete_post_thumbnail($post)
{
    wordpresshx_record('delete_post_thumbnail', array($post));
    unset($GLOBALS['wordpresshx_thumbnails'][$post]);
    return false;
}

function wp_delete_post($post_id, $force_delete)
{
    wordpresshx_record('wp_delete_post', array($post_id, $force_delete));
    $post = get_post($post_id);
    if (58 !== $post_id) {
        $GLOBALS['wordpresshx_posts'][$post_id] = null;
    }
    return $post;
}

function apitest_nested_part(int $id): string
{
    return \wphx_internal\ptest\apitest\Parts::nested($id);
}

function apitest_nested(int $id): string
{
    return \wphx_internal\ptest\apitest\Contents::nested($id);
}

require $argv[1];
// Those of apitest.PostWrites are in what it prints.
echo json_encode(array_slice($GLOBALS['wordpresshx_calls'], 0, $GLOBALS['wordpresshx_first_seen']), JSON_UNESCAPED_SLASHES), "\n";
