<footer class="site-footer">
<?php
wp_nav_menu(
	array(
		'theme_location'       => 'footer',
		'container'            => 'nav',
		'container_aria_label' => __( 'Footer menu', 'quiet-press' ),
		'fallback_cb'          => 'wp_page_menu',
	)
);
?>
<p><?php echo esc_html( get_bloginfo( 'name' ) ); ?> is written in Haxe with WordPressHx.</p></footer>
<?php wp_footer(); ?>
</body>
</html>
