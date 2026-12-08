
shader_type spatial;

render_mode blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, unshaded;

uniform vec4 ribbon_color : source_color = vec4(0.05, 0.45, 1.0, 0.28);
uniform vec4 arrow_color : source_color = vec4(0.3, 0.85, 1.0, 0.95);

uniform float arrow_spacing = 3.0;
uniform float glow_strength = 2.5;

// Arrow movement speed along the route.
// 0.0 means that the arrows remain stationary.
uniform float arrow_speed = 0.0;

// Arrow line thickness.
uniform float arrow_thickness = 0.035;


// Calculates the distance from a point to a line segment.
float segment_distance(
    vec2 p,
    vec2 a,
    vec2 b
) {
    vec2 pa = p - a;
    vec2 ba = b - a;

    float h = clamp(
        dot(pa, ba) / dot(ba, ba),
        0.0,
        1.0
    );

    return length(pa - ba * h);
}


void fragment() {

    // Coordinate along the route.
    float along = UV.x - TIME * arrow_speed;

    // Position within the repeating arrow segment.
    float repeat_pos = fract(along / max(arrow_spacing, 0.001));

    // Coordinate across the ribbon.
    float across = UV.y;

    vec2 p = vec2(repeat_pos, across);

    // The arrow points along the positive U direction.
    vec2 arrow_a = vec2(0.20, 0.18);
    vec2 arrow_b = vec2(0.80, 0.50);
    vec2 arrow_c = vec2(0.20, 0.82);

    float d1 = segment_distance(p, arrow_a, arrow_b);
    float d2 = segment_distance(p, arrow_c, arrow_b);

    float distance_to_arrow = min(d1, d2);

    float arrow_mask = 1.0 - smoothstep(
        arrow_thickness,
        arrow_thickness * 1.8,
        distance_to_arrow
    );

    // Base ribbon color.
    vec3 color = ribbon_color.rgb;

    // Blend the arrows over the ribbon.
    color = mix(
        color,
        arrow_color.rgb,
        arrow_mask
    );

    float alpha = mix(
        ribbon_color.a,
        arrow_color.a,
        arrow_mask
    );

    ALBEDO = color;
    EMISSION = color * glow_strength;
    ALPHA = alpha;
}
