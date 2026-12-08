shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_radius : hint_range(0.0, 12.0) = 4.0;
uniform vec4 tint_color : source_color = vec4(0.06, 0.14, 0.28, 0.20);

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * blur_radius;
	vec4 sum = vec4(0.0);
	sum += texture(screen_tex, SCREEN_UV + vec2(-px.x, -px.y)) * 0.08;
	sum += texture(screen_tex, SCREEN_UV + vec2( 0.0,  -px.y)) * 0.12;
	sum += texture(screen_tex, SCREEN_UV + vec2( px.x, -px.y)) * 0.08;
	sum += texture(screen_tex, SCREEN_UV + vec2(-px.x,  0.0 )) * 0.12;
	sum += texture(screen_tex, SCREEN_UV) * 0.20;
	sum += texture(screen_tex, SCREEN_UV + vec2( px.x,  0.0 )) * 0.12;
	sum += texture(screen_tex, SCREEN_UV + vec2(-px.x,  px.y)) * 0.08;
	sum += texture(screen_tex, SCREEN_UV + vec2( 0.0,   px.y)) * 0.12;
	sum += texture(screen_tex, SCREEN_UV + vec2( px.x,  px.y)) * 0.08;
	vec3 col = mix(sum.rgb, tint_color.rgb, tint_color.a);
	COLOR = vec4(col, 1.0);
}
