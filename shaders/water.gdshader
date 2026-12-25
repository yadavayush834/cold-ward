shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// ankle deep, dirty, and nearly a mirror. Rings run out from every step and every shot; blood hangs in it
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 ring[16];         // x, z, age, strength
uniform vec4 blood[12];        // x, z, radius, amount
uniform float t = 0.0;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wp.xz, g = vec2(0.0);
	for (int i = 0; i < 16; i++) {
		if (ring[i].z > 5.0) continue;
		vec2 d = p - ring[i].xy; float l = length(d), a = ring[i].z, front = a * 0.85;
		float w = exp(-pow((l - front) * 7.0, 2.0)) * exp(-a * 1.25) * ring[i].w / (1.0 + l * 1.5);
		g += d / max(l, 0.02) * cos((l - front) * 46.0) * w;
	}
	vec2 n1 = texture(noise, p * 0.23 + t * vec2(0.010, 0.006)).ra - 0.5, n2 = texture(noise, p * 0.61 - t * vec2(0.013, 0.017)).ar - 0.5;
	g += (n1 + n2) * 0.030;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-g.x, 1.0, -g.y)), 0.0)).xyz);
	float scum = texture(noise, p * 0.31 + 0.3).r * 0.6 + texture(noise, p * 1.7).a * 0.4; float s = smoothstep(0.56, 0.70, scum);
	vec3 c = mix(vec3(0.0085, 0.0095, 0.0080), vec3(0.030, 0.026, 0.018), s);
	float b = 0.0; for (int i = 0; i < 12; i++) { float l = distance(p, blood[i].xy) + (texture(noise, p * 1.3).r - 0.5) * 0.5; b = max(b, smoothstep(blood[i].z, blood[i].z * 0.15, l) * blood[i].w); }
	c = mix(c, vec3(0.085, 0.0022, 0.0016), b * 0.9);
	ALBEDO = c; ROUGHNESS = 0.03 + 0.25 * s; SPECULAR = 0.55; METALLIC = 0.0;
}
