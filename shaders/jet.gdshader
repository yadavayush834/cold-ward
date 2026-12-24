shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, shadows_disabled;
// blood in mid air: starts as a solid sheet, tears into strings and beads as it ages (COLOR.a runs 1 to 0)
uniform sampler2D a : source_color, filter_linear_mipmap;
uniform sampler2D n : filter_linear_mipmap;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
varying float id;
void vertex() { id = float(INSTANCE_ID) * 0.37; }
void fragment() {
	vec4 t = texture(a, UV); float d = texture(noise, UV * 0.8 + id).r * 0.65 + texture(noise, UV * 2.7 + id).a * 0.35;
	float age = 1.0 - COLOR.a, al = t.a * smoothstep(age * 1.05 - 0.02, age * 1.05 + 0.10, d + 0.06);
	if (al < 0.02) discard;
	ALBEDO = t.rgb * COLOR.rgb; ALPHA = al; ROUGHNESS = 0.10; SPECULAR = 0.65; EMISSION = t.rgb * 0.03;
	vec3 nm = texture(n, UV).xyz * 2.0 - 1.0; NORMAL = normalize(NORMAL + TANGENT * nm.x * 0.8 + BINORMAL * nm.y * 0.8);
}
