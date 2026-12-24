shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// your own hands: cold bare skin, nails, hospital wristband, and whatever has landed on them
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float bloody = 0.0;
varying vec3 op; varying vec3 on; varying vec3 ot; varying float reg;
void vertex() { op = CUSTOM0.xyz; on = CUSTOM1.xyz; vec3 a = abs(on.x) < 0.8 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0); ot = normalize(a - on * dot(a, on)); reg = COLOR.g * 8.0; }
vec4 tri(vec3 p, vec3 w) { return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z; }
vec2 gr(vec2 uv) { vec3 n = texture(tex_n, uv).xyz * 2.0 - 1.0; return vec2(-n.x, n.y) / max(n.z, 0.25); }
vec3 grad(vec3 p, vec3 w) { vec2 a = gr(p.zy) * w.x, b = gr(p.xz) * w.y, c = gr(p.xy) * w.z; return vec3(b.x + c.x, a.y + c.y, a.x + b.y); }
void fragment() {
	vec3 n0 = normalize(on), w = abs(n0); w *= w; w /= w.x + w.y + w.z;
	vec4 a = tri(op * 6.0, w), b = tri(op * 21.0, w);
	float back = smoothstep(-0.2, 0.5, n0.y), conv = COLOR.b, ao = COLOR.r;
	vec3 skin = mix(vec3(0.365, 0.240, 0.180), vec3(0.285, 0.178, 0.135), smoothstep(0.25, 0.75, a.r) * 0.6);
	skin = mix(skin, vec3(0.42, 0.20, 0.150), (1.0 - back) * 0.45);                                   // palms are pinker
	skin = mix(skin, vec3(0.44, 0.185, 0.140), smoothstep(0.56, 0.80, conv) * 0.55);                  // blood close to the surface over the joints
	skin = mix(skin, vec3(0.150, 0.070, 0.058), smoothstep(0.34, 0.12, conv) * 0.45);                 // creases
	skin = mix(skin, vec3(0.215, 0.165, 0.180), a.g * back * 0.05);                                   // cold veins
	skin *= 0.88 + 0.24 * b.a;
	float rough = 0.60 + 0.16 * b.a, sss = 0.30, bump = 0.34;
	if (abs(reg - 4.0) < 0.5) { skin = mix(vec3(0.52, 0.33, 0.27), vec3(0.055, 0.030, 0.022), smoothstep(0.52, 0.30, ao) * 0.75); rough = 0.26; bump = 0.03; }
	else if (abs(reg - 5.0) < 0.5) {
		skin = vec3(0.40, 0.42, 0.43); float x = abs(op.x); rough = 0.34; sss = 0.0; bump = 0.05;
		float l = fract(op.z * 330.0 + op.x * 20.0); skin = mix(skin, vec3(0.05, 0.06, 0.10), step(x, 0.0105) * step(0.0, n0.y) * step(0.55, l) * step(0.35, texture(tex, vec2(op.x * 38.0, floor(op.z * 330.0 + op.x * 20.0) * 0.17)).r)); // printed lines
		skin = mix(skin, vec3(0.16, 0.12, 0.09), smoothstep(0.5, 0.7, a.r) * 0.5);
	}
	skin *= mix(vec3(0.42, 0.25, 0.23), vec3(1.0), ao);
	float dirt = smoothstep(0.55, 0.72, a.a * 0.6 + b.r * 0.4); skin = mix(skin, vec3(0.055, 0.036, 0.026), dirt * 0.10);
	float bl = smoothstep(1.02 - bloody, 1.09 - bloody, a.r * 0.62 + b.r * 0.42);
	skin = mix(skin, mix(vec3(0.24, 0.007, 0.005), vec3(0.075, 0.002, 0.002), b.b), bl * 0.95); rough = mix(rough, 0.13, bl);
	vec3 g = grad(op * 21.0, w) * bump + grad(op * 6.0, w) * bump * 0.5;
	NORMAL = normalize(NORMAL - TANGENT * dot(g, ot) - cross(NORMAL, TANGENT) * dot(g, cross(n0, normalize(ot))));
	ALBEDO = skin; ROUGHNESS = rough; SPECULAR = 0.36; AO = mix(0.5, 1.0, ao); SSS_STRENGTH = sss * (1.0 - bl);
}
