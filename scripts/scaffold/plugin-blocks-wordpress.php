<?php

declare(strict_types=1);

// `activate` activates the generated plugin through WordPress. `probe`, run
// as a separate request, reports how WordPress registered the plugin's block:
// the registry entry, every block in the plugin's namespace with its editor
// script handles, and each of those scripts. `dynamic` reports the same for a
// dynamic block, whether WordPress treats it as dynamic, and what WordPress's
// own render_block() returns for chosen attributes, including hostile and
// mistyped ones, for chosen block context, including mistyped values, for
// inner blocks, and inside a Query Loop; and the block's stylesheet and view
// script as WordPress registered them. `doing-it-wrong` prints the _doing_it_wrong() calls that
// widgets-probe-mu-plugin.php recorded. This harness only observes; the
// plugin's own generated PHP registers the blocks on init.

if ($argc !== 4 || !in_array($argv[1], array('activate', 'probe', 'dynamic', 'doing-it-wrong'), true)
    || !preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $argv[2]) || !preg_match('/^[a-z0-9-]+\/[a-z0-9-]+$/', $argv[3])) {
    fwrite(STDERR, "usage: plugin-blocks-wordpress.php activate|probe|dynamic|doing-it-wrong <plugin-slug> <block-name>\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/plugin.php';

$mode = $argv[1];
$slug = $argv[2];
$blockName = $argv[3];
$pluginFile = $slug . '/' . $slug . '.php';

if ($mode === 'doing-it-wrong') {
    echo wp_json_encode(get_option('wordpresshx_doing_it_wrong', array()), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ($mode === 'activate') {
    update_option('home', 'http://wordpress-mariadb', false);
    update_option('siteurl', 'http://wordpress-mariadb', false);
    update_user_option(1, 'show_welcome_panel', 0, true);
    ob_start();
    $activation = activate_plugin($pluginFile, '', false, false);
    $activationOutput = ob_get_clean();
    if (is_wp_error($activation)) {
        fwrite(STDERR, $activation->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(
        array(
            'activationOutputBytes' => strlen((string) $activationOutput),
            'pluginActive' => is_plugin_active($pluginFile),
        )
    ), "\n";
    exit(0);
}

$block = WP_Block_Type_Registry::get_instance()->get_registered($blockName);
$scripts = wp_scripts();
$handles = $block === null ? array() : $block->editor_script_handles;
// Every block the plugin registered, by its namespace, and the union of their editor scripts.
$pluginBlocks = array();
$allHandles = $handles;
foreach (WP_Block_Type_Registry::get_instance()->get_all_registered() as $name => $type) {
    if (strpos($name, $slug . '/') === 0) {
        $pluginBlocks[$name] = array('editorScriptHandles' => $type->editor_script_handles, 'isDynamic' => $type->is_dynamic());
        $allHandles = array_merge($allHandles, $type->editor_script_handles);
    }
}
ksort($pluginBlocks);
$registeredScripts = array();
foreach (array_unique($allHandles) as $handle) {
    $script = $scripts->query($handle, 'registered');
    $registeredScripts[$handle] = $script === false ? null : array(
        'deps' => $script->deps,
        'footer' => $scripts->get_data($handle, 'group'),
        'src' => $script->src,
        'textdomain' => $script->textdomain,
        'ver' => $script->ver,
    );
}

if ($mode === 'dynamic') {
    // Each case is one parsed block, rendered the way WordPress renders post
    // content: render_block() builds a WP_Block, which replaces missing and
    // schema-invalid attributes with their block.json defaults before it
    // calls the render callback.
    $hostile = '<img src=x onerror=alert(1)> "Tom" & \'Jerry\'';
    $cases = array(
        'defaults' => array(),
        'hostile' => array('title' => $hostile, 'count' => 2, 'highlighted' => true),
        // WordPress's schema check rejects these values, so it uses the defaults.
        'schemaInvalid' => array('title' => array('nested'), 'count' => 'many', 'highlighted' => null),
        // WordPress's schema check accepts these, but they are not the declared PHP types.
        'numericString' => array('title' => 'Numbers', 'count' => '5'),
        'booleanString' => array('title' => 'Flags', 'highlighted' => 'true'),
        'floatCount' => array('title' => 'Floats', 'count' => 2.0),
        // An integer outside Haxe's 32-bit Int range, which the schema also accepts.
        'wideCount' => array('title' => 'Wide', 'count' => 4294967301),
        // The render function returns Markup.empty() for an empty title: no markup, no wrapper.
        'emptyTitle' => array('title' => ''),
        // Block supports as the editor stores them: an alignment, an additional CSS
        // class, an anchor, a preset background, a custom text color and padding.
        'supports' => array(
            'title' => 'Styled',
            'count' => 1,
            'align' => 'wide',
            'className' => 'extra-one',
            'anchor' => 'card-anchor',
            'backgroundColor' => 'vivid-red',
            'style' => array(
                'color' => array('text' => '#123456'),
                'spacing' => array('padding' => array('top' => '10px', 'left' => '2em')),
            ),
        ),
        // Supports values that try to leave their attributes: an additional class and an anchor.
        'hostileSupports' => array(
            'title' => 'Hostile',
            'className' => 'x" onmouseover="alert(1) "><script>alert(2)</script>',
            'anchor' => '"><img src=x onerror=alert(1)>',
        ),
    );
    // The oracle: block-wrapper-oracle registers oracle/card from a hand-written
    // block.json with the card's supports and a render.php that writes CardView's
    // markup inside get_block_wrapper_attributes(), as core documents for a
    // dynamic block. It renders the same cases.
    $oracleCases = array('defaults', 'hostile', 'emptyTitle', 'supports', 'hostileSupports');
    $wrongCalls = array();
    // WP_DEBUG is on in this site, so _doing_it_wrong() would also print a
    // notice into this script's JSON; WordPress's own filter turns that off,
    // and the doing_it_wrong_run action still records every call.
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    add_action(
        'doing_it_wrong_run',
        static function ($function) use (&$wrongCalls) {
            $wrongCalls[] = $function;
        }
    );
    $renders = array();
    foreach ($cases as $name => $attributes) {
        $wrongCalls = array();
        $output = render_block(
            array(
                'blockName' => $blockName,
                'attrs' => $attributes,
                'innerBlocks' => array(),
                'innerHTML' => '',
                'innerContent' => array(),
            )
        );
        $renders[$name] = array('html' => $output, 'doingItWrong' => $wrongCalls);
    }
    $oracle = array();
    foreach ($oracleCases as $name) {
        $oracle[$name] = render_block(
            array(
                'blockName' => 'oracle/card',
                'attrs' => $cases[$name],
                'innerBlocks' => array(),
                'innerHTML' => '',
                'innerContent' => array(),
            )
        );
    }
    // Block context, as an ancestor block or render_block() gives it: WP_Block keeps the
    // values that block.json's usesContext lists. Each case renders the card titled
    // "Context" in a WP_Block built with those values available.
    $contextCases = array(
        'contextGiven' => array('postId' => 42, 'postType' => 'page', 'queryId' => 7),
        // A null value is missing: the adapter uses the default, as for a null attribute.
        'contextNull' => array('postId' => null, 'postType' => null),
        // Context values that are not the declared PHP types.
        'contextNumericString' => array('postId' => '42', 'postType' => 'page'),
        'contextWide' => array('postId' => 4294967301),
        'contextArray' => array('postType' => array('page')),
    );
    foreach ($contextCases as $name => $available) {
        $wrongCalls = array();
        $output = (new WP_Block(
            array(
                'blockName' => $blockName,
                'attrs' => array('title' => 'Context'),
                'innerBlocks' => array(),
                'innerHTML' => '',
                'innerContent' => array(),
            ),
            $available
        ))->render();
        $renders[$name] = array('html' => $output, 'doingItWrong' => $wrongCalls);
    }
    // Inner blocks: WordPress renders them first and passes their markup to the render
    // callback as $content. A paragraph as a post stores it, and a card inside a card.
    $paragraph = array(
        'blockName' => 'core/paragraph',
        'attrs' => array(),
        'innerBlocks' => array(),
        'innerHTML' => '<p>Inner <em>text</em> &amp; more</p>',
        'innerContent' => array('<p>Inner <em>text</em> &amp; more</p>'),
    );
    $innerCard = array(
        'blockName' => $blockName,
        'attrs' => array('title' => 'Inner', 'count' => 1),
        'innerBlocks' => array(),
        'innerHTML' => '',
        'innerContent' => array(),
    );
    foreach (array('innerParagraph' => array('Outer', $paragraph), 'nestedCard' => array('Outer', $innerCard)) as $name => $case) {
        $wrongCalls = array();
        $output = render_block(
            array(
                'blockName' => $blockName,
                'attrs' => array('title' => $case[0]),
                'innerBlocks' => array($case[1]),
                'innerHTML' => '',
                'innerContent' => array(null),
            )
        );
        $renders[$name] = array('html' => $output, 'doingItWrong' => $wrongCalls);
    }
    // The oracle renders the same context and inner content, before the Query Loop sets a current post.
    $oracle['contextGiven'] = (new WP_Block(
        array(
            'blockName' => 'oracle/card',
            'attrs' => array('title' => 'Context'),
            'innerBlocks' => array(),
            'innerHTML' => '',
            'innerContent' => array(),
        ),
        $contextCases['contextGiven']
    ))->render();
    $oracle['innerParagraph'] = render_block(
        array(
            'blockName' => 'oracle/card',
            'attrs' => array('title' => 'Outer'),
            'innerBlocks' => array($paragraph),
            'innerHTML' => '',
            'innerContent' => array(null),
        )
    );
    // A Query Loop (core/query) that lists two posts with a card in each item of its Post
    // Template, and one more card beside the Post Template, inside the Query Loop.
    $probePosts = array();
    foreach (array('Context probe A', 'Context probe B') as $probeTitle) {
        $probePosts[] = wp_insert_post(
            array('post_title' => $probeTitle, 'post_status' => 'publish', 'post_type' => 'post', 'post_content' => ''),
            true
        );
    }
    $queryMarkup = '<!-- wp:query {"queryId":7,"query":{"perPage":2,"pages":0,"offset":0,"postType":"post","order":"asc","orderBy":"title","author":"","search":"Context probe","exclude":[],"sticky":"","inherit":false}} -->'
        . '<div class="wp-block-query"><!-- wp:post-template -->'
        . '<!-- wp:' . $blockName . ' {"title":"Listed"} /-->'
        . '<!-- /wp:post-template -->'
        . '<!-- wp:' . $blockName . ' {"title":"Beside"} /--></div>'
        . '<!-- /wp:query -->';
    $wrongCalls = array();
    $renders['queryLoop'] = array('html' => do_blocks($queryMarkup), 'doingItWrong' => $wrongCalls);
    // The Post Template leaves its last post as the current post (wp_reset_postdata() restores none in
    // a request without a main query), which would give later top-level renders that post's context.
    $GLOBALS['post'] = null;
    // A caller that is not WordPress can pass anything to the callback.
    $wrongCalls = array();
    $direct = $block === null ? null : call_user_func($block->render_callback, 'not attributes');
    $renders['directNonArray'] = array('html' => $direct, 'doingItWrong' => $wrongCalls);
    $wrongCalls = array();
    $direct = $block === null ? null : call_user_func($block->render_callback, array('title' => 'Direct'), array('not', 'content'));
    $renders['directContentNotString'] = array('html' => $direct, 'doingItWrong' => $wrongCalls);
    // A direct call outside WP_Block::render(), where core renders no block: the markup comes
    // back as the render function wrote it, with no PHP warning from core's block supports.
    $wrongCalls = array();
    $warnings = array();
    set_error_handler(
        static function (int $level, string $message) use (&$warnings): bool {
            $warnings[] = $message;
            return true;
        }
    );
    $outside = $block === null ? null : call_user_func($block->render_callback, array('title' => 'Direct', 'count' => 2, 'highlighted' => false));
    restore_error_handler();
    $renders['directOutsideRender'] = array('html' => $outside, 'doingItWrong' => $wrongCalls);
    $callback = $block === null ? null : $block->render_callback;
    // The card's front-end assets as WordPress registered them from block.json, and the other
    // blocks of the plugin, which declare none.
    $assets = array();
    foreach (WP_Block_Type_Registry::get_instance()->get_all_registered() as $name => $type) {
        if (strpos($name, $slug . '/') !== 0) {
            continue;
        }
        $assets[$name] = array('styleHandles' => $type->style_handles, 'viewScriptHandles' => $type->view_script_handles);
    }
    ksort($assets);
    $assetRegistrations = array('styles' => array(), 'scripts' => array());
    foreach ($assets as $entry) {
        foreach ($entry['styleHandles'] as $handle) {
            $style = wp_styles()->query($handle, 'registered');
            $assetRegistrations['styles'][$handle] = $style === false ? null : array('deps' => $style->deps, 'src' => $style->src, 'ver' => $style->ver);
        }
        foreach ($entry['viewScriptHandles'] as $handle) {
            $script = $scripts->query($handle, 'registered');
            $assetRegistrations['scripts'][$handle] = $script === false ? null : array(
                'deps' => $script->deps,
                'src' => $script->src,
                'strategy' => $scripts->get_data($handle, 'strategy'),
                'ver' => $script->ver,
            );
        }
    }
    echo wp_json_encode(
        array(
            'assets' => $assets,
            'assetRegistrations' => $assetRegistrations,
            'block' => $block === null ? null : array(
                'attributes' => array_intersect_key($block->attributes, array_flip(array('count', 'highlighted', 'title'))),
                'category' => $block->category,
                'editorScriptHandles' => $block->editor_script_handles,
                'isDynamic' => $block->is_dynamic(),
                'renderCallback' => is_array($callback) && count($callback) === 2 ? $callback[0] . '::' . $callback[1] : null,
                'title' => $block->title,
                'usesContext' => $block->uses_context,
            ),
            'probePosts' => $probePosts,
            'pluginActive' => is_plugin_active($pluginFile),
            'directOutsideRenderWarnings' => $warnings,
            'oracle' => WP_Block_Type_Registry::get_instance()->is_registered('oracle/card') ? $oracle : null,
            'pluginBlocks' => $pluginBlocks,
            'renders' => $renders,
            'scripts' => $registeredScripts,
            'wordpressVersion' => get_bloginfo('version'),
        ),
        JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE
    ), "\n";
    exit(0);
}


echo wp_json_encode(
    array(
        'block' => $block === null ? null : array(
            'category' => $block->category,
            'description' => $block->description,
            'editorScriptHandles' => $handles,
            'title' => $block->title,
        ),
        'pluginActive' => is_plugin_active($pluginFile),
        'pluginBlocks' => $pluginBlocks,
        'scripts' => $registeredScripts,
        'wordpressVersion' => get_bloginfo('version'),
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
