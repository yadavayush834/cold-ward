shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// ward curtain: hangs from its rail, bulges round whoever pushes it, shivers when a shot goes through
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 push[6];          // xyz + radius
uniform vec4 shot[4];          // xyz + seconds since
uniform float t = 0.0;
varying vec3 wp;
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wp = p;
	float low = clamp((2.31 - p.y) / 1.1, 0.0, 1.0);
	vec2 o = vec2(sin(t * 0.63 + p.z * 1.7 + p.x), cos(t * 0.51 + p.x * 1.9 + p.z)) * 0.012 * low * low;
	for (int i = 0; i < 6; i++) { vec2 d = p.xz - push[i].xz; float l = length(d); if (l < push[i].w) o += d / max(l, 0.03) * (push[i].w - l) * (0.35 + 0.65 * low) * smoothstep(0.0, 0.5, 2.31 - p.y); }
	for (int i = 0; i < 4; i++) { float a = shot[i].w; if (a < 1.6) { float l = distance(p, shot[i].xyz); o += vec2(sin(l * 14.0 - a * 22.0), cos(l * 11.0 - a * 19.0)) * 0.035 * exp(-a * 3.2) * exp(-l * 1.6) * low; } }
	VERTEX += (inverse(MODEL_MATRIX) * vec4(o.x, 0.0, o.y, 0.0)).xyz;
}
void fragment() {
	vec2 uv = vec2((wp.x + wp.z) * 0.62, (2.32 - wp.y) / 2.0); vec3 c = texture(tex, uv).rgb; // the stains sit near the floor
	vec3 a = c * 0.70;
	a *= 1.0 - 0.45 * step(abs(wp.y - 0.345), 0.012);                      // hem
	vec3 n = texture(tex_n, uv).xyz * 2.0 - 1.0; vec3 g = vec3(n.xy * 0.35, 0.0);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(g, 0.0)).xyz);
	ALBEDO = a; ROUGHNESS = 0.92; SPECULAR = 0.2; BACKLIGHT = a * vec3(0.95, 0.90, 0.80);
}
