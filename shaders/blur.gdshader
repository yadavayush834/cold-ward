shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled, ambient_light_disabled;
// what a camera sees when it turns quickly. Whatever is held close to the eye moves with it, and stays sharp
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform mat4 seen; uniform mat4 was; uniform float shutter = 0.0;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
void fragment() {
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0); v /= v.w;
	vec4 w = INV_VIEW_MATRIX * vec4(v.xyz, 1.0), a = seen * w, b = was * w;
	vec2 m = (a.xy / a.w - b.xy / b.w) * vec2(0.5, -0.5) * shutter;
	m *= min(1.0, 0.035 / max(length(m), 0.00001)) * smoothstep(0.75, 1.10, -v.z);
	if (shutter < 0.001 || dot(m, m) < 0.0000006 || b.w < 0.01) discard;
	float j = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5) - 0.5; vec3 c = vec3(0.0);
	for (int i = 0; i < 9; i++) c += textureLod(screen, SCREEN_UV + m * ((float(i) + j) / 8.0 - 0.5), 0.0).rgb;
	ALBEDO = c / 9.0;
}
