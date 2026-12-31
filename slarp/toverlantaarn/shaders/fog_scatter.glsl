// Volumetric fog: the density of every froxel, and the light that it scatters towards the
// camera. That light is the sun and one sampled point light, each with a shadow ray, and
// the indirect light of fog_indirect.comp. Temporal reprojection smooths the noise.

// Scale height of the fog in metres, above the ground: the sky above it stays clear.
const float FOG_SCALE_HEIGHT = 9.0;
// How much of the light is scattered towards the camera. Isotropic scattering would be a
// quarter; less keeps the night black between the lamps.
const float SCATTERING = 0.14;
// The same for the indirect light, of which isotropic scattering would send on all.
const float INDIRECT_SCATTERING = 0.5;
// Sand has a much higher albedo than a drop of fog, so it is this much brighter.
const float SAND_SCATTERING = 3.0;

float noise_3d(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(position_hash(i), position_hash(i + vec3(1, 0, 0)), f.x), mix(position_hash(i + vec3(0, 1, 0)), position_hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(position_hash(i + vec3(0, 0, 1)), position_hash(i + vec3(1, 0, 1)), f.x), mix(position_hash(i + vec3(0, 1, 1)), position_hash(i + vec3(1)), f.x), f.y), f.z);
}
// The Henyey-Greenstein phase function, normalised to 1 for isotropic scattering.
float phase_hg(float cosine, float g) { return (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * cosine, 0.001), 1.5); }

// The fog on a bog: its density here, its colour and what it emits. It lies low, laps in
// and out along the edge of the bog, and parts around who wades in it.
float bog_fog(vec3 position, float camera_dist, out vec3 colour, out vec3 emission) {
	colour = vec3(1.0);
	emission = vec3(0.0);
	for (uint i = 0u; i < F.bog_count; i++) {
		Bog b = BogBuffer(F.bogs).at[i];
		vec3 map = b.bog_from_world * vec4(position, 1.0);
		if (map.y > b.top * 1.6 || map.y < -1.0 || any(lessThan(map.xz, vec2(0.0))) || any(greaterThan(map.xz, vec2(1.0)))) {
			continue;
		}
		float inland = textureLod(sampler2D(textures[uint(b.bog)], samplers[LINEAR_CLAMP]), map.xz, 0.0).r * b.bog_metres - b.bog_margin;
		if (inland <= 0.0) {
			continue;
		}
		vec2 twist = vec2(0.0);
		float parted = 0.0, stirred = 0.0;
		for (uint k = 0u; k < F.wake_count; k++) {
			Wake w = WakeBuffer(F.wakes).at[k];
			vec2 wake = w.tail - w.head, from_head = position.xz - w.head;
			float along_wake = clamp(dot(from_head, wake) / max(dot(wake, wake), 0.0001), 0.0, 1.0);
			vec2 away = from_head - wake * along_wake;
			float d = length(away) / b.stir_reach;
			float strength = w.strength * (1.0 - along_wake) * b.stir_amount;
			float near = exp(-d * d * 1.6) * strength;
			parted = max(parted, exp(-d * d * 7.0) * strength);
			stirred = max(stirred, near * smoothstep(0.15, 0.6, d));
			twist += vec2(-away.y, away.x) * near * (1.6 + 0.5 * sin(F.time * 1.3 + d * 3.0));
		}
		vec2 p = (position.xz + twist - b.drift * F.time) / b.veil_size;
		float time = F.time * b.veil_speed;
		float slow = noise_3d(vec3(p * 2.2, time * 0.05 + map.y * 0.5));
		float fine = noise_3d(vec3(p * vec2(5.5, 8.0) + (slow - 0.5) * 2.0, map.y * 2.2 / b.top + time * 0.11));
		float crest = 1.0 - abs(fine * 2.0 - 1.0);
		crest = smoothstep(0.35, 1.0, crest);
		float shore = smoothstep(0.0, b.edge, inland - (1.0 - slow) * b.edge * 0.6);
		// Its top swells and sinks with the folds.
		float high = b.top * (0.45 + 0.75 * slow + 0.25 * crest);
		float body = (1.0 - smoothstep(high * 0.55, high, max(map.y, 0.0))) * (0.25 + 0.75 * smoothstep(0.25, 0.7, slow) + 0.6 * crest * crest);
		float density = b.thickness * 0.6 / b.top * body * shore * (1.0 - 0.85 * parted) * mix(0.12, 1.0, smoothstep(b.clear_near * 0.25, b.clear_near, camera_dist));
		float wander = noise_3d(vec3(position.xz * 0.35 + time * vec2(0.09, -0.07), 3.0)) * noise_3d(vec3(position.zx * 0.6 - time * vec2(0.08, 0.1), 8.0));
		float wisp = smoothstep(0.24, 0.6, wander) * b.wisps * 3.0;
		colour = mix(b.deep, b.colour, clamp(map.y / b.top, 0.0, 1.0));
		emission = b.glow_colour * b.glow * (0.15 + 0.4 * body + 0.35 * crest + wisp + stirred * 5.0);
		return density;
	}
	return 0.0;
}

// Airborne sand, from what fog_indirect.comp found upwind.
float airborne_sand(vec3 position, float upwind) {
	Hour hour = HOUR;
	if (upwind <= 0.0 || hour.sand <= 0.0 || hour.wind <= 0.0) {
		return 0.0;
	}
	float gust = wind_at(position.xz, F.time) / hour.wind;
	vec2 p = along_wind(position.xz) - vec2(F.time * hour.wind * 0.9, 0.0);
	float rags = noise_3d(vec3(p.x * 0.28, position.y * 1.1, p.y * 0.9)) * 0.6 + noise_3d(vec3(p.x * 0.8, position.y * 2.3, p.y * 2.1) + 4.0) * 0.4;
	return hour.sand * upwind * 0.3 * smoothstep(0.3, 0.75, rags) * smoothstep(0.4, 1.5, gust);
}

void light_froxel(ivec3 at, vec3 size, bool known, vec4 history) {
	seed_rng(uvec2(at.x + at.z * 211, at.y + at.z * 97), 6u);
	vec3 jitter = vec3(blue_noise(uvec2(at.xy) + uvec2(at.z * 23, at.z * 41), 7u), 0.0);
	jitter.z = fract(jitter.x + jitter.y * 1.618 + 0.37 * float(at.z));
	vec3 uvw = (vec3(at) + jitter) / size;
	float depth = fog_depth(uvw.z);
	vec3 camera_ray = view_ray(uvw.xy);
	vec3 position = F.camera_pos + camera_ray * depth;
	vec3 dir = normalize(camera_ray);

	Hour hour = HOUR;
	// Ground fog, in slow banks that drift. It lies on the smoothed ground, so it is deep and
	// thick in a ditch and hardly there on a dike.
	float above_ground = position.y - mist_level(position.xz);
	vec3 drift = position + vec3(F.time * 0.22, F.time * 0.02, F.time * 0.1);
	float banks = noise_3d(drift * vec3(0.09, 0.3, 0.09)) * 0.6 + noise_3d(drift * vec3(0.27, 0.7, 0.27) + 5.0) * 0.4;
	float layer = clamp(exp2(-1.6 * (above_ground - hour.ground_mist_height * 0.25 - (banks - 0.5) * hour.ground_mist_height)), 0.0, 1.0);
	float pooled = 1.0 + 1.5 * clamp(-above_ground, 0.0, 2.0);
	float ground = hour.ground_mist * layer * pooled * smoothstep(0.15, 0.75, banks) * 1.2;
	float air = hour.mist * (0.6 + 0.8 * noise_3d(drift * 0.05 + 9.0)) * exp(-max(above_ground, 0.0) / FOG_SCALE_HEIGHT);
	vec3 bog_colour, bog_emission;
	float bog = bog_fog(position, depth * length(camera_ray), bog_colour, bog_emission);
	vec4 around = textureLod(sampler3D(textures_3d[F.fog_indirect], samplers[LINEAR_CLAMP]), uvw, 0.0);
	float blown = airborne_sand(position, around.a);
	float density = air + ground + bog + blown;
	vec3 colour = (hour.mist_colour * air + hour.ground_mist_colour * ground + bog_colour * bog + hour.sand_colour * SAND_SCATTERING * blown) / max(density, 0.00001);

	// Fog scatters mostly forward. Sand scatters more evenly.
	float forward = hour.mist_forward * mix(1.0, 0.25, blown / max(density, 0.00001));

	// The tint of the hour is that of the sky in it. By a lamp a drop of fog is white, or amber
	// light on blue fog turns olive. Sand and the bog keep their own colour.
	vec3 by_lamp = mix(colour, vec3(luminance(colour)), (air + ground) / max(density, 0.00001));

	vec3 light = vec3(0.0), lamps = vec3(0.0);
	if (hour.sun_energy > 0.0 && sun_visible(position, rand2())) {
		light += sun_light(position) * hour.mist_glow * phase_hg(dot(dir, F.sun_dir), forward) * SCATTERING;
	}
	PointLight l;
	float weight;
	if (sample_light(position, vec3(0.0), true, rand(), l, weight) && light_visible(position, l, rand2())) {
		vec3 to = l.position - position;
		float dist = length(to);
		lamps += min(l.colour * attenuation(max(dist, 0.35), l) * l.fog * weight * phase_hg(dot(dir, to / dist), forward * 0.6) * SCATTERING, vec3(12.0));
	}
	light += around.rgb * hour.bounce * INDIRECT_SCATTERING;
	vec4 current = vec4((light * colour + lamps * by_lamp) * density + bog_emission * bog, density);

	if (known) {
		current = mix(history, current, F.economy == 0u ? 0.06 : 0.12);
	}
	imageStore(images_3d[F.fog_scattering], at, current);
}

void main() {
	vec3 size = FOG_SIZE;
	int last = last_slice(ivec2(gl_GlobalInvocationID.xy), size);
	for (int i = 0; i < 4; i++) {
		ivec3 at = froxel_at(i);
		if (any(greaterThanEqual(at, ivec3(size)))) {
			continue;
		}
		if (at.z > last) {
			imageStore(images_3d[F.fog_scattering], at, vec4(0.0, 0.0, 0.0, UNLIT));
			continue;
		}
		vec3 prev_uvw;
		vec4 history = vec4(0.0);
		bool known = froxel_prev_uvw(at, size, prev_uvw);
		if (known) {
			history = textureLod(sampler3D(textures_3d[F.prev_fog_scattering], samplers[LINEAR_CLAMP]), prev_uvw, 0.0);
			known = history.a >= 0.0;
		}
		if (known && i > 0 && F.economy != 0u) {
			imageStore(images_3d[F.fog_scattering], at, history);
		} else {
			light_froxel(at, size, known, history);
		}
	}
}
