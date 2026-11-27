// Workshop live wallpaper: the still image, gently animated in one pass.
//   - drift: slow zoom/pan (cover-fit, never shows an edge)
//   - cape: a stepped horizontal ripple inside one rectangle of the image (weighted so the
//     top stays put and the bottom edge moves most), e.g. a cloak in the wind
//   - effect: 1 sweep (soft light band), 2 haze (drifting fog), 3 stars (twinkle in dark
//     areas), 4 embers (rising sparks), 5 fireflies (wandering glowing motes)
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float t;          // seconds (advances only while running)
    float effect;     // see above; 0 = none
    float itemAspect; // width / height of the screen
    float imgAspect;  // width / height of the image
    float intensity;  // 0..1
    float drift;      // 0 or 1
    float capePhase;  // stepped phase for the cape
    float capeAmp;    // max displacement in image width units (0 = no cape)
    vec4 cape;        // x, y, w, h of the cape box in image UV
    vec4 tint;        // effect colour (theme accent)
};
layout(binding = 1) uniform sampler2D src;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 4; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
    return v;
}
// sparse points on a moving grid: returns glow strength at uv
float sparks(vec2 uv, vec2 grid, vec2 vel, float density, float size, float seed) {
    vec2 p = uv * grid + vel * t;
    vec2 cell = floor(p);
    float glow = 0.0;
    for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
        vec2 c = cell + vec2(dx, dy);
        float r = hash(c + seed);
        if (r > density) continue;
        vec2 jitter = vec2(hash(c + 1.7 + seed), hash(c + 3.1 + seed));
        jitter += 0.25 * vec2(sin(t * (0.6 + r) + r * 40.0), cos(t * (0.5 + r) + r * 20.0));
        float d = length((p - c - jitter) / grid * vec2(itemAspect, 1.0));
        float pulse = 0.55 + 0.45 * sin(t * (1.0 + 2.0 * r) + r * 60.0);
        glow += pulse * smoothstep(size, 0.0, d);
    }
    return glow;
}

void main() {
    vec2 uv = qt_TexCoord0;
    // cover fit: map screen UV to image UV
    vec2 iuv = uv;
    if (imgAspect > itemAspect) iuv.x = 0.5 + (uv.x - 0.5) * itemAspect / imgAspect;
    else iuv.y = 0.5 + (uv.y - 0.5) * imgAspect / itemAspect;
    // slow drift: 4 % zoom, small elliptical pan (stays inside the image)
    if (drift > 0.5) {
        float z = 1.04;
        vec2 o = 0.009 * vec2(sin(t * 0.045), cos(t * 0.034));
        iuv = 0.5 + (iuv - 0.5) / z + o;
    }
    // cape: horizontal ripple inside the box
    if (capeAmp > 0.0) {
        vec2 l = (iuv - cape.xy) / cape.zw;
        if (l.x > 0.0 && l.x < 1.0 && l.y > 0.0 && l.y < 1.0) {
            // most movement at the hem and the trailing (left) edge; the right side, where a
            // held object usually is, stays nearly still
            float w = smoothstep(0.12, 1.0, l.y) * smoothstep(0.0, 0.12, l.x) * (1.0 - smoothstep(0.35, 0.75, l.x));
            w *= 1.0 - smoothstep(0.9, 1.0, l.y);   // fade out just below the hem: no seam
            float wave = 0.55 * sin(capePhase + l.y * 7.0) + 0.35 * sin(capePhase * 1.7 + l.y * 13.0 + 1.3) + 0.45;
            iuv.x += capeAmp * w * wave;
        }
    }
    vec4 col = texture(src, iuv);
    float k = intensity;
    float lum = dot(col.rgb, vec3(0.299, 0.587, 0.114));

    if (effect > 0.5 && effect < 1.5) {          // sweep
        float x = uv.x * itemAspect * 0.6 + uv.y * 0.5;
        float pos = mod(t * 0.06, 2.6) - 0.6;
        float band = exp(-pow((x - pos * itemAspect * 0.6) * 3.0, 2.0));
        col.rgb += tint.rgb * band * 0.07 * k;
    } else if (effect > 1.5 && effect < 2.5) {   // haze
        float h = fbm(uv * vec2(itemAspect, 1.0) * 2.2 + vec2(t * 0.02, t * 0.006));
        col.rgb = mix(col.rgb, tint.rgb, smoothstep(0.45, 0.9, h) * 0.12 * k);
    } else if (effect > 2.5 && effect < 3.5) {   // stars
        float s = sparks(uv, vec2(110.0 * itemAspect, 110.0), vec2(0.0), 0.06, 0.0016, 7.0);
        col.rgb += tint.rgb * s * (1.0 - smoothstep(0.12, 0.35, lum)) * 0.9 * k;
    } else if (effect > 3.5 && effect < 4.5) {   // embers
        float e = sparks(uv, vec2(34.0 * itemAspect, 34.0), vec2(0.15, 1.1), 0.12, 0.0035, 3.0);
        col.rgb += tint.rgb * e * 0.85 * k;
    } else if (effect > 4.5) {                   // fireflies
        float f = sparks(uv, vec2(26.0 * itemAspect, 26.0), vec2(0.08, -0.12), 0.07, 0.0042, 11.0);
        col.rgb += tint.rgb * f * 0.8 * k;
    }
    fragColor = vec4(col.rgb, 1.0) * qt_Opacity;
}
