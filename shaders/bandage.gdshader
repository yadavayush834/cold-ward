shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// a cloth strip that winds on: UV2.x counts the turns, everything past `progress` is not there yet
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float progress = 0.0;
uniform float stain = 0.0;
uniform float bloody = 0.0;
varying vec3 op;
void vertex() { op = VERTEX; }
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	if (UV2.x > progress) discard;
	float e = min(UV2.y, 1.0 - UV2.y);
	if (e < 0.02 + 0.03 * vn(vec2(UV2.x * 60.0, UV2.y * 3.0))) discard;               // frayed edge
	vec2 w = vec2(UV2.x * 90.0, UV2.y * 26.0);
	float weave = 0.80 + 0.20 * sin(w.x * 6.2832) * sin(w.y * 6.2832);
	vec3 c = vec3(0.62, 0.60, 0.53) * weave * (0.80 + 0.35 * vn(UV2 * vec2(9.0, 3.0))) * smoothstep(0.0, 0.12, e + 0.05);
	float soak = smoothstep(0.62, 0.25, length(vec2(op.x * 26.0, (op.z - 0.104) * 21.0)) + 0.35 * vn(op.xz * 170.0) + (op.y < 0.0 ? 2.0 : 0.0) + (1.0 - stain) * 0.8);
	c = mix(c, vec3(0.13, 0.006, 0.004), soak * 0.92);
	c = mix(c, vec3(0.10, 0.006, 0.004), smoothstep(0.62, 0.70, vn(op.xz * 90.0) * 0.6 + bloody * 0.5));
	ALBEDO = c; ROUGHNESS = mix(0.95, 0.45, soak); SPECULAR = 0.3;
	vec3 n = texture(tex_n, UV * 3.0).xyz * 2.0 - 1.0;
	NORMAL = normalize(NORMAL * (FRONT_FACING ? 1.0 : 1.0) + n.x * TANGENT * 0.35 + n.y * BINORMAL * 0.35);
}
