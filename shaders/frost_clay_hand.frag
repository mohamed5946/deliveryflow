#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 u_res;       // 0, 1: logical width, height of paint rect
uniform vec3 u_handPos;   // 2, 3, 4: (gripX, gripY, handZ) in z=0 world coords
uniform float u_curl;     // 5: 0.0 = relaxed open, 1.0 = plump clenched fist
uniform float u_sway;     // 6: -1.0 .. +1.0 wrist/hand search sway
uniform float u_wiggle;   // 7: finger search wiggle phase
uniform float u_visible;  // 8: 0.0 or 1.0
uniform float u_islandY;  // 9: top anchor Y in world coords
uniform float u_isDark;   // 10: 0.0 = light mode, 1.0 = dark mode

out vec4 fragColor;

float smin(float a, float b, float k) {
  float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

float sdCapsule(vec3 p, vec3 a, vec3 b, float r1, float r2) {
  vec3 pa = p - a;
  vec3 ba = b - a;
  float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h) - mix(r1, r2, h);
}

float sdEllipsoid(vec3 p, vec3 r) {
  float k0 = length(p / r);
  float k1 = length(p / (r * r));
  return k0 * (k0 - 1.0) / k1;
}

mat2 rot2(float a) {
  float c = cos(a);
  float s = sin(a);
  return mat2(c, -s, s, c);
}

float sdFinger(vec3 q, vec3 base, float spread, float l1, float l2, float r, float curl, float wig) {
  float a1 = 0.12 + curl * 1.48 + wig;
  float a2 = a1 + 0.16 + curl * 1.32;
  float sp = spread * (1.0 - curl * 0.78);

  vec3 d1 = vec3(sin(sp) * cos(a1), -cos(sp) * cos(a1), -sin(a1));
  vec3 mid = base + d1 * l1;
  vec3 d2 = vec3(sin(sp * 0.5) * cos(a2), -cos(sp * 0.5) * cos(a2), -sin(a2));
  vec3 tip = mid + d2 * l2;

  float seg1 = sdCapsule(q, base, mid, r * 1.02, r * 0.94);
  float seg2 = sdCapsule(q, mid, tip, r * 0.94, r * 0.84);
  return smin(seg1, seg2, 0.020);
}

float mapHand(vec3 p) {
  float palmZ = u_handPos.z + 0.098;
  vec3 gripCenter = vec3(u_handPos.x, u_handPos.y, palmZ);

  // 1. Silky-smooth continuous tapered forearm descending from top edge to wrist
  vec3 armTop = vec3(0.0, u_islandY + 0.34, 0.125);
  vec3 wristPos = vec3(u_handPos.x * 0.94, u_handPos.y + 0.23, palmZ + 0.008);
  vec3 armMid = mix(armTop, wristPos, 0.50);
  armMid.x = u_handPos.x * 0.38;

  vec3 pArm = p;
  pArm.z = (pArm.z - palmZ) * 1.15 + palmZ;
  float arm1 = sdCapsule(pArm, armTop, armMid, 0.162, 0.140);
  float arm2 = sdCapsule(pArm, armMid, wristPos, 0.140, 0.118);
  float d = smin(arm1, arm2, 0.135);

  // Local hand space centered at knuckle/grip contact point
  vec3 q = (p - gripCenter) / 1.12;
  q.xy = rot2(-u_sway * 0.24) * q.xy;
  q.xz = rot2(-u_sway * 0.16) * q.xz;
  q.yz = rot2(0.06 + u_curl * 0.18) * q.yz;

  // 2. Plump sculpted pillow palm
  float palm = sdEllipsoid(q - vec3(0.0, 0.105, 0.004), vec3(0.148, 0.126, 0.080));
  float knucklePad = sdCapsule(q, vec3(-0.098, 0.026, 0.0), vec3(0.098, 0.026, 0.0), 0.056, 0.056);
  palm = smin(palm, knucklePad, 0.052);
  float thenar = sdEllipsoid(q - vec3(0.102, 0.080, -0.004), vec3(0.070, 0.066, 0.056));
  palm = smin(palm, thenar, 0.048);

  d = smin(d, palm * 1.12, 0.082);

  // 3. Four plump close-together fingers (Pinky -> Ring -> Middle -> Index)
  float w = u_wiggle;
  float c = u_curl;
  float w0 = w > 0.0 ? sin(w * 12.0 + 0.0) * 0.16 * (1.0 - c) : 0.0;
  float w1 = w > 0.0 ? sin(w * 12.0 + 1.1) * 0.16 * (1.0 - c) : 0.0;
  float w2 = w > 0.0 ? sin(w * 12.0 + 2.2) * 0.16 * (1.0 - c) : 0.0;
  float w3 = w > 0.0 ? sin(w * 12.0 + 3.3) * 0.16 * (1.0 - c) : 0.0;

  float fPinky  = sdFinger(q, vec3(-0.105, 0.020, 0.002), -0.17, 0.072, 0.060, 0.033, clamp(c * 1.08, 0.0, 1.0), w0);
  float fRing   = sdFinger(q, vec3(-0.036, 0.004, 0.005), -0.05, 0.090, 0.070, 0.036, clamp(c * 1.05, 0.0, 1.0), w1);
  float fMiddle = sdFinger(q, vec3( 0.036, 0.002, 0.005),  0.04, 0.096, 0.074, 0.037, clamp(c * 1.02, 0.0, 1.0), w2);
  float fIndex  = sdFinger(q, vec3( 0.105, 0.016, 0.002),  0.15, 0.086, 0.068, 0.035, c, w3);

  d = smin(d, fPinky  * 1.12, 0.020);
  d = smin(d, fRing   * 1.12, 0.020);
  d = smin(d, fMiddle * 1.12, 0.020);
  d = smin(d, fIndex  * 1.12, 0.020);

  // 4. Chubby Thumb on viewer's RIGHT side
  vec3 tBase = vec3(0.126, 0.082, -0.005);
  float tAngZ = mix(0.84, 0.08, c);
  float tAngX = mix(0.08, 1.08, c);
  vec3 td1 = vec3(sin(tAngZ) * cos(tAngX), -cos(tAngZ) * cos(tAngX), -sin(tAngX));
  vec3 tMid = tBase + td1 * 0.078;
  vec3 td2 = vec3(sin(tAngZ * 0.58) * cos(tAngX + 0.45 * c), -cos(tAngZ * 0.58) * cos(tAngX + 0.45 * c), -sin(tAngX + 0.45 * c));
  vec3 tTip = tMid + td2 * 0.062;
  float thumb = smin(
    sdCapsule(q, tBase, tMid, 0.039, 0.037),
    sdCapsule(q, tMid, tTip, 0.037, 0.032),
    0.022
  );
  d = smin(d, thumb * 1.12, 0.032);

  return d;
}

vec3 calcNormal(vec3 p) {
  vec2 e = vec2(0.0025, -0.0025);
  return normalize(
    e.xyy * mapHand(p + e.xyy) +
    e.yyx * mapHand(p + e.yyx) +
    e.yxy * mapHand(p + e.yxy) +
    e.xxx * mapHand(p + e.xxx)
  );
}

float calcAO(vec3 pos, vec3 nor) {
  float occ = 0.0;
  float sca = 1.0;
  for (int i = 0; i < 4; i++) {
    float h = 0.015 + 0.042 * float(i);
    float d = mapHand(pos + h * nor);
    occ += (h - d) * sca;
    sca *= 0.72;
  }
  return clamp(1.0 - 2.6 * occ, 0.25, 1.0);
}

float calcPlaneShadow(vec3 ro, vec3 rd) {
  float res = 1.0;
  float t = 0.012;
  for (int i = 0; i < 18; i++) {
    vec3 p = ro + rd * t;
    float h = mapHand(p);
    if (h < 0.001) return 0.0;
    res = min(res, 7.5 * h / t);
    t += clamp(h, 0.018, 0.09);
    if (t > 0.95) break;
  }
  return clamp(res, 0.0, 1.0);
}

void main() {
  if (u_visible < 0.5) {
    fragColor = vec4(0.0);
    return;
  }

  // FlutterFragCoord() has y=0 at TOP; map to uv.y = +1 at TOP, -1 at BOTTOM
  vec2 fc = FlutterFragCoord().xy;
  vec2 uv = vec2(
    (fc.x / u_res.x) * 2.0 - 1.0,
    1.0 - (fc.y / u_res.y) * 2.0
  );
  uv.x *= u_res.x / u_res.y;

  if (uv.y > u_islandY + 0.02) {
    fragColor = vec4(0.0);
    return;
  }

  if (abs(uv.x - u_handPos.x * 0.75) > 0.68 || uv.y < u_handPos.y - 0.40) {
    fragColor = vec4(0.0);
    return;
  }

  vec3 ro = vec3(0.0, 0.0, 3.2);
  vec3 rd = normalize(vec3(uv, -3.2));
  vec3 lightDir = normalize(vec3(-0.18, 0.24, 0.95));

  float t = 2.55;
  float hit = 0.0;
  for (int i = 0; i < 40; i++) {
    vec3 p = ro + rd * t;
    float d = mapHand(p);
    if (d < 0.0018) {
      hit = 1.0;
      break;
    }
    t += d * 0.92;
    if (t > 3.24) break;
  }

  if (hit > 0.5) {
    vec3 p = ro + rd * t;
    vec3 n = calcNormal(p);
    vec3 v = -rd;

    float diff = max(dot(n, lightDir), 0.0);
    float fill = max(dot(n, normalize(vec3(0.65, -0.35, 0.65))), 0.0);
    float rim = pow(1.0 - max(dot(n, v), 0.0), 2.6);
    vec3 hVec = normalize(lightDir + v);
    float spec = pow(max(dot(n, hVec), 0.0), 22.0);
    float ao = calcAO(p, n);

    vec3 deepBlue = mix(vec3(0.035, 0.105, 0.360), vec3(0.060, 0.160, 0.480), u_isDark);
    vec3 baseBlue = mix(vec3(0.135, 0.365, 0.910), vec3(0.220, 0.490, 0.980), u_isDark);
    vec3 skyRim   = vec3(0.580, 0.810, 1.000);

    vec3 col = mix(deepBlue, baseBlue, 0.22 + 0.78 * pow(diff, 1.15));
    col += baseBlue * fill * 0.18;
    col *= mix(0.42, 1.0, ao);
    col += skyRim * rim * 0.36 * ao;
    col += vec3(0.90, 0.96, 1.0) * spec * 0.28 * ao;

    float topFade = smoothstep(u_islandY + 0.02, u_islandY - 0.04, uv.y);
    fragColor = vec4(col * topFade, topFade);
    return;
  }

  // Real 3D raymarched shadow cast onto z = 0 page plane
  vec3 planePos = vec3(uv, 0.0);
  float sh = calcPlaneShadow(planePos, lightDir);
  float shadowStrength = (1.0 - sh);
  if (shadowStrength > 0.004) {
    float proximity = 1.0 - clamp(u_handPos.z / 0.18, 0.0, 1.0);
    float alpha = shadowStrength * (0.20 + 0.18 * proximity);
    float topFade = smoothstep(u_islandY + 0.02, u_islandY - 0.05, uv.y);
    alpha *= topFade;
    vec3 shCol = mix(vec3(0.08, 0.20, 0.52), vec3(0.01, 0.03, 0.10), u_isDark);
    fragColor = vec4(shCol * alpha, alpha);
  } else {
    fragColor = vec4(0.0);
  }
}
