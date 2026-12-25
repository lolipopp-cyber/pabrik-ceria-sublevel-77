shader_type spatial;
// COLOR.rgb = cat dasar (sRGB), COLOR.a < 0.5 = bagian menyala (mata)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float rust = 0.5;
uniform float crack = 0.5;
uniform float eye_gain = 1.6;
uniform float hurt = 0.0;
uniform vec2 offset;
global uniform vec3 uv_pos;
global uniform vec3 uv_dir;
global uniform float uv_power;
varying vec3 opos;
varying vec3 onrm;
varying vec3 wpos;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy + offset).rgb * w.x + texture(noise_tex, p.xz + offset).rgb * w.y + texture(noise_tex, p.xy + offset).rgb * w.z;
}

void fragment() {
	vec3 base = pow(COLOR.rgb, vec3(1.75));
	if (COLOR.a < 0.5) {
		ALBEDO = base * 0.3;
		EMISSION = base * eye_gain;
		ROUGHNESS = 0.3;
	} else {
		vec3 w = pow(abs(normalize(onrm)), vec3(4.0));
		w /= w.x + w.y + w.z;
		vec3 a = tri(opos * 1.7, w);
		vec3 b = tri(opos * 5.0, w);
		float r = smoothstep(0.80 - rust * 0.33, 0.90 - rust * 0.33, a.r * 0.7 + b.g * 0.3);
		float c = clamp(b.b + a.b, 0.0, 1.0) * crack;
		vec3 rc = mix(vec3(0.06, 0.03, 0.018), vec3(0.22, 0.10, 0.045), b.g);
		vec3 col = mix(base * (0.6 + 0.55 * b.r), rc, r);
		col *= 1.0 - 0.85 * c;
		ALBEDO = mix(col, vec3(0.5, 0.8, 1.0), hurt * 0.5);
		ROUGHNESS = mix(0.42, 0.95, r);
		METALLIC = 0.1;
		SPECULAR = 0.5;
		// retakan berpendar di bawah Senter UV
		vec3 d = wpos - uv_pos;
		float dist = length(d);
		float cone = smoothstep(0.86, 0.95, dot(d / max(dist, 0.01), uv_dir)) * uv_power * clamp(1.0 - dist / 16.0, 0.0, 1.0);
		EMISSION = vec3(0.2, 0.95, 0.75) * c * cone * 1.4 + vec3(0.3, 0.7, 1.0) * hurt * b.g * 0.6;
	}
}
