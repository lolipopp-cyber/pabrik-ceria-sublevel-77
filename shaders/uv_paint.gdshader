shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
global uniform vec3 uv_pos;
global uniform vec3 uv_dir;
global uniform float uv_power;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 d = wpos - uv_pos;
	float dist = length(d);
	float cone = smoothstep(0.84, 0.95, dot(d / max(dist, 0.01), uv_dir)) * uv_power * clamp(1.0 - dist / 15.0, 0.0, 1.0);
	ALBEDO = vec3(0.25, 1.0, 0.62) * 1.5;
	ALPHA = texture(tex, UV).a * cone;
}
