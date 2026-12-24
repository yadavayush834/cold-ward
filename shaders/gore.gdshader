shader_type spatial;
render_mode cull_disabled;
// loose meat, stumps, skull shards, gut
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float fat = 0.5;
varying vec3 op; varying vec3 on; varying vec3 ot; varying flat int reg;
void vertex() { op = CUSTOM0.xyz; on = CUSTOM1.xyz; vec3 a = abs(on.x) < 0.8 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0); ot = normalize(a - on * dot(a, on)); reg = int(COLOR.g * 8.0 + 0.5); }
vec2 gr(vec2 uv) { vec3 n = texture(tex_n, uv).xyz * 2.0 - 1.0; return vec2(-n.x, n.y) / max(n.z, 0.25); }
void fragment() {
	vec3 n0 = normalize(on), w = abs(n0); w /= w.x + w.y + w.z; vec3 p = op * 9.0;
	vec4 t = texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
	vec3 a = mix(vec3(0.46, 0.024, 0.018), vec3(0.130, 0.005, 0.005), t.b * 0.6 + t.r * 0.5); a = mix(a, vec3(0.46, 0.27, 0.11), smoothstep(0.58, 0.72, t.a) * fat);
	float r = 0.12 + 0.16 * t.r;
	if (reg == 4) { a = mix(vec3(0.66, 0.54, 0.36), vec3(0.28, 0.016, 0.011), smoothstep(0.42, 0.66, t.r + (1.0 - COLOR.r) * 0.35)); r = 0.30; }
	vec2 x = gr(p.zy) * w.x, y = gr(p.xz) * w.y, z = gr(p.xy) * w.z; vec3 g = vec3(y.x + z.x, x.y + z.y, x.x + y.y) * 0.8;
	NORMAL = normalize(NORMAL - TANGENT * dot(g, ot) - cross(NORMAL, TANGENT) * dot(g, cross(n0, normalize(ot))));
	ALBEDO = a * tint * mix(0.35, 1.0, COLOR.r); ROUGHNESS = r; SPECULAR = 0.6; AO = COLOR.r; SSS_STRENGTH = 0.15;
}
