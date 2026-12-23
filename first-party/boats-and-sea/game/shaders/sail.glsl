// A sail in the wind: a flat cloth that fills to one side, luffs when it
// points too near the wind, and shortens as it is reefed.
//
// Three.js vertex form, so any engine that takes it can use it. The cloth
// lies in its own space as shapes.luau cuts it: y up its front edge from
// its foot, z back along the foot; or, hung from a yard (cut.w below 0),
// x across and y down from the yard.
uniform vec4 edge; // front at the foot, front at the head, back at the foot, back at the head
uniform vec4 cut;  // height, rise of the foot's back, rise of the head's back, belly (below 0: across)
uniform vec4 middle; // the cloth's middle, which the engine draws it about
uniform vec4 wind; // how full (below 0 to port), how hard it flaps, where in its flapping, how much is set

void main() {
	csm_Position = position;
	if (abs(cut.x) > 0.001) {
		bool across = cut.w < 0.0;
		vec3 here = position + middle.xyz;
		float along = across ? here.x : here.z;
		// Where on the cloth this corner is, found from its place.
		float u = 0.5;
		float v = here.y / cut.x;
		for (int i = 0; i < 4; i++) {
			float front = mix(edge.x, edge.y, v);
			float wide = mix(edge.z, edge.w, v) - front;
			u = (along - front) / max(wide, 0.02);
			v = (here.y - u * cut.y) / (cut.x + u * (cut.z - cut.y));
		}
		u = clamp(u, 0.0, 1.0);
		v = clamp(v, 0.0, 1.0);
		// Reefed, the foot is rolled away and the rest comes down to the boom,
		// or is drawn up to the yard.
		float set = clamp(wind.w, 0.02, 1.0);
		float w = across ? v * set : 1.0 - set + v * set;
		float front = mix(edge.x, edge.y, w);
		float wide = mix(edge.z, edge.w, w) - front;
		float up = w * cut.x + u * mix(cut.y, cut.z, w) - (across ? 0.0 : (1.0 - set) * cut.x);
		// Deepest a little forward of the middle, held at the spars.
		float round_ = across ? 4.0 * u * (1.0 - u) : 4.2 * pow(u, 0.8) * (1.0 - u) * 0.94;
		float held = across ? sin(3.14159 * (0.15 + 0.6 * v)) : 0.35 + 0.65 * sin(3.14159 * clamp(v * 0.85 + 0.1, 0.0, 1.0));
		float deep = abs(cut.w) * wide * round_ * held * wind.x;
		float free = across ? v : u;
		deep += wind.y * wide * 0.07 * free * sin(free * 8.0 + v * 4.0 - time * 13.0 + wind.z);
		deep += wind.y * wide * 0.03 * free * sin(free * 17.0 - v * 9.0 - time * 21.0 + wind.z * 2.0);
		along = front + u * wide;
		csm_Position = (across ? vec3(along, up, here.z - deep) : vec3(here.x + deep, up, along)) - middle.xyz;
	}
}
