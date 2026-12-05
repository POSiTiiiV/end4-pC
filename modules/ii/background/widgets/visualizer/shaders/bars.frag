#version 440
// The original "bars" visualizer in one pass: rounded-top bars, height from cava's levels
// (interpolated across the bars and softened with their neighbours), colour from low to high.
// Build: /usr/lib/qt6/bin/qsb --glsl "100es,120,150,300es" --hlsl 50 --msl 12 -o bars.frag.qsb bars.frag
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 resolution;
    float bandCount;
    float barWidth;
    float barSpacing;
    float maxBarHeight;
    vec4 colLow;
    vec4 colHigh;
    vec4 b0; vec4 b1; vec4 b2; vec4 b3; vec4 b4; vec4 b5; vec4 b6;
    vec4 b7; vec4 b8; vec4 b9; vec4 b10; vec4 b11; vec4 b12;
};

float band(int i) {
    i = clamp(i, 0, int(bandCount) - 1);
    int k = i / 4; int c = i - k * 4;
    vec4 v = k == 0 ? b0 : k == 1 ? b1 : k == 2 ? b2 : k == 3 ? b3 : k == 4 ? b4 : k == 5 ? b5 : k == 6 ? b6
           : k == 7 ? b7 : k == 8 ? b8 : k == 9 ? b9 : k == 10 ? b10 : k == 11 ? b11 : b12;
    return c == 0 ? v.x : c == 1 ? v.y : c == 2 ? v.z : v.w;
}

// level (0..1) at bar `idx` of `count`, mapped onto the bands
float levelAt(float idx, float count) {
    float rel = clamp(idx, 0.0, count - 1.0) / max(count - 1.0, 1.0) * (bandCount - 1.0);
    float lo = floor(rel);
    return mix(band(int(lo)), band(int(lo) + 1), rel - lo);
}

void main() {
    float step = barWidth + barSpacing;
    float count = max(1.0, floor(resolution.x / step));
    float left = (resolution.x - (count * step - barSpacing)) * 0.5;
    float x = qt_TexCoord0.x * resolution.x - left;
    float idx = floor(x / step);
    float inBar = x - idx * step;
    if (idx < 0.0 || idx >= count || inBar > barWidth || bandCount < 1.0) { fragColor = vec4(0.0); return; }

    float v = levelAt(idx - 1.0, count) * 0.2 + levelAt(idx, count) * 0.6 + levelAt(idx + 1.0, count) * 0.2;
    float h = max(barWidth, v * maxBarHeight);
    float y = (1.0 - qt_TexCoord0.y) * resolution.y;   // from the bottom
    float r = barWidth * 0.5;
    float d = y <= h - r ? -1.0 : length(vec2(inBar - r, y - (h - r))) - r;   // rounded top
    float alpha = 1.0 - smoothstep(-0.5, 0.5, d);
    if (y > h + 1.0) alpha = 0.0;
    vec4 col = mix(colLow, colHigh, clamp(h / maxBarHeight, 0.0, 1.0));
    fragColor = vec4(col.rgb, 1.0) * col.a * alpha * qt_Opacity;
}
