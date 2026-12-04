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

    public function __construct($id, $type, $status, $title, $name)
    {
        $this->ID = $id;
        $this->post_type = $type;
        $this->post_status = $status;
        $this->post_title = $title;
        $this->post_name = $name;
    }
}

$GLOBALS['wordpresshx_calls'] = array();

function wordpresshx_record(string $name, array $arguments): void
{
    $GLOBALS['wordpresshx_calls'][] = array($name, $arguments);
}

function get_posts($args)
{
    wordpresshx_record('get_posts', array($args));
    switch ($args['numberposts'] . '/' . $args['post_status']) {
        case '5/publish':
            // Properties that other code unset: the title, and the ID.
            $no_title = new WP_Post(22, 'post', 'publish', 'unset title', 'y');
            unset($no_title->post_title);
            $no_id = new WP_Post(23, 'post', 'publish', 'unset id', 'u');
            unset($no_id->ID);
            return array(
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
                $no_title,
                $no_id,
                // Types and statuses outside PostType and PostStatus.
                new WP_Post(6, 'attachment', 'inherit', 'photo', 'p'),
                new WP_Post(16, 'post', 'trash', 'trashed', 't'),
                new WP_Post(18, 'wphx_book', 'publish', 'book', 'b'),
                new WP_Post(19, null, 'publish', 'no type', 'n'),
                // A draft the user may not read, and a private post they may.
                new WP_Post(17, 'post', 'draft', 'secret', 'd'),
                new WP_Post(9, 'post', 'private', 'mine', 'm'),
                // Items that are not WP_Post objects.
                (object) array('ID' => 20, 'post_type' => 'post', 'post_status' => 'publish', 'post_title' => 'plain object', 'post_name' => 'x'),
                null,
                'a string',
                21,
            );
        case '10/publish':
            return array(new WP_Post(41, 'post', 'publish', 'default', 'd'));
        case '100/draft':
            return array(new WP_Post(30, 'page', 'draft', 'page draft', 'pd'));
        case '1/publish':
            return array(new WP_Post(40, 'post', 'publish', 'one', 'o'));
        case '2/private':
            // The private 9 is readable; the draft 17, which a filter could add, is not.
            return array(new WP_Post(9, 'post', 'private', 'mine', 'm'), new WP_Post(17, 'post', 'draft', 'secret', 'd'));
        default:
            // A posts_pre_query filter can return anything.
            return false;
    }
}

function get_post($id)
{
    wordpresshx_record('get_post', array($id));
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
            return new WP_Post(14, 'post', 'future', 'soon', 's');
        case 15:
            return new WP_Post(15, 'post', 'trash', 'gone', 'g');
        default:
            return null;
    }
}

function current_user_can($capability, ...$args)
{
    wordpresshx_record('current_user_can', array_merge(array($capability), $args));
    // 15 is trashed: the read rule allows it, but its status is not in PostStatus.
    return 'read_post' === $capability && in_array($args[0] ?? null, array(9, 14, 15, 30), true);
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
        default:
            return $default;
    }
}

require $argv[1];
echo json_encode($GLOBALS['wordpresshx_calls'], JSON_UNESCAPED_SLASHES), "\n";
