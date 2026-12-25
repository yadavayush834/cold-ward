shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform sampler2D drops : filter_linear_mipmap, repeat_disable;
uniform float hurt = 0.0; uniform float low = 0.0; uniform float lens = 0.0; uniform float black = 1.0; uniform float ads = 0.0; uniform float t = 0.0; uniform float gamma = 1.0; uniform float ring = 0.0; uniform float sick = 0.0;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
// blood on the lens: far too close to be in focus, so each splash is averaged over a small disc
float splash(vec2 p) {
	float s = 0.0;
	for (int i = 0; i < 12; i++) { float k = float(i) + 0.5, n = k * 2.39996; s += textureLod(drops, p + vec2(cos(n), sin(n)) * sqrt(k / 12.0) * 0.030, 3.5).a; }
	return s / 12.0;
}
float lens_at(vec2 q) {
	return max(splash((q - vec2(0.18, 0.80)) * 1.05 + 0.5), max(splash((q.yx - vec2(0.26, 1.62)) * 1.25 + 0.5), splash((vec2(-q.x, q.y) + vec2(1.05, -1.02)) * 0.9 + 0.5)));
}
void fragment() {
	vec2 uv = SCREEN_UV, c = uv - 0.5; float asp = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, r2 = dot(c, c);
	vec2 q = vec2(uv.x * asp, uv.y); float a = texture(noise, q * 1.7).r, b = texture(noise, q * 6.3 + 0.3).r; // blood thrown on the lens
	float m = 0.0;
	if (lens > 0.004) m = smoothstep(0.06, 0.80, lens_at(q)) * smoothstep(0.0, 0.5, lens) * smoothstep(0.02, 0.16, r2);
	vec2 ca = c * (0.0016 + r2 * 0.0060 + hurt * 0.012 + ring * 0.0025 + sick * 0.006);
	// the gas: the edges of things will not keep still
	vec2 u = uv + (vec2(texture(noise, q * 0.9 + t * 0.021).r, texture(noise, q.yx * 0.9 - t * 0.017).a) - 0.5) * sick * 0.012 * smoothstep(0.0, 0.30, r2);
	vec3 col = vec3(texture(screen, u - ca).r, texture(screen, u).g, texture(screen, u + ca).b);
	float l = dot(col, vec3(0.3, 0.59, 0.11)); col = mix(col, vec3(l) * vec3(1.05, 0.96, 0.94), low * 0.65);
	col = mix(col, vec3(0.17, 0.004, 0.003) * (0.35 + l * 2.2), m * 0.80);
	float v = smoothstep(0.92, 0.22, length(c * vec2(1.0, 0.92)) * (1.0 + low * 0.35 + ads * 0.22)); col *= mix(0.22, 1.0, v);
	float e = smoothstep(0.24, 0.72, length(c) + (b - 0.5) * 0.18); col = mix(col, vec3(0.20, 0.006, 0.004), e * clamp(hurt * 0.95 + low * (0.35 + 0.18 * sin(t * 6.5)), 0.0, 0.92));
	float g = h(floor(FRAGCOORD.xy) * 0.731 + fract(t * 7.13) * 91.7) - 0.5; col += g * 0.050 * (1.0 - l * 0.65);
	col = pow(max(col, 0.0), vec3(1.0 / gamma)); COLOR = vec4(col * (1.0 - black), 1.0);
}
