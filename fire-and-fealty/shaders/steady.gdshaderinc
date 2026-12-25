// Two ways of reading a swatch. `tex` has one swatch to a layer, each with its smaller copies: see MeshKit.dress.

// Which of the smaller copies to use in the distance. Below zero is sharper but starts to twinkle, above is calmer but blurs.
const float CALM = 0.0;

// Blocky and crisp up close, blended in the distance. Inside a texel the colour is flat, and along the line between
// two texels there is a blend exactly one pixel wide, so the line slides instead of hopping from pixel to pixel.
vec4 steady(sampler2DArray tex, vec2 uv, float layer) {
	vec2 size = vec2(textureSize(tex, 0).xy);
	vec2 p = uv * size;
	vec2 pixel = clamp(fwidth(p), vec2(0.0001), vec2(1.0));   // how many texels one pixel covers
	vec2 line = floor(p + 0.5);
	p = line + clamp((p - line) / pixel, -0.5, 0.5);
	// Not textureGrad: some drivers ignore the slopes it is given once anisotropic filtering is on.
	return texture(tex, vec3(p / size, layer), CALM);
}

// One texel from one of the smaller copies, with no blending of any kind.
vec4 blocky(sampler2DArray tex, vec2 uv, float layer) {
	vec2 size = vec2(textureSize(tex, 0).xy);
	vec2 dx = dFdx(uv) * size;
	vec2 dy = dFdy(uv) * size;
	float copy = clamp(floor(0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 0.0001)) + 0.85), 0.0, log2(size.x));
	size = floor(size / exp2(copy) + 0.5);
	return textureLod(tex, vec3((floor(uv * size) + 0.5) / size, layer), copy);
}
