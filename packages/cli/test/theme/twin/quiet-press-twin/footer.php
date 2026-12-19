<footer class="site-footer">
<?php
wp_nav_menu(
	array(
		'theme_location'       => 'footer-menu',
		'container'            => 'nav',
		'container_aria_label' => __( 'Footer menu', 'quiet-press' ),
		'fallback_cb'          => 'quiet_press_twin_pages',
	)
);
?>
<p><?php echo esc_html( get_bloginfo( 'name' ) ); ?> is written in Haxe with WordPressHx.</p></footer>
<?php wp_footer(); ?>
</body>
</html>
