shader_type canvas_item;
// Lapisan kaca CRT murah: tidak membaca layar, aman untuk GPU HP.
uniform float strength = 1.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }
void fragment() {
	vec2 q = UV - 0.5;
	float vig = smoothstep(0.32, 0.85, length(q * vec2(1.0, 0.92)));
	float line = 0.5 + 0.5 * sin(FRAGCOORD.y * 2.1);
	float roll = smoothstep(0.985, 1.0, sin(UV.y * 3.0 - TIME * 0.6));
	float grain = h(floor(FRAGCOORD.xy / 2.0) + fract(TIME) * 91.0);
	COLOR = vec4(vec3(0.03, 0.05, 0.04), clamp(vig * 0.6 + line * 0.06 + grain * 0.07 + roll * 0.05, 0.0, 1.0) * strength);
}
