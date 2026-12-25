shader_type spatial;
render_mode unshaded;
// kind 0: television static, 1: heart monitor, 2: dead desktop
uniform int kind = 0;
uniform float on = 1.0;
uniform float t = 0.0;
varying vec3 op;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { op = VERTEX; }
void fragment() {
	vec2 u = UV; vec3 c = vec3(0.004);
	if (kind == 0) {
		vec2 q = floor(op.xy * vec2(210.0, 210.0) + op.zz * vec2(210.0, 0.0)); float n = h(q + floor(t * 24.0) * 7.13);
		float bar = smoothstep(0.35, 0.0, abs(fract(op.y * 1.4 - t * 0.23) - 0.5)); float roll = h(vec2(floor(t * 11.0), 2.0));
		c = vec3(0.60, 0.72, 0.86) * (n * n * (0.6 + 0.5 * bar) + 0.05) * (0.8 + 0.35 * roll);
	} else if (kind == 1) {
		float x = (op.x + op.z) * 14.0, sweep = fract(t * 0.35); float yy = op.y * 26.0; vec3 g = vec3(0.05, 1.0, 0.22);
		for (int i = 0; i < 3; i++) { float y0 = fract(yy * 0.5) * 3.0 - float(i) - 0.5; float w = (i == 0 ? 0.03 : 0.05) * sin(x * 9.0 + float(i) * 2.0 + t) ; float l = smoothstep(0.10, 0.02, abs(y0 - w)); c += l * (i == 0 ? g : (i == 1 ? vec3(0.1, 0.55, 1.0) : vec3(1.0, 0.8, 0.1))) * 0.55; }
		c += vec3(0.0, 0.012, 0.010); c *= 0.75 + 0.25 * sin(t * 6.0);
	}
	ALBEDO = c * on * 1.6;
}
