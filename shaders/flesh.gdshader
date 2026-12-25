shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The body, as you see it (human = 0) or as it is (human = 1). Everything is worked out in bind pose, so wounds stay stuck to the skin as it moves.
uniform sampler2D tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tex_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D weave : filter_linear_mipmap_anisotropic, repeat_enable, hint_normal;
uniform sampler2D words : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 wounds[20];
uniform int n_wounds = 0;
uniform vec4 cuts[10];
uniform int n_cuts = 0;
uniform float waist = 0.0;
uniform float bloody = 0.12;
uniform float seed = 0.0;
uniform float human = 0.0;
uniform int kind = 0; // crew, nurse, patient, brute
uniform vec3 coat = vec3(0.62, 0.135, 0.010);
uniform vec3 tone = vec3(0.42, 0.25, 0.17);
uniform float word = 0.0; // which word is on the back
varying vec3 bp;
varying vec3 bn;
varying vec3 bt;
varying flat int reg;

void vertex() {
	bp = CUSTOM0.xyz; bn = CUSTOM1.xyz;
	vec3 a = abs(bn.x) < 0.8 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.0, 1.0);
	bt = normalize(a - bn * dot(a, bn));
	reg = int(COLOR.g * (human > 0.5 ? 32.0 : 8.0) + 0.5);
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
vec2 gw(vec2 uv) { vec2 n = texture(weave, uv).xy * 2.0 - 1.0; return vec2(-n.x, n.y); }
vec3 cloth(vec3 p, vec3 w, float s) {
	vec2 a = gw(p.zy * s) * w.x, b = gw(p.xz * s) * w.y, c = gw(p.xy * s) * w.z;
	return vec3(b.x + c.x, a.y + c.y, a.x + b.y);
}

// distance from the nearest reflective band of a coat, and the letters across its back
float bands(vec3 p) {
	float ax = abs(p.x), al = (ax - 0.538) * 0.643 + (0.989 - p.y) * 0.766, arm = step(0.215, ax);
	float d = mix(abs(p.y - 1.10), min(abs(al + 0.37), abs(al + 0.12)), arm);
	return min(d, mix(abs(ax - 0.098) + max(1.10 - p.y, 0.0) + step(0.0, p.z) * max(1.36 - p.y, 0.0), 1.0, arm));
}
float letters(vec3 p, vec3 n) {
	vec2 uv = vec2(0.5 - p.x / 0.27, 0.5 - (p.y - 1.235) / 0.0675);
	if (n.z > -0.2 || uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.02 || uv.y > 0.98) return 0.0;
	return texture(words, vec2(uv.x, (uv.y + word) * 0.25)).r;
}
float dots(vec3 p) { vec2 q = vec2(p.x + p.z * 0.6, p.y) * 38.0; q.x += 0.5 * floor(mod(q.y, 2.0)); return smoothstep(0.26, 0.17, length(fract(q) - 0.5)); }

const float EX[4] = {0.0315, 0.0310, 0.0400, 0.0360};
const float EY[4] = {1.648, 1.654, 1.700, 1.650};
const float MY[4] = {1.583, 1.581, 1.596, 1.578};

void fragment() {
	// skin that hangs between two parted pieces is torn, not elastic: the largest stretch in any direction, squared
	if (n_cuts > 0 || waist > 0.0) {
		vec3 p = dFdx(VERTEX), q = dFdy(VERTEX), a = dFdx(bp), b = dFdy(bp);
		float a0 = dot(a, a), b0 = dot(b, b), c0 = dot(a, b), a1 = dot(p, p), b1 = dot(q, q), c1 = dot(p, q), det = max(a0 * b0 - c0 * c0, 1e-22);
		float t = 0.5 * (b0 * a1 - 2.0 * c0 * c1 + a0 * b1) / det;
		if (t + sqrt(max(t * t - (a1 * b1 - c1 * c1) / det, 0.0)) > 5.3) discard;
	}
	vec3 n0 = normalize(bn), w = abs(n0); w *= w * w; w /= w.x + w.y + w.z;
	vec4 nz = tri(bp + seed, w, 2.3), nf = tri(bp - seed, w, 9.0);
	float cutd = 9.0;
	for (int i = 0; i < n_cuts; i++) { float d = distance(bp, cuts[i].xyz) + (nf.r - 0.5) * 0.050 + (nz.r - 0.5) * 0.03 - cuts[i].w; cutd = min(cutd, d); }
	if (waist > 0.0 && abs(bp.x) < 0.27) cutd = min(cutd, abs(bp.y - waist) + (nf.r - 0.5) * 0.040 + (nz.r - 0.5) * 0.05 - 0.034);
	if (cutd < 0.0) discard;
	float ao = COLOR.r, conv = COLOR.b, ax = abs(bp.x);

	vec3 meat = mix(vec3(0.42, 0.022, 0.016), vec3(0.120, 0.005, 0.005), nf.b * 0.7 + nf.r * 0.3);
	meat = mix(meat, vec3(0.42, 0.25, 0.11), smoothstep(0.62, 0.74, nf.a) * 0.6);
	vec3 alb, em = vec3(0.0), wv = vec3(0.0);
	float rough, bump = 0.55, sss = 0.0, metal = 0.0;

	if (human > 0.5) {
		float grime = smoothstep(0.42, 0.75, nz.r * 0.7 + nf.a * 0.3); bump = 0.05; rough = 0.6; alb = vec3(0.02);
		if (reg <= 1) { // skin
			alb = tone * (0.80 + 0.40 * nf.a); alb = mix(alb, alb * vec3(1.18, 0.74, 0.70), smoothstep(0.42, 0.68, nz.a) * 0.6); alb = mix(alb, alb * vec3(1.1, 0.72, 0.68), smoothstep(0.62, 0.85, conv) * 0.4);
			rough = 0.44 + 0.18 * nf.r; bump = 0.13; sss = 0.30; grime *= 0.35; wv = grad(bp, w, 38.0) * 0.16; // pores
			if (reg == 1) {
				float front = smoothstep(0.045, 0.065, bp.z); vec3 hc = vec3(0.022, 0.014, 0.009);
				alb = mix(alb, alb * vec3(1.05, 0.50, 0.48), front * smoothstep(0.022, 0.014, length(vec2(ax * 0.95, (bp.y - 1.5885) * 2.3))));
				alb = mix(alb, hc, front * smoothstep(0.0048, 0.0025, abs(bp.y - 1.6735 + (ax - 0.028) * (ax - 0.028) * 9.0)) * smoothstep(0.012, 0.017, ax) * smoothstep(0.050, 0.043, ax) * (0.62 + 0.38 * nf.r));
				alb *= mix(vec3(1.0), vec3(0.80, 0.64, 0.62), front * smoothstep(0.024, 0.010, length(vec2(ax - 0.0315, (bp.y - 1.6455) * 1.5))) * 0.8); // thin skin round the eyes
				alb = mix(alb, hc, front * smoothstep(0.0020, 0.0008, abs(bp.y - 1.6455 + abs(ax - 0.0315) * abs(ax - 0.0315) * 9.0)) * smoothstep(0.0155, 0.0135, abs(ax - 0.0315)));
				float hair = smoothstep(0.0, 0.012, bp.y - mix(1.585, 1.738, smoothstep(-0.065, 0.062, bp.z)) + (nf.r - 0.5) * 0.02); alb = mix(alb, hc * (0.6 + nf.a), hair); rough = mix(rough, 0.55, hair);
			}
		} else if (reg == 2) { alb = kind == 3 ? vec3(0.17, 0.095, 0.038) * (0.6 + 0.8 * nf.a) : mix(vec3(0.050, 0.052, 0.056), vec3(0.024, 0.024, 0.026), smoothstep(0.40, 0.65, nf.r)); rough = 0.88; bump = kind == 3 ? 0.25 : 0.06; wv = cloth(bp, w, 16.0) * (kind == 3 ? 0.0 : 0.9); }
		else if (reg == 3 || reg == 4) { // coat and trousers
			alb = reg == 3 ? coat : kind == 3 ? coat : vec3(0.016, 0.021, 0.040); rough = 0.86; bump = 0.10; wv = cloth(bp, w, 9.0) * 0.7;
			alb *= 0.78 + 0.44 * nf.a; alb = mix(alb, alb * 0.55, smoothstep(0.45, 0.20, conv) * 0.7); alb = mix(alb, alb * 1.25, smoothstep(0.60, 0.85, conv) * 0.6);
			float d = reg == 3 ? bands(bp) : abs(bp.y - 0.40), wide = 0.0245;
			if (reg == 3 && kind != 3 && n0.z < -0.2 && abs(bp.y - 1.235) < 0.040 && ax < 0.150) d = 1.0; // a clear panel for the letters
			float on = smoothstep(wide, wide - 0.002, d), core = smoothstep(wide * 0.62, wide * 0.62 - 0.002, d);
			if (kind == 3) alb = mix(alb, vec3(0.52, 0.58, 0.03), on);
			float sil = kind == 3 ? core : on; alb = mix(alb, vec3(0.60, 0.61, 0.60), sil); rough = mix(rough, 0.34, sil); wv *= 1.0 - 0.7 * sil;
			if (reg == 3) { float l = letters(bp, n0) * (1.0 - on); alb = mix(alb, vec3(0.66), l); rough = mix(rough, 0.40, l); }
		} else if (reg == 5) { alb = vec3(0.017); rough = 0.52; bump = 0.10; }
		else if (reg == 6) { alb = kind == 3 ? vec3(0.62, 0.40, 0.015) : vec3(0.70, 0.70, 0.67); rough = 0.26 + 0.25 * grime; alb = mix(alb, vec3(0.10), smoothstep(0.70, 0.78, nf.r) * 0.5); }
		else if (reg == 7) { alb = vec3(0.012, 0.015, 0.018); rough = 0.05; bump = 0.0; grime *= 0.25; }
		else if (reg == 8) { alb = vec3(0.021, 0.021, 0.023); rough = 0.46; }
		else if (reg == 9) { alb = kind == 2 ? vec3(0.30, 0.31, 0.31) : vec3(0.52, 0.045, 0.17); rough = 0.55; }
		else if (reg == 10) { alb = vec3(0.022); rough = 0.92; }
		else if (reg == 11) { // hair: every strand runs back to the knot
			vec2 k = bp.xy - vec2(0.0, 1.668); float kk = max(dot(k, k), 1e-5), a = atan(k.y, k.x) / TAU;
			float knot = smoothstep(0.047, 0.041, length(vec3(bp.x, (bp.y - 1.668) * 1.06, (bp.z + 0.128) * 1.15)));
			vec2 uv = vec2(a, mix(bp.z * 0.35, bp.z * 0.35 + a, knot)); // in the knot they are wound round
			vec2 dx = vec2((k.x * dFdx(k.y) - k.y * dFdx(k.x)) / kk / TAU, dFdx(bp.z) * 0.35), dy = vec2((k.x * dFdy(k.y) - k.y * dFdy(k.x)) / kk / TAU, dFdy(bp.z) * 0.35);
			const vec2 A = vec2(7.0, 1.0), B = vec2(19.0, 2.0), OFF = vec2(0.0035, 0.0);
			float s0 = textureGrad(tex, uv * A, dx * A, dy * A).r, s1 = textureGrad(tex, uv * B, dx * B, dy * B).a;
			float s2 = textureGrad(tex, uv * A + OFF * 2.0, dx * A, dy * A).r, s3 = textureGrad(tex, uv * B + OFF * 2.0, dx * B, dy * B).a;
			alb = mix(vec3(0.020, 0.0105, 0.0058), vec3(0.092, 0.050, 0.025), clamp(s0 * 0.55 + s1 * 0.75 - 0.25, 0.0, 1.0)); alb *= mix(0.55, 1.0, smoothstep(0.30, 0.55, conv));
			wv = vec3(-k.y, k.x, 0.0) / sqrt(kk) * ((s2 - s0) * 5.0 + (s3 - s1) * 4.0); rough = 0.42 + 0.16 * s1; bump = 0.0; grime = 0.0;
		}
		else if (reg == 12) { alb = vec3(0.022, 0.125, 0.130) * (0.80 + 0.40 * nf.a); alb = mix(alb, alb * 0.55, smoothstep(0.45, 0.20, conv) * 0.6); rough = 0.92; bump = 0.08; wv = cloth(bp, w, 11.0) * 0.6; }
		else if (reg == 13) { alb = vec3(0.24, 0.42, 0.50) * (0.88 + 0.24 * nf.a); rough = 0.95; bump = 0.06; wv = cloth(bp, w, 22.0) * 0.4; }
		else if (reg == 14) { alb = vec3(0.56, 0.56, 0.54); rough = 0.55; }
		else if (reg == 15) { alb = mix(vec3(0.40, 0.49, 0.55) * (0.86 + 0.28 * nf.a), vec3(0.075, 0.16, 0.34), dots(bp) * 0.8); alb = mix(alb, alb * 0.6, smoothstep(0.45, 0.20, conv) * 0.6); rough = 0.95; bump = 0.08; wv = cloth(bp, w, 11.0) * 0.6; }
		else if (reg == 16) { alb = vec3(0.68, 0.43, 0.015) * (0.85 + 0.3 * nf.a); alb = mix(alb, alb * 0.5, smoothstep(0.45, 0.20, conv) * 0.6); rough = 0.36; bump = 0.10; }
		else if (reg == 17) { alb = vec3(0.03); rough = 0.4; }
		else if (reg == 18) { alb = mix(vec3(0.27, 0.28, 0.28), vec3(0.62, 0.40, 0.015), step(1.36, bp.y)); rough = 0.34; }
		else if (reg == 19) { alb = vec3(0.018); rough = 0.48; }
		else if (reg == 20) {
			if (kind == 3) { alb = vec3(0.42, 0.018, 0.014); rough = 0.4; }
			else { alb = mix(vec3(0.72), vec3(0.03, 0.10, 0.34), step(1.273, bp.y)); alb = mix(alb, vec3(0.24, 0.15, 0.11), step(length(vec2(bp.x - 0.055, bp.y - 1.249) * vec2(1.25, 1.0)), 0.0115)); alb = mix(alb, vec3(0.08), step(abs(bp.x - 0.077), 0.008) * step(0.55, fract(bp.y * 190.0)) * step(abs(bp.y - 1.248), 0.014)); rough = 0.25; bump = 0.0; }
		} else if (reg == 21) { alb = vec3(0.72); metal = 1.0; rough = 0.22; bump = 0.0; }
		else if (reg == 22) { float r = length(vec2(ax - 0.0315, bp.y - 1.650)); alb = mix(vec3(0.56, 0.50, 0.46), vec3(0.055, 0.030, 0.016), smoothstep(0.0066, 0.0054, r)); alb = mix(alb, vec3(0.004), smoothstep(0.0030, 0.0022, r)); rough = 0.06; bump = 0.0; grime = 0.0; }
		alb = mix(alb, vec3(0.040, 0.031, 0.023), grime * 0.30);
		alb *= mix(vec3(0.35), vec3(1.0), ao);
	} else {
		// dead skin: grey-yellow, bruised purple in the hollows, stretched pale over bone
		vec3 skin = mix(vec3(0.275, 0.225, 0.170), vec3(0.165, 0.140, 0.122), smoothstep(0.35, 0.65, nz.r));
		skin = mix(skin, vec3(0.145, 0.070, 0.085), smoothstep(0.50, 0.66, nz.a) * 0.75);
		skin = mix(skin, vec3(0.36, 0.30, 0.22), smoothstep(0.60, 0.85, conv) * 0.50);
		skin = mix(skin, vec3(0.11, 0.035, 0.035), smoothstep(0.42, 0.18, conv) * 0.75);
		skin = mix(skin, vec3(0.045, 0.018, 0.045), nz.g * 0.62);
		float raw = smoothstep(0.615, 0.645, nz.r * 0.55 + nz.a * 0.35 + nf.r * 0.13);
		if (kind == 1) skin *= vec3(0.98, 1.12, 1.14);
		else if (kind == 2) { skin = mix(skin, skin * vec3(1.25, 1.05, 0.62), 0.8); raw *= 0.4; }
		else if (kind == 3) { // burnt through: black crust over raw red
			skin = mix(vec3(0.052, 0.040, 0.034), vec3(0.016, 0.012, 0.011), smoothstep(0.35, 0.62, nz.r)); skin = mix(skin, vec3(0.19, 0.17, 0.155), smoothstep(0.60, 0.90, conv) * smoothstep(0.35, 0.65, nf.a) * 0.55);
			raw = max(raw * smoothstep(0.60, 0.40, conv) * 0.55, smoothstep(0.36, 0.20, conv) * smoothstep(0.38, 0.62, nz.a * 0.7 + nf.r * 0.4) * 0.85); meat *= 0.62;
		}
		skin *= 0.82 + 0.36 * nf.a;
		alb = mix(skin, meat, raw); sss = kind == 3 ? 0.06 : 0.22;
		rough = mix(0.50 + 0.16 * nf.a - nz.g * 0.1 + (kind == 3 ? 0.14 : 0.0), 0.20, raw);
		float ex = EX[kind], ey = EY[kind], my = MY[kind];
		if (reg == 1) {
			float mo = smoothstep(0.036, 0.018, length(vec3(max(ax - 0.026, 0.0), bp.y - my, min(bp.z - 0.06, 0.0) * 0.5)));
			if (kind == 1) { // the mask and the cap she wore, grown in
				float cap = smoothstep(-0.003, 0.004, bp.y - 1.690 + (bp.z + 0.02) * 0.12), mask = smoothstep(0.0, -0.05, length(vec3(bp.x / 0.060, (bp.y - 1.590) / 0.056, (bp.z - 0.050) / 0.062)) - 1.10) * step(0.018, bp.z);
				alb = mix(alb, mix(vec3(0.125, 0.205, 0.215), vec3(0.075, 0.030, 0.045), smoothstep(0.46, 0.24, conv)) * (0.7 + 0.6 * nf.a), cap * 0.72); alb = mix(alb, vec3(0.215, 0.300, 0.320) * (0.65 + 0.7 * nf.a), mask * 0.62 * smoothstep(0.62, 0.45, nz.r));
				mo = smoothstep(0.020, 0.008, length(vec3(max(ax - 0.030, 0.0), bp.y - my, min(bp.z - 0.06, 0.0) * 0.5))); alb = mix(alb, meat * 0.5, mask * smoothstep(0.040, 0.016, length(vec2(max(ax - 0.030, 0.0), bp.y - my)) + (nf.r - 0.5) * 0.03) * 0.75);
			} else if (kind == 2) { // no face at all: a yellow bag of skin and a round hole
				float r = length(vec2(bp.x, bp.y - my)), up = smoothstep(1.52, 1.56, bp.y);
				alb = mix(alb, mix(vec3(0.40, 0.265, 0.050), vec3(0.235, 0.120, 0.050), smoothstep(0.35, 0.62, nz.r)) * (0.72 + 0.5 * nf.a), up * 0.70); alb = mix(alb, vec3(0.115, 0.030, 0.050), up * smoothstep(0.60, 0.85, conv) * 0.45);
				alb = mix(alb, meat, step(0.06, bp.z) * smoothstep(0.062, 0.042, r + (nf.r - 0.5) * 0.016) * 0.85); mo = step(0.04, bp.z) * smoothstep(0.034, 0.028, r); rough = mix(rough, 0.32, up * 0.7);
			} else if (kind == 3) mo = step(0.03, bp.z) * smoothstep(0.050, 0.032, length(vec2(bp.x * 0.87, bp.y - my)));
			alb = mix(alb, vec3(0.105, 0.006, 0.005) * (0.6 + nf.r), mo); rough = mix(rough, 0.16, mo);
			float so = smoothstep(0.030, 0.014, length(vec3(ax - ex, bp.y - ey, (bp.z - 0.088) * 0.6)));
			alb = mix(alb, vec3(0.030, 0.006, 0.007), so * (kind == 2 ? 0.45 : 0.92));
			if (kind == 0) { float hair = smoothstep(0.50, 0.56, nf.b) * step(1.70, bp.y - bp.z * 0.25) * step(0.46, nz.a); alb = mix(alb, vec3(0.018, 0.014, 0.012), hair * 0.85); }
		} else if (reg == 2) { alb = mix(alb, kind == 3 ? vec3(0.018, 0.010, 0.009) : vec3(0.055, 0.014, 0.014), smoothstep(0.62, 0.80, ax) * 0.9); rough = 0.34; }
		else if (reg == 3) { float r = length(vec2(ax - ex, bp.y - (kind == 1 ? 1.650 : ey))) * (kind == 3 ? 0.68 : 1.0); alb = mix(vec3(0.36, 0.33, 0.25), vec3(0.17, 0.19, 0.19), smoothstep(0.0072, 0.0058, r)); alb = mix(alb, vec3(0.05), smoothstep(0.0030, 0.0020, r) * 0.6); alb = mix(alb, vec3(0.35, 0.03, 0.02), nz.g * 0.7); rough = 0.05; bump = 0.0; em = vec3(0.012, 0.011, 0.008); sss = 0.0; }
		else if (reg == 4) { // teeth, and the helmet of bone
			alb = mix(vec3(0.42, 0.33, 0.17), vec3(0.15, 0.045, 0.02), nf.r); rough = 0.20; bump = 0.15; sss = 0.1;
			if (kind == 3 && (bp.y > 1.625 || bp.z < 0.03)) { alb = mix(vec3(0.36, 0.275, 0.125), vec3(0.105, 0.066, 0.034), smoothstep(0.34, 0.62, nz.r * 0.6 + nf.r * 0.4)); alb = mix(alb, vec3(0.05, 0.026, 0.018), smoothstep(0.48, 0.25, conv) * 0.8); rough = 0.46; bump = 0.4; }
		} else if (reg == 5 || (reg == 7 && kind != 3)) { // what is left of the clothes they were wearing
			float d = 9.0, l = 0.0;
			if (reg == 7) { alb = vec3(0.30, 0.072, 0.010); d = abs(bp.y - 1.10); l = letters(bp, n0); }
			else if (kind == 1) alb = vec3(0.020, 0.088, 0.092);
			else if (kind == 2) alb = mix(vec3(0.235, 0.275, 0.300), vec3(0.055, 0.100, 0.190), dots(bp) * 0.65);
			else if (kind == 3) { alb = vec3(0.34, 0.37, 0.035); d = min(abs(bp.y - 0.40), bands(bp)) + 0.009; }
			else { alb = vec3(0.020, 0.026, 0.042); d = abs(bp.y - 0.40); }
			alb = mix(alb, vec3(0.42, 0.43, 0.42), step(d, 0.024) * 0.8); alb = mix(alb, vec3(0.40), l * 0.75);
			alb = mix(alb, vec3(0.022, 0.016, 0.011), clamp(smoothstep(0.30, 0.58, nz.r) * 0.78 + smoothstep(0.45, 0.7, nz.a) * 0.55, 0.0, 0.93) * (kind == 0 ? 1.0 : 0.82)); alb *= 0.6 + 0.8 * nf.a; rough = 0.94; bump = 0.55; sss = 0.0; wv = cloth(bp, w, 9.0) * 0.6;
		} else if (reg == 7) { alb = mix(vec3(0.215, 0.062, 0.046), vec3(0.075, 0.012, 0.012), clamp(nf.r * 0.8 + smoothstep(0.55, 0.28, conv) * 0.8, 0.0, 1.0)); rough = 0.24; bump = 0.35; sss = 0.3; } // the windpipe
		else if (reg == 6) { alb = mix(vec3(0.045, 0.036, 0.026), vec3(0.16, 0.12, 0.07), nf.r * 0.6); rough = 0.28; bump = 0.2; sss = 0.0; if (kind == 1 && bp.x < 0.0 && ax > 0.66) { alb = vec3(0.30, 0.28, 0.26); metal = 0.8; } else if (kind == 2) { alb = vec3(0.24, 0.165, 0.055); rough = 0.16; } }
		alb *= mix(vec3(0.30, 0.17, 0.17), vec3(1.0), ao);
	}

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
	alb = mix(alb, bc, bl * (1.0 - pit) * 0.95); rough = mix(rough, 0.13 + 0.12 * nf.r, max(bl, pit * 0.8)); em *= 1.0 - bl; bump = mix(bump, 0.35, max(bl, pit)); wv *= 1.0 - max(bl * 0.6, pit); metal *= 1.0 - max(bl, pit);

	if (!FRONT_FACING) { bool lined = human > 0.5 || (reg == 5 || reg == 7); alb = lined ? alb * 0.35 : meat * 0.55; rough = lined ? 0.9 : 0.22; em = vec3(0.0); sss = 0.0; metal = 0.0; }
	vec3 g = grad(bp + seed, w, 5.5) * bump + grad(bp - seed, w, 15.0) * bump * 0.5 + wg + wv;
	vec3 bb = cross(n0, normalize(bt)); NORMAL = normalize(NORMAL - TANGENT * dot(g, bt) - cross(NORMAL, TANGENT) * dot(g, bb));
	ALBEDO = alb; ROUGHNESS = clamp(rough, 0.05, 1.0); METALLIC = metal; SPECULAR = 0.5; EMISSION = em; AO = mix(0.35, 1.0, ao); AO_LIGHT_AFFECT = 0.35; SSS_STRENGTH = sss * (1.0 - bl);
}
