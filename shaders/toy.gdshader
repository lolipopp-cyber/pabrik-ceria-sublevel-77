shader_type spatial;
// Bahan maskot: COLOR.r = slot warna, COLOR.g = AO pahatan, COLOR.b = bahan (kain, vinil, logam, nyala)
uniform vec4 pal[12] : source_color;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float dirt = 0.4;
uniform float hurt = 0.0;
uniform vec2 offset;
global uniform vec3 uv_pos;
global uniform vec3 uv_dir;
global uniform float uv_power;
varying vec3 opos;
varying vec3 onrm;
varying vec3 wpos;
varying flat vec3 base;
varying flat float kind;
varying float ao;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	ao = COLOR.g;
	kind = floor(COLOR.b * 7.0 + 0.5);
	base = pal[int(COLOR.r * 15.0 + 0.5)].rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 tri(vec3 p, vec3 w) {
	return texture(noise_tex, p.zy + offset).rgb * w.x + texture(noise_tex, p.xz + offset).rgb * w.y + texture(noise_tex, p.xy + offset).rgb * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(onrm)), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec3 a = tri(opos * 2.3, w);
	vec3 b = tri(opos * 9.0, w);
	float occ = mix(0.25, 1.0, smoothstep(0.15, 0.95, ao));
	vec3 n = normalize(NORMAL);
	float rim = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);
	vec3 col = base;
	if (kind < 0.5) {  // kain flanel: serat, tepi berbulu, memudar di bagian menonjol
		col *= 0.78 + 0.44 * b.g;
		col = mix(col, col * 1.25 + 0.015, smoothstep(0.5, 0.8, a.r) * 0.5);
		col += base * rim * 0.55;
		ROUGHNESS = 1.0;
		SPECULAR = 0.1;
	} else if (kind < 1.5) {  // vinil: licin dengan gores
		col *= 0.92 + 0.16 * a.r;
		ROUGHNESS = mix(0.32, 0.7, b.g);
		SPECULAR = 0.5;
	} else {
		col *= 0.7 + 0.6 * b.r;
		ROUGHNESS = mix(0.35, 0.75, a.g);
		METALLIC = 0.55;
	}
	if (kind > 2.5) {
		ALBEDO = base * 0.4;
		EMISSION = base * 1.7;
	} else {
		// kotoran mengendap di lipatan dan sebagai noda, bukan bercak acak di seluruh badan
		float fold = (1.0 - smoothstep(0.35, 0.95, ao)) * 0.75;
		float stain = smoothstep(0.74 - dirt * 0.22, 0.9 - dirt * 0.18, a.r) * 0.6;
		float g = clamp(fold * (0.4 + dirt) + stain, 0.0, 0.85);
		col = mix(col, vec3(0.045, 0.03, 0.02) + col * 0.22, g);
		ALBEDO = mix(col * occ, vec3(0.5, 0.8, 1.0), hurt * 0.5);
		vec3 d = wpos - uv_pos;
		float dist = length(d);
		float cone = smoothstep(0.86, 0.95, dot(d / max(dist, 0.01), uv_dir)) * uv_power * clamp(1.0 - dist / 16.0, 0.0, 1.0);
		// noda berpendar di bawah Senter UV
		EMISSION = vec3(0.12, 0.85, 0.6) * smoothstep(0.62, 0.7, a.r) * cone * 0.55 + vec3(0.3, 0.7, 1.0) * hurt * b.g * 0.6;
	}
}
