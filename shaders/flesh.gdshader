shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The body. Everything is worked out in bind pose, so wounds stay stuck to the skin as it moves.
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wounds[20];
uniform int n_wounds = 0;
uniform vec4 cuts[10];
uniform int n_cuts = 0;
uniform float waist = 0.0;
uniform float bloody = 0.12;
uniform float seed = 0.0;
varying vec3 bp;
varying vec3 bn;
varying vec3 bt;
varying flat int reg;

void vertex() {
	bp = CUSTOM0.xyz; bn = CUSTOM1.xyz;
	vec3 a = abs(bn.x) < 0.8 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	bt = normalize(a - bn * dot(a, bn));
	reg = int(COLOR.g * 8.0 + 0.5);
	float push = 0.0;
	for (int i = 0; i < n_wounds; i++) { float r = wounds[i].w; push = max(push, r * 0.45 * smoothstep(r * 0.85, r * 0.1, distance(bp, wounds[i].xyz))); }
	VERTEX -= NORMAL * push;
}

vec4 tri(vec3 p, vec3 w, float s) { return texture(tex, p.zy * s) * w.x + texture(tex, p.xz * s) * w.y + texture(tex, p.xy * s) * w.z; }
vec2 gr(vec2 uv) { vec3 n = texture(tex_n, uv).xyz * 2.0 - 1.0; return vec2(-n.x, n.y) / max(n.z, 0.25); }
vec3 grad(vec3 p, vec3 w, float s) {
	vec2 a = gr(p.zy * s) * w.x, b = gr(p.xz * s) * w.y, c = gr(p.xy * s) * w.z;
	return vec3(b.x + c.x, a.y + c.y, a.x + b.y);
}

void fragment() {
	// skin that hangs between two parted pieces is torn, not elastic
	float st = max(length(dFdx(VERTEX)) / max(length(dFdx(bp)), 1e-6), length(dFdy(VERTEX)) / max(length(dFdy(bp)), 1e-6));
	if (n_cuts > 0 && st > 2.1) discard;
	vec3 n0 = normalize(bn), w = abs(n0); w *= w * w; w /= w.x + w.y + w.z;
	vec4 nz = tri(bp + seed, w, 2.3), nf = tri(bp - seed, w, 9.0);
	float cutd = 9.0;
	for (int i = 0; i < n_cuts; i++) { float d = distance(bp, cuts[i].xyz) + (nf.r - 0.5) * 0.050 + (nz.r - 0.5) * 0.03 - cuts[i].w; cutd = min(cutd, d); }
	if (waist > 0.0 && st > 2.1) discard;
	if (waist > 0.0 && abs(bp.x) < 0.27) cutd = min(cutd, abs(bp.y - waist) + (nf.r - 0.5) * 0.040 + (nz.r - 0.5) * 0.05 - 0.034);
	if (cutd < 0.0) discard;
	float ao = COLOR.r, conv = COLOR.b, ax = abs(bp.x);

	vec3 meat = mix(vec3(0.42, 0.022, 0.016), vec3(0.120, 0.005, 0.005), nf.b * 0.7 + nf.r * 0.3);
	meat = mix(meat, vec3(0.42, 0.25, 0.11), smoothstep(0.62, 0.74, nf.a) * 0.6);
	// dead skin: grey-yellow, bruised purple in the hollows, stretched pale over bone
	vec3 skin = mix(vec3(0.275, 0.225, 0.170), vec3(0.165, 0.140, 0.122), smoothstep(0.35, 0.65, nz.r));
	skin = mix(skin, vec3(0.145, 0.070, 0.085), smoothstep(0.50, 0.66, nz.a) * 0.75);
	skin = mix(skin, vec3(0.36, 0.30, 0.22), smoothstep(0.60, 0.85, conv) * 0.50);
	skin = mix(skin, vec3(0.11, 0.035, 0.035), smoothstep(0.42, 0.18, conv) * 0.75);
	skin = mix(skin, vec3(0.045, 0.018, 0.045), nz.g * 0.62);
	skin *= 0.82 + 0.36 * nf.a;
	float raw = smoothstep(0.615, 0.645, nz.r * 0.55 + nz.a * 0.35 + nf.r * 0.13);
	vec3 alb = mix(skin, meat, raw);
	float rough = mix(0.50 + 0.16 * nf.a - nz.g * 0.1, 0.20, raw), bump = 0.55, sss = 0.22;
	vec3 em = vec3(0.0);
	if (reg == 1) {
		float mo = smoothstep(0.036, 0.018, length(vec3(max(ax - 0.026, 0.0), bp.y - 1.583, min(bp.z - 0.06, 0.0) * 0.5)));
		alb = mix(alb, vec3(0.105, 0.006, 0.005) * (0.6 + nf.r), mo); rough = mix(rough, 0.16, mo);
		float so = smoothstep(0.030, 0.014, length(vec3(ax - 0.0315, bp.y - 1.648, (bp.z - 0.088) * 0.6)));
		alb = mix(alb, vec3(0.030, 0.006, 0.007), so * 0.92);
		float hair = smoothstep(0.50, 0.56, nf.b) * step(1.70, bp.y - bp.z * 0.25) * step(0.46, nz.a); alb = mix(alb, vec3(0.018, 0.014, 0.012), hair * 0.85);
	} else if (reg == 2) { alb = mix(alb, vec3(0.055, 0.014, 0.014), smoothstep(0.62, 0.80, ax) * 0.9); rough = 0.34; }
	else if (reg == 3) { float r = length(vec2(ax - 0.0315, bp.y - 1.648)); alb = mix(vec3(0.36, 0.33, 0.25), vec3(0.17, 0.19, 0.19), smoothstep(0.0072, 0.0058, r)); alb = mix(alb, vec3(0.05), smoothstep(0.0030, 0.0020, r) * 0.6); alb = mix(alb, vec3(0.35, 0.03, 0.02), nz.g * 0.7); rough = 0.05; bump = 0.0; em = vec3(0.012, 0.011, 0.008); sss = 0.0; }
	else if (reg == 4) { alb = mix(vec3(0.42, 0.33, 0.17), vec3(0.15, 0.045, 0.02), nf.r); rough = 0.20; bump = 0.15; sss = 0.1; }
	else if (reg == 5 || reg == 7) {
		bool coat = reg == 7; alb = coat ? vec3(0.30, 0.072, 0.010) : vec3(0.020, 0.026, 0.042); // the jacket and trousers they were wearing
		float band = coat ? step(abs(bp.y - 1.10), 0.024) : step(abs(bp.y - 0.400), 0.022);
		alb = mix(alb, vec3(0.42, 0.43, 0.42), band * 0.8); alb = mix(alb, vec3(0.022, 0.016, 0.011), clamp(smoothstep(0.30, 0.58, nz.r) * 0.78 + smoothstep(0.45, 0.7, nz.a) * 0.55, 0.0, 0.93)); alb *= 0.6 + 0.8 * nf.a; rough = 0.94; bump = 0.8; sss = 0.0;
	} else if (reg == 6) { alb = mix(vec3(0.045, 0.036, 0.026), vec3(0.16, 0.12, 0.07), nf.r * 0.6); rough = 0.28; bump = 0.2; sss = 0.0; }
	alb *= mix(vec3(0.30, 0.17, 0.17), vec3(1.0), ao);

	// wounds: hole, torn rim, soaked skin and runs
	float bl = smoothstep(1.04 - bloody, 1.16 - bloody, nz.a * 0.62 + nf.r * 0.42), pit = 0.0; vec3 wg = vec3(0.0);
	for (int i = 0; i < n_wounds; i++) {
		float r = wounds[i].w; vec3 q = bp - wounds[i].xyz; float l = length(q), d = l / r + (nf.r - 0.5) * 0.75 + (nz.r - 0.5) * 0.3;
		bl = max(bl, smoothstep(2.9, 1.7, d + (nf.a - 0.5) * 1.2));
		float hz = length(q.xz - vec2(sin(q.y * 40.0 + float(i)) * 0.004)); bl = max(bl, step(q.y, 0.0) * smoothstep(r * 0.50, r * 0.22, hz + (nf.r - 0.5) * 0.010) * smoothstep(-r * 11.0, -r * 6.0, q.y));
		float inr = smoothstep(1.02, 0.84, d), hole = smoothstep(0.52, 0.22, d);
		alb = mix(alb, mix(meat * 1.1, vec3(0.012, 0.0006, 0.0006), hole), inr); pit = max(pit, inr); em *= 1.0 - inr;
		wg += (q / max(l, 1e-4)) * (smoothstep(0.35, 0.7, d) * smoothstep(1.05, 0.8, d) * 2.2 - smoothstep(0.95, 1.10, d) * smoothstep(1.35, 1.15, d) * 1.3);
	}
	float rim = smoothstep(0.034, 0.012, cutd); alb = mix(alb, meat, rim); pit = max(pit, rim); bl = max(bl, smoothstep(0.16, 0.05, cutd + (nf.r - 0.5) * 0.08));
	vec3 bc = mix(vec3(0.235, 0.0060, 0.0045), vec3(0.060, 0.0016, 0.0014), smoothstep(0.35, 0.7, nz.r));
	alb = mix(alb, bc, bl * (1.0 - pit) * 0.95); rough = mix(rough, 0.13 + 0.12 * nf.r, max(bl, pit * 0.8)); em *= 1.0 - bl; bump = mix(bump, 0.35, bl);

	if (!FRONT_FACING) { alb = meat * 0.55; rough = 0.22; em = vec3(0.0); sss = 0.0; }
	vec3 g = grad(bp + seed, w, 5.5) * bump + grad(bp - seed, w, 15.0) * bump * 0.5 + wg;
	vec3 bb = cross(n0, normalize(bt)); NORMAL = normalize(NORMAL - TANGENT * dot(g, bt) - cross(NORMAL, TANGENT) * dot(g, bb));
	ALBEDO = alb; ROUGHNESS = clamp(rough, 0.05, 1.0); METALLIC = 0.0; SPECULAR = 0.5; EMISSION = em; AO = mix(0.35, 1.0, ao); AO_LIGHT_AFFECT = 0.35; SSS_STRENGTH = sss * (1.0 - bl);
}
