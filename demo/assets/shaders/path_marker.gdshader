
shader_type spatial;

render_mode blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, unshaded;

uniform vec4 marker_color : source_color = vec4(0.1, 1.0, 0.3, 1.0);

uniform float glow_strength = 3.0;
uniform float pulse_speed = 2.0;
uniform float rotation_speed = 1.0;
uniform float wave_speed = 0.5;

uniform float ring_count = 3.0;
uniform float ring_spacing = 0.12;
uniform float ring_width = 0.012;
uniform float base_radius = 0.15;

uniform float segment_count = 4.0;


// Calculates the opacity mask of a ring.
float ring_mask(float distance_to_ring, float width) {
    return 1.0 - smoothstep(
        width,
        width + fwidth(distance_to_ring) * 1.5,
        distance_to_ring
    );
}


void fragment() {
    vec2 p = UV - vec2(0.5);

    float radius = length(p);
    float angle = atan(p.y, p.x);

    vec3 color = marker_color.rgb;
    float alpha = 0.0;
    float glow = 0.0;

    // Pulsating central core.
    float pulse = 0.5 + 0.5 * sin(TIME * pulse_speed);

    float core_radius = base_radius * (
        0.65 + pulse * 0.12
    );

    float core = 1.0 - smoothstep(
        core_radius * 0.65,
        core_radius,
        radius
    );

    color += marker_color.rgb * core;
    alpha = max(alpha, core);

    // Concentric rings.
    for (int i = 0; i < int(ring_count); i++) {
        float ring_radius = base_radius
            + float(i) * ring_spacing;

        float ring = ring_mask(
            abs(radius - ring_radius),
            ring_width
        );

        color += marker_color.rgb * ring * 1.5;
        alpha = max(alpha, ring * 0.9);
        glow += ring;
    }

    // Rotating glowing segments.
    float rotating_angle = mod(
        angle + TIME * rotation_speed,
        TAU
    );

    float segment_angle = TAU / max(segment_count, 1.0);

    float segment_position = mod(
        rotating_angle,
        segment_angle
    );

    float segment_distance = min(
        segment_position,
        segment_angle - segment_position
    );

    float segment_mask = 1.0 - smoothstep(
        0.025,
        0.07,
        segment_distance
    );

    float outer_radius = base_radius
        + (ring_count - 1.0) * ring_spacing
        + ring_spacing * 0.5;

    float outer_ring = ring_mask(
        abs(radius - outer_radius),
        ring_width * 1.8
    );

    float rotating_segments = segment_mask * outer_ring;

    color += marker_color.rgb * rotating_segments * 2.0;
    alpha = max(alpha, rotating_segments);

    // Expanding pulse waves.
    float wave_phase = fract(TIME * wave_speed);

    float wave_radius = base_radius
        + wave_phase * ring_spacing * 2.5;

    float wave = ring_mask(
        abs(radius - wave_radius),
        ring_width * 1.5
    );

    wave *= 1.0 - wave_phase;

    color += marker_color.rgb * wave * 2.0;
    alpha = max(alpha, wave * 0.8);
    glow += wave;

    // Outer glow.
    float glow_radius = base_radius
        + ring_count * ring_spacing;

    float glow_falloff = 1.0 - smoothstep(
        glow_radius * 0.65,
        0.5,
        radius
    );

    glow += glow_falloff * 0.2;

    ALBEDO = color;
    EMISSION = color * glow_strength * (1.0 + glow);
    ALPHA = clamp(alpha, 0.0, 1.0);
}
