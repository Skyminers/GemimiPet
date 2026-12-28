/// Metal source of the tail, detached-part and character passes, compiled at launch.
enum Live2DShaders {
    static let source = #"""
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    struct TailVertex {
        float2 position;
        float2 uv;
    };

    struct DetachedPartUniforms {
        float neckPivotX;
        float neckPivotY;
        float headTiltAngle;
        float bodyVertOffset;
        float partPivotX;
        float partPivotY;
        float partAngle;
        float parallaxX;
        float parallaxY;
        float nightAmbient;
        float partAlpha;
        float spineX;
        float spineY;
        float perpX;
        float perpY;
        float tipBend;
        float scaleAlong;
        float scaleAcross;
    };

    struct CharacterUniforms {
        float time;
        float headTiltAngle;
        float bodyPressY;
        float shoulderBreathY;
        float ahogeWhipY;
        float lookX;
        float lookY;
        float pendulumX;
        float tapStrikeL;
        float tapStrikeR;
        float earTwitchL;
        float earTwitchR;
        float keyGlow;
        float holoOpen;
        float holoFileWeight;
        float holoAnalysisWeight;
        float holoTerminalWeight;
        float holoSuccessFlash;
        float holoGlitchAlert;
        float faceOverlayActive;
        float eyeScaleL;
        float eyeScaleR;
        float useSmilePlane;
        float mouthScaleY;
        float cheekWarmth;
        float isLeftClosedPlate;
        float isRightClosedPlate;
        float nightAmbient;
        float drinkFillLevel;
        float chamomileTeaBlend;
        float wisp0X;
        float wisp0Y;
        float wisp0Alpha;
        float wisp0Kind;
        float wisp1X;
        float wisp1Y;
        float wisp1Alpha;
        float wisp1Kind;
        float wisp2X;
        float wisp2Y;
        float wisp2Alpha;
        float wisp2Kind;
        float headYaw;
        float headPitch;
        float leftTapActive;
        float rightTapActive;
        float useParametricEyeRig;
        float upperLidDropL;
        float upperLidDropR;
        float lowerLidLiftL;
        float lowerLidLiftR;
        float lidSlantL;
        float lidSlantR;
        float browLiftL;
        float browLiftR;
        float browTiltL;
        float browTiltR;
        float pupilScale;
        float mouthSmirk;
        float useDetachedEars;
        float wisp3X;
        float wisp3Y;
        float wisp3Alpha;
        float wisp3Kind;
        float wisp4X;
        float wisp4Y;
        float wisp4Alpha;
        float wisp4Kind;
        float wisp5X;
        float wisp5Y;
        float wisp5Alpha;
        float wisp5Kind;
        float holoSwarmWeight;
        float holoBoostWeight;
        float holoPlanWeight;
        float modeSwarmAura;
        float modeBoostAura;
        float modeGoalAura;
        float modeAwaitingAura;
        float swarmNodeCount;
    };

    // --- PASS 1: 18-Bone Constant-Length Skeletal Cat Tail ---
    vertex VertexOut tailRibbonVertex(
        uint vid [[vertex_id]],
        constant TailVertex* verts [[buffer(0)]]
    ) {
        VertexOut out;
        out.position = float4(verts[vid].position, 0.0, 1.0);
        out.uv = verts[vid].uv;
        return out;
    }

    fragment float4 tailRibbonFragment(
        VertexOut in [[stage_in]],
        texture2d<float> tailTex [[texture(0)]],
        sampler samp [[sampler(0)]]
    ) {
        return tailTex.sample(samp, in.uv);
    }

    // --- PASS 2: Crown-Locked Non-Linear Live2D Cat-Ear Hinge Deformer & Top Ahoge BEHIND Head Crown ---
    fragment float4 detachedPartFragment(
        VertexOut in [[stage_in]],
        texture2d<float> partTex [[texture(0)]],
        sampler samp [[sampler(0)]],
        constant DetachedPartUniforms& p [[buffer(0)]]
    ) {
        if (p.partAlpha <= 0.004) { return float4(0.0); }
        bool isAccessoryLayer = (p.spineY > 0.5);
        // Fast UV bounding-box cull (skips ~80%+ of full-canvas fragments outside the head crown!)
        if (isAccessoryLayer) {
            if (p.scaleAlong <= 0.02 || p.scaleAcross <= 0.02) { return float4(0.0); }
            if (in.uv.y > 0.52 || in.uv.x < 0.14 || in.uv.x > 0.86) { return float4(0.0); }
        } else {
            if (in.uv.y > 0.45) { return float4(0.0); }
            if (p.spineX < -0.1 && in.uv.x > 0.55) { return float4(0.0); }
            if (p.spineX >  0.1 && in.uv.x < 0.45) { return float4(0.0); }
            if (abs(p.spineX) <= 0.1 && (in.uv.y > 0.27 || in.uv.x < 0.32 || in.uv.x > 0.68)) { return float4(0.0); }
        }
        float2 uv = float2(in.uv.x, in.uv.y - p.bodyVertOffset);
        // 1. Inverse neck-pivot head rotation (matches head crown 1:1!)
        float2 neck = float2(p.neckPivotX, p.neckPivotY);
        float cn = cos(p.headTiltAngle);
        float sn = sin(p.headTiltAngle);
        float2 relN = uv - neck;
        float2 headUV = neck + float2(relN.x * cn + relN.y * sn, -relN.x * sn + relN.y * cn);

        // 2. Subtle skull-locked parallax
        headUV -= float2(p.parallaxX, p.parallaxY);
        float2 pivot = float2(p.partPivotX, p.partPivotY);
        float2 relP = headUV - pivot;

        float2 sampleUV;
        float cupShade = 0.0;
        float2 spine = float2(p.spineX, p.spineY);
        if (isAccessoryLayer) {
            // Crisp 100%-opaque mode accessory transform (elastic drop-in & squash/stretch scale, ZERO alpha fade!)
            float cp = cos(p.partAngle);
            float sp = sin(p.partAngle);
            float2 rotRel = float2(relP.x * cp + relP.y * sp, -relP.x * sp + relP.y * cp);
            float2 scaledRel = float2(rotRel.x / max(0.02, p.scaleAcross), rotRel.y / max(0.02, p.scaleAlong));
            sampleUV = pivot + scaledRel;
            if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0) { return float4(0.0); }
        } else if (dot(spine, spine) < 0.1) {
            // Clean rigid pivot rotation (used for top ahoge curl)
            float cp = cos(p.partAngle);
            float sp = sin(p.partAngle);
            sampleUV = pivot + float2(relP.x * cp + relP.y * sp, -relP.x * sp + relP.y * cp);
        } else {
            // TRUE 3D PERSPECTIVE CAT-EAR FOLD & EAR-CUP SWIVEL RIG:
            // Unlike flat 2D windshield-wiper rotation, real kitten ears simultaneously:
            //   1) Pitch & roll outward/downward along the curved skull (`partAngle` + `arcGlide`),
            //   2) Foreshorten ~30% in 3D depth along the ear spine (`scaleAlong -> 0.68`) so the top ridge flattens horizontal,
            //   3) Swivel their 3D ear cone around the spine axis (`sWarped = pow(s, 1 - fold*0.56 + open*0.28)`):
            //      - Folding down/back (`fold -> 1`): sleek purple ear-back ridge rolls FORWARD over the narrowing pink ear cup + soft 3D shadow!
            //      - Listening forward (`open -> 1`): pink inner ear cup & white fluff open WIDE toward the viewer!
            float2 perp = float2(p.perpX, p.perpY);
            float signedLift = (p.spineX < 0.0) ? p.partAngle : -p.partAngle;
            float droop = max(0.0, -signedLift);
            float perk  = max(0.0,  signedLift);
            float fold  = saturate(droop / 0.34);
            float open  = saturate(perk  / 0.21);

            // Subtle anatomical skull-arc glide seating the deeply overpainted ear root flush behind the head crown
            float2 arcGlide = spine * (droop * 0.022 - perk * 0.008) + perp * (droop * 0.014 - perk * 0.006);
            float2 seatedRel = relP + arcGlide;

            // Stage 1: Whole-ear base rotation around skull socket pivot (100% cohesive lower + upper ear!)
            float cp = cos(p.partAngle);
            float sp = sin(p.partAngle);
            float2 rotRel = float2(seatedRel.x * cp + seatedRel.y * sp, -seatedRel.x * sp + seatedRel.y * cp);

            // Stage 2: 3D Depth Pitch Foreshortening + Conical Ear-Cup Swivel + Subtle Plush Tip Follow-Through
            float rotAlong  = dot(rotRel, spine);
            float rotAcross = dot(rotRel, perp);
            float2 sampleRel = rotRel;
            if (fold > 0.005 || open > 0.005 || abs(p.tipBend) > 0.001 || abs(p.scaleAlong - 1.0) > 0.001 || abs(p.scaleAcross - 1.0) > 0.001) {
                float scA = max(0.62, p.scaleAlong);
                float scX = max(0.84, p.scaleAcross);
                float bodyW = smoothstep(-0.028, 0.018, rotAlong);
                float effAlong  = mix(1.0, scA, bodyW);
                float effAcross = mix(1.0, scX, bodyW);

                // 3D depth foreshortening along ear spine (`rotAlong / effAlong`)
                float mappedAlong = rotAlong / effAlong;
                float baseAcross  = rotAcross / effAcross;

                // Boundary-preserving 3D conical ear-cup swivel strictly inside the opaque ear interior:
                // Left & right exact measured interior bounds (keeping dark ink outlines 100% razor-sharp & gap-free!)
                bool isLeftEar = (p.spineX < 0.0);
                float hNorm = clamp(mappedAlong / 0.150, 0.0, 1.0);
                float aLo = isLeftEar ? mix(-0.135, -0.052, hNorm) : mix(-0.110, -0.018, hNorm);
                float aHi = isLeftEar ? mix( 0.066, -0.008, hNorm) : mix( 0.075,  0.000, hNorm);
                float span = max(0.022, aHi - aLo);
                float s = clamp((baseAcross - aLo) / span, 0.0, 1.0);
                float swivelPow = max(0.36, 1.0 - fold * 0.58 + open * 0.30);
                float sWarped = pow(s, swivelPow);
                float rolledAcross = aLo + sWarped * span;
                float insideCone = smoothstep(0.0, 0.012, baseAcross - aLo) * smoothstep(0.0, 0.012, aHi - baseAcross);
                float finalAcross = mix(baseAcross, rolledAcross, bodyW * insideCone);

                // Subtle crisp plush tip follow-through strictly toward the upper half of the ear
                float tipW = pow(smoothstep(0.040, 0.165, mappedAlong), 1.45);
                finalAcross -= p.tipBend * 0.016 * tipW;

                // Soft warm 3D interior fold occlusion inside the closing pink ear cup
                cupShade = fold * (1.0 - smoothstep(0.18, 0.76, s)) * bodyW * insideCone * 0.15;

                sampleRel = spine * mappedAlong + perp * finalAcross;
            }
            sampleUV = pivot + sampleRel;
        }

        float4 col = partTex.sample(samp, sampleUV) * p.partAlpha;
        if (col.a < 0.003) { return float4(0.0); }
        if (cupShade > 0.002) {
            col.rgb *= float3(1.0 - cupShade * 0.65, 1.0 - cupShade * 1.05, 1.0 - cupShade * 0.35);
        }
        if (p.nightAmbient > 0.005) {
            col.rgb = mix(col.rgb, col.rgb * float3(0.90, 0.92, 1.04), p.nightAmbient * 0.34);
        }
        return col;
    }

    // --- PASS 3: 2.5D Multi-Depth Live2D Character + Independent Paws + Parametric Face Rig + 3D Holo ---
    vertex VertexOut live2dVertex(uint vid [[vertex_id]]) {
        const float2 positions[4] = {
            float2(-1.0, -1.0),
            float2( 1.0, -1.0),
            float2(-1.0,  1.0),
            float2( 1.0,  1.0)
        };
        const float2 uvs[4] = {
            float2(0.0, 1.0),
            float2(1.0, 1.0),
            float2(0.0, 0.0),
            float2(1.0, 0.0)
        };
        VertexOut out;
        out.position = float4(positions[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    inline float radialMask(float2 uv, float2 center, float2 radii) {
        float2 d = (uv - center) / radii;
        return saturate(1.0 - dot(d, d));
    }

    inline float sdRoundedBox(float2 p, float2 b, float r) {
        float2 q = abs(p) - b + r;
        return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
    }

    inline float fourPointStarMask(float2 p, float r) {
        float2 a = abs(p) / max(r, 0.0001);
        float star = 1.0 - saturate(pow(a.x, 0.58) + pow(a.y, 0.58));
        return smoothstep(0.0, 0.35, star);
    }

    inline float4 compositeCatStarWisp(float4 baseCol, float2 uv, float2 pos, float alpha, float kind, float time) {
        if (alpha <= 0.004) { return baseCol; }
        float2 d = uv - pos;
        if (abs(d.x) > 0.075 || abs(d.y) > 0.075) { return baseCol; }

        float3 tint;
        float pulseSpeed = 5.2;
        if (kind < 0.5) {
            tint = float3(0.38, 0.94, 1.00); // researchCyan
        } else if (kind < 1.5) {
            tint = float3(1.00, 0.80, 0.36); // browserAmber
        } else if (kind < 2.5) {
            tint = float3(0.98, 0.58, 0.92); // creativePink
        } else if (kind < 3.5) {
            tint = float3(0.78, 0.64, 1.00); // generalViolet
        } else if (kind < 4.5) {
            tint = float3(1.00, 0.86, 0.34); // swarmGold (warm honey-gold swarm starlight!)
            pulseSpeed = 6.4;
        } else {
            tint = float3(1.00, 0.42, 0.38); // urgentCoral (background session alert!)
            pulseSpeed = 9.5;
        }

        float pulse = 0.92 + 0.08 * sin(time * pulseSpeed + kind * 1.9);
        float dist = length(d);

        // 1. Soft spirit halo & trailing stardust wake
        float halo = exp(-dist * 58.0) * 0.52;
        float2 earL = d - float2(-0.011, -0.014);
        float2 earR = d - float2( 0.011, -0.014);
        // Twin tiny cat-ear triangles perched on top of the spirit orb!
        float inEarL = smoothstep(0.010, 0.002, length(earL * float2(1.35, 0.95)) + max(0.0, earL.y * 0.45));
        float inEarR = smoothstep(0.010, 0.002, length(earR * float2(1.35, 0.95)) + max(0.0, earR.y * 0.45));
        float bodyOrb = smoothstep(0.0175 * pulse, 0.007, dist);
        float coreStar = fourPointStarMask(d, 0.019 * pulse);

        float wAlpha = saturate((halo + max(inEarL, inEarR) * 0.72 + bodyOrb * 0.55 + coreStar * 0.85) * alpha);
        if (wAlpha <= 0.001) { return baseCol; }
        float3 wRGB = mix(tint, float3(1.0, 0.99, 1.0), saturate(coreStar * 0.82 + bodyOrb * 0.35)) * wAlpha;
        return float4(wRGB + baseCol.rgb * (1.0 - wAlpha), wAlpha + baseCol.a * (1.0 - wAlpha));
    }

    fragment float4 live2dFragment(
        VertexOut in [[stage_in]],
        texture2d<float> mainTex [[texture(0)]],
        texture2d<float> blinkTex [[texture(1)]],
        texture2d<float> faceTex [[texture(2)]],
        texture2d<float> happyTex [[texture(3)]],
        texture2d<float> irisesTex [[texture(4)]],
        texture2d<float> scleraTex [[texture(5)]],
        texture2d<float> rigMasksTex [[texture(6)]],
        texture2d<float> eyelidSkinTex [[texture(7)]],
        texture2d<float> upperLashTex [[texture(8)]],
        texture2d<float> tapLeftTex [[texture(9)]],
        texture2d<float> tapRightTex [[texture(10)]],
        sampler samp [[sampler(0)]],
        constant CharacterUniforms& u [[buffer(0)]]
    ) {
        float2 uv = in.uv;

        // Rock-solid slanted keyboard anchor: keeps the mechanical keyboard, desk mat & mug 100.0% motionless at ALL times!
        float kbLineV = (516.0 - (uv.x * 640.0 - 200.0) * 0.178) / 640.0;
        float aboveKB = smoothstep(kbLineV - 0.002, kbLineV - 0.028, uv.y);

        // 1. Living Breathing Lift + Cushioned Key-Press Offset (strictly above keyboard line!)
        float upperBodyMask = smoothstep(0.730, 0.580, uv.y) * aboveKB;
        float netVerticalOffset = (u.bodyPressY - u.shoulderBreathY) * upperBodyMask;
        float2 pressedUV = float2(uv.x, uv.y - netVerticalOffset);

        // 2. Pure Euclidean Rigid Rotation around Neck Joint `(0.505, 0.575)` (strictly above keyboard line!)
        float rotWeight = smoothstep(0.715, 0.535, pressedUV.y) * aboveKB;
        float theta = u.headTiltAngle * rotWeight;
        float c = cos(theta);
        float s = sin(theta);
        float2 neckPivot = float2(0.505, 0.575);
        float2 rel = pressedUV - neckPivot;
        float2 sampleUV = neckPivot + float2(rel.x * c + rel.y * s, -rel.x * s + rel.y * c);

        // 3. Cohesive, Anatomically Solid Subtle 2.5D Depth (ZERO rubber-face stretching or deformed hairclip!)
        float4 maskSample = rigMasksTex.sample(samp, sampleUV);
        float backHairMask = maskSample.b;
        float bangsCrown = smoothstep(0.455, 0.340, sampleUV.y) * smoothstep(0.08, 0.18, sampleUV.y)
                         * smoothstep(0.24, 0.36, sampleUV.x) * smoothstep(0.76, 0.64, sampleUV.x);
        float frontBangsMask = bangsCrown * (1.0 - backHairMask);

        // 3a. Back Hair Curtain: gentle natural follow-through + tranquil subtle silk drift
        if (backHairMask > 0.01) {
            float silkWave = sin(u.time * 1.05 + sampleUV.y * 7.0) * 0.0020 + cos(u.time * 0.65 + sampleUV.y * 4.0) * 0.0010;
            sampleUV.x += (u.headYaw * 0.0095 - u.pendulumX * 0.0055 - silkWave) * backHairMask;
            sampleUV.y += u.headPitch * 0.003 * backHairMask;
        }

        // 3b. Gentle Torso Ribcage Breathing (`y in 0.56..0.72`, strictly above keyboard!)
        float torsoBreathMask = smoothstep(0.56, 0.62, sampleUV.y) * smoothstep(0.72, 0.67, sampleUV.y) * (1.0 - backHairMask) * aboveKB;
        if (torsoBreathMask > 0.01) {
            float expandX = 1.0 + u.shoulderBreathY * 2.4 * torsoBreathMask;
            sampleUV.x = 0.512 + (sampleUV.x - 0.512) / expandX - u.headYaw * 0.0025 * torsoBreathMask;
        }

        // 3c. Restrained Cohesive 2.5D Head Perspective Turn (preserves exact anime cheek & hairclip proportions!)
        float headSphere = smoothstep(0.585, 0.485, sampleUV.y) * (1.0 - backHairMask * 0.85);
        if (headSphere > 0.01) {
            float centerBell = saturate(1.0 - pow((sampleUV.x - 0.515) / 0.275, 2.0));
            float depthPush = 0.58 + 0.42 * centerBell;
            sampleUV.x -= u.headYaw * (0.0072 * depthPush + 0.0038 * frontBangsMask) * headSphere;
            sampleUV.y -= u.headPitch * (0.0048 * depthPush + 0.0022 * frontBangsMask) * headSphere;
        }

        // 3d. Fallback Soft Ear & Ahoge Tip Follow-Through (only when NOT using detached Pass 2 ears, e.g. daily poses/pout!)
        if (u.useDetachedEars < 0.5) {
            float ahogeTip = radialMask(sampleUV, float2(0.505, 0.090), float2(0.10, 0.085)) * smoothstep(0.18, 0.04, sampleUV.y);
            sampleUV.x -= u.pendulumX * 0.011 * ahogeTip;
            sampleUV.y -= u.ahogeWhipY * 0.85 * ahogeTip;

            float earTipL = radialMask(sampleUV, float2(0.285, 0.145), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            float earTipR = radialMask(sampleUV, float2(0.685, 0.135), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            sampleUV.x += u.earTwitchL * 0.008 * earTipL;
            sampleUV.y -= (u.earTwitchL * 0.006 + u.ahogeWhipY * 0.40) * earTipL;
            sampleUV.x -= u.earTwitchR * 0.008 * earTipR;
            sampleUV.y -= (u.earTwitchR * 0.006 + u.ahogeWhipY * 0.40) * earTipR;
        }

        // 3e. Star Hairclip Twin-Pendant Secondary Micro-Sway (0.000 cost at rest; gentle jewelry charm swing on head tilt / typing!)
        if (abs(u.pendulumX) > 0.0012 && sampleUV.x > 0.650 && sampleUV.x < 0.762 && sampleUV.y > 0.330 && sampleUV.y < 0.456) {
            float charmSwing1 = clamp(u.pendulumX * 1.45, -0.095, 0.095);
            float cMask1 = smoothstep(0.10, 0.65, radialMask(sampleUV, float2(0.683, 0.360), float2(0.025, 0.030)))
                         * smoothstep(0.332, 0.344, sampleUV.y);
            if (cMask1 > 0.005) {
                float a1 = charmSwing1 * cMask1;
                float2 rel1 = sampleUV - float2(0.683, 0.334);
                sampleUV = float2(0.683, 0.334) + float2(rel1.x * cos(a1) + rel1.y * sin(a1), -rel1.x * sin(a1) + rel1.y * cos(a1));
            }
            float charmSwing2 = clamp(u.pendulumX * 1.70, -0.105, 0.105);
            float cMask2 = smoothstep(0.10, 0.65, radialMask(sampleUV, float2(0.728, 0.418), float2(0.025, 0.034)))
                         * smoothstep(0.387, 0.400, sampleUV.y);
            if (cMask2 > 0.005) {
                float a2 = charmSwing2 * cMask2;
                float2 rel2 = sampleUV - float2(0.728, 0.389);
                sampleUV = float2(0.728, 0.389) + float2(rel2.x * cos(a2) + rel2.y * sin(a2), -rel2.x * sin(a2) + rel2.y * cos(a2));
            }
        }

        // 4. Fallback Micro-Iris Gaze Shift (used on non-parametric expressions like `chinRest` / `pout`)
        float openL = (1.0 - u.isLeftClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleL);
        float openR = (1.0 - u.isRightClosedPlate) * smoothstep(0.22, 0.75, u.eyeScaleR);
        float irisL = radialMask(sampleUV, float2(0.435, 0.456), float2(0.038, 0.036)) * openL;
        float irisR = radialMask(sampleUV, float2(0.612, 0.450), float2(0.036, 0.036)) * openR;
        float irisMask = max(irisL, irisR);
        float2 gazeUV = (u.useParametricEyeRig > 0.5)
            ? sampleUV
            : (sampleUV - float2(u.lookX * 0.0038, u.lookY * 0.0028) * irisMask);

        // 5. Independent Left/Right Authentic Artist Hands (100% solid opaque, ZERO crossfade, ZERO opposite-hand fly-up!)
        //    Split `0.553` (`x=354px`) sits dead-center inside a 28-64px zero-diff gap between the two hands!
        float4 baseCol;
        if (gazeUV.x < 0.553) {
            baseCol = (u.leftTapActive > 0.5) ? tapLeftTex.sample(samp, gazeUV) : mainTex.sample(samp, gazeUV);
        } else {
            baseCol = (u.rightTapActive > 0.5) ? tapRightTex.sample(samp, gazeUV) : mainTex.sample(samp, gazeUV);
        }

        // Fast transparent outer-margin early exit when neither holo screen, wisps, nor mug steam occupy this pixel!
        if (baseCol.a < 0.002 && u.holoOpen <= 0.005
            && (u.wisp0Alpha + u.wisp1Alpha + u.wisp2Alpha) <= 0.005
            && !(abs(uv.x - 0.858) < 0.076 && uv.y > 0.512 && uv.y < 0.748)) {
            return float4(0.0);
        }

        // 7. True Parametric Live2D Face Rig: Hair-Free Eyebrows, Clipped Wide-Range Irises, Studio Tapered Eyelids & Smirk Mouth!
        if (baseCol.a > 0.01 && (u.faceOverlayActive > 0.5 || u.useParametricEyeRig > 0.5 || u.eyeScaleL < 0.995 || u.eyeScaleR < 0.995 || abs(u.mouthScaleY - 1.0) > 0.015)) {
            float2 fEll = (sampleUV - float2(0.525, 0.448)) / float2(0.175, 0.125);
            float fDist = length(fEll);
            if (fDist < 1.05) {
                float fMask = smoothstep(1.05, 0.72, fDist);
                if (sampleUV.x > 0.615 && sampleUV.y < 0.400) {
                    float clipDist = length((sampleUV - float2(0.680, 0.315)) / float2(0.075, 0.085));
                    fMask *= smoothstep(0.84, 1.18, clipDist);
                }

                // Sample ONLY the single committed face expression (ZERO double-expression ghosting!)
                float4 activeFaceCol = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, gazeUV) : baseCol;
                float4 faceRigMask = rigMasksTex.sample(samp, sampleUV);
                // The whole eye socket belongs to the active face; otherwise the idle lash tips ghost through the feathered edge.
                fMask = max(fMask, smoothstep(0.05, 0.45, faceRigMask.g));

                // 7a. Hair-Free Real-Artist Eyebrow Smooth UV Warp (`R` channel strictly at `y <= 0.403`, ZERO fake lines or double brows!)
                if (u.useParametricEyeRig > 0.5 && sampleUV.y <= 0.403) {
                    float browMask = faceRigMask.r;
                    if (browMask > 0.05) {
                        bool isLeftBrow = (sampleUV.x < 0.52);
                        float bLift = isLeftBrow ? u.browLiftL : u.browLiftR;
                        float bTilt = isLeftBrow ? u.browTiltL : u.browTiltR;
                        if (abs(bLift) > 0.04 || abs(bTilt) > 0.04) {
                            float bCX = isLeftBrow ? 0.436 : 0.610;
                            float tiltSign = isLeftBrow ? 1.0 : -1.0;
                            float shiftV = clamp(bLift * 0.0044 - bTilt * tiltSign * (sampleUV.x - bCX) * 0.068, -0.0052, 0.0052);
                            float2 warpedBrowUV = float2(sampleUV.x, sampleUV.y + shiftV);
                            float warpedMask = (warpedBrowUV.y <= 0.401) ? rigMasksTex.sample(samp, warpedBrowUV).r : 0.0;
                            if (warpedMask > 0.35) {
                                float bFill = smoothstep(0.08, 0.55, browMask) * smoothstep(0.35, 0.72, warpedMask);
                                float3 shiftedBrow = mainTex.sample(samp, warpedBrowUV).rgb;
                                activeFaceCol.rgb = mix(activeFaceCol.rgb, shiftedBrow, bFill);
                            }
                        }
                    }
                }

                // 7b. Exact-Original-Color Clipped Irises (`R` channel at `y > 0.406`) — with Natural Lid-Coupled Pupil Descent (ZERO "鬼迷日眼/翻白眼"!)
                if (u.useParametricEyeRig > 0.5 && sampleUV.y > 0.406) {
                    float eyeAp = faceRigMask.r;
                    if (eyeAp > 0.02) {
                        bool isL = (sampleUV.x < 0.52);
                        float2 irisCenter = isL ? float2(0.439, 0.461) : float2(0.613, 0.453);
                        float3 scleraRGB = scleraTex.sample(samp, sampleUV).rgb;

                        // Couple iris smoothly DOWNWARD with lowering upper eyelid (`drowsyFight` / `halfLidded` / blink)
                        // so the dark pupil & sparkling catchlight stay centered in the narrowed eye opening instead of getting swallowed!
                        float eyeSc = isL ? u.eyeScaleL : u.eyeScaleR;
                        float blinkAmt = saturate((1.0 - eyeSc) / 0.84);
                        float rawDrop = isL ? u.upperLidDropL : u.upperLidDropR;
                        float lidDrop = mix(rawDrop, 0.96, blinkAmt);
                        float lidFollowY = lidDrop * 0.0135;

                        // Natural anatomically bounded gaze shift (`±0.0105 X / ±0.0068 Y`) + coupled lid descent + gentle pupil scale!
                        float2 gazeShift = float2(u.lookX * 0.0105, u.lookY * 0.0068 + lidFollowY);
                        float2 shifted = sampleUV - gazeShift;
                        float pScale = clamp(u.pupilScale, 0.92, 1.12);
                        float lidSquishY = 1.0 - lidDrop * 0.14;
                        float2 irisRel = (shifted - irisCenter);
                        float2 irisUV = irisCenter + float2(irisRel.x / pScale, irisRel.y / max(0.75, pScale * lidSquishY));
                        float4 irisSample = irisesTex.sample(samp, irisUV);

                        // Pure artist-exact composite: 100% original vivid ruby-magenta & honey-amber colors preserved verbatim!
                        float3 eyeComposite = scleraRGB * (1.0 - irisSample.a) + irisSample.rgb;
                        activeFaceCol.rgb = mix(activeFaceCol.rgb, eyeComposite, eyeAp);
                    }
                }

                // 7c. Mouth Vertical Articulation + Sly Corner Smirk (`嘴角微勾`)
                float mZone = smoothstep(0.05, 0.50, radialMask(sampleUV, float2(0.537, 0.534), float2(0.052, 0.028)))
                            * smoothstep(0.512, 0.520, sampleUV.y);
                if (mZone > 0.001 && (abs(u.mouthScaleY - 1.0) > 0.015 || abs(u.mouthSmirk) > 0.04)) {
                    float3 chinSkin = mainTex.sample(samp, float2(0.536, 0.552)).rgb;
                    float cornerCurl = u.mouthSmirk * 0.0095 * smoothstep(0.520, 0.564, sampleUV.x);
                    float warpedMV = 0.521 + (sampleUV.y + cornerCurl - 0.521) / max(0.28, u.mouthScaleY);
                    float3 mRGB = chinSkin;
                    if (warpedMV >= 0.512 && warpedMV <= 0.553) {
                        float3 sRGB = (u.faceOverlayActive > 0.5)
                            ? faceTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb
                            : mainTex.sample(samp, float2(sampleUV.x, warpedMV)).rgb;
                        float botFeather = smoothstep(0.553, 0.546, warpedMV);
                        mRGB = mix(chinSkin, sRGB, botFeather);
                    }
                    activeFaceCol.rgb = mix(activeFaceCol.rgb, mRGB, mZone);
                }

                // 7d. Studio Hair-Occluded Parametric Upper/Lower Eyelids + Tapered Cat-Eye Eyelashes + Blink-Bridge (ZERO stray lashes!)
                float eyeSocket = faceRigMask.g;
                float eZoneL = radialMask(sampleUV, float2(0.431, 0.453), float2(0.082, 0.060));
                float eZoneR = radialMask(sampleUV, float2(0.614, 0.446), float2(0.076, 0.058));
                float maxE = max(eZoneL, eZoneR);
                if (maxE > 0.01 || eyeSocket > 0.01) {
                    bool isLeft = (sampleUV.x < 0.52);
                    float isClosedPlate = isLeft ? u.isLeftClosedPlate : u.isRightClosedPlate;
                    float eyeScale = isLeft ? u.eyeScaleL : u.eyeScaleR;
                    float uDrop = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.upperLidDropL : u.upperLidDropR) : 0.0;
                    float lLift = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.lowerLidLiftL : u.lowerLidLiftR) : 0.0;
                    float slant = (u.useParametricEyeRig > 0.5) ? (isLeft ? u.lidSlantL : u.lidSlantR) : 0.0;

                    if (isClosedPlate < 0.5 && (eyeScale < 0.995 || uDrop > 0.015 || lLift > 0.015)) {
                        float4 blinkSample = blinkTex.sample(samp, sampleUV);
                        float4 happySample = happyTex.sample(samp, sampleUV);

                        bool smilePlane = (u.useSmilePlane > 0.5);
                        float eyeCX = isLeft ? 0.436 : 0.608;
                        float eyeRX = isLeft ? 0.056 : 0.053;
                        float closeY = smilePlane ? (isLeft ? 0.4460 : 0.4390) : (isLeft ? 0.4740 : 0.4660);
                        float topOpenY = isLeft ? 0.4210 : 0.4165;
                        float botOpenY = isLeft ? 0.4885 : 0.4815;

                        // UNIFIED LIVE2D REAL-ARTIST WINGED EYELASH DEFORMER:
                        // Uses Hakimi's REAL hand-drawn winged upper eyelash (`upperLashTex`) + spotless healed artist eyelid skin (`eyelidSkinTex`)
                        // across ALL parametric expressions (`neutral`, `halfLidded`, `smugTease`, `drowsyFight`) AND EVERY blink / cross-plate bridge!
                        // `mix(uDrop, 0.96, blinkCloseAmt)` is C∞ smooth & strictly monotonic -> ZERO floating outer lash tips, ZERO straight shader bars, ZERO pop!
                        float blinkCloseAmt = saturate((1.0 - eyeScale) / 0.84);
                        bool useUnifiedParametricBlink = (u.useParametricEyeRig > 0.5);
                        float effUDrop = useUnifiedParametricBlink ? mix(uDrop, 0.96, blinkCloseAmt) : uDrop;

                        // 1) Studio Live2D Real-Eyelash Half-Lid / Drowsy / Smug / Unified Blink (`eyeSocket` covers 100% of outer wings & excludes front bangs!)
                        if (useUnifiedParametricBlink && (effUDrop > 0.010 || lLift > 0.015) && eyeSocket > 0.01) {
                            // UNIFIED LIVE2D REAL-ARTIST WINGED EYELASH DEFORMER (100% PURE GEOMETRIC MOTION — ZERO CROSSFADE!):
                            float eyeCX = isLeft ? 0.436 : 0.612;
                            float eyeRX = isLeft ? 0.056 : 0.054;
                            float nx = (sampleUV.x - eyeCX) / eyeRX;
                            float outerCoord = isLeft ? -nx : nx;
                            float slantDir = isLeft ? 1.0 : -1.0;

                            float openTopY = (isLeft ? 0.434 : 0.422) + 0.0085 * min(1.3, nx * nx);
                            float eyeH = isLeft ? 0.060 : 0.064;
                            // Smile closing curves the lash gently UP into a joyful `^` arch; neutral/nap closing relaxes smoothly into `◡`!
                            float archShape = smilePlane
                                ? (-effUDrop * 0.0085 * (1.0 - min(1.0, nx * nx)))
                                : (effUDrop * 0.0068 * (1.0 - min(1.0, nx * nx)));
                            float wingRelax = effUDrop * (smilePlane ? -0.0018 : 0.0042) * smoothstep(0.40, 1.15, outerCoord);
                            float slantDelta = slant * slantDir * (sampleUV.x - eyeCX) * 0.12 * (1.0 - blinkCloseAmt * 0.75);
                            float dropV = effUDrop * eyeH * (smilePlane ? 0.72 : 0.84) + archShape + wingRelax + slantDelta;
                            float lidCutV = openTopY + dropV;
                            float effLowerLift = max(lLift, smilePlane ? (effUDrop * 0.44) : (effUDrop * 0.14));
                            float lowerEdge = (isLeft ? 0.497 : 0.489) - effLowerLift * eyeH * 0.42;

                            // Layer 0: Clean healed artist eyelid skin & exact side-hair behind outer lash wings
                            float3 composed = eyelidSkinTex.sample(samp, sampleUV).rgb;

                            // Layer 1: Clipped vivid ruby/amber iris + sclera cleanly covered by sweeping eyelid (0% iris at effUDrop -> 1.0!)
                            float belowCut = smoothstep(lidCutV - 0.0022, lidCutV + 0.0018, sampleUV.y);
                            float aboveLower = (effLowerLift > 0.015) ? smoothstep(lowerEdge + 0.0025, lowerEdge - 0.0020, sampleUV.y) : 1.0;
                            float eyeReveal = belowCut * aboveLower * (1.0 - smoothstep(0.88, 0.96, effUDrop));
                            if (eyeReveal > 0.005) {
                                float3 eyeCol = activeFaceCol.rgb;
                                if (faceRigMask.r > 0.05 && sampleUV.y > 0.406) {
                                    float castS = smoothstep(lidCutV + 0.015, lidCutV + 0.001, sampleUV.y)
                                                * smoothstep(1.05, 0.72, abs(nx)) * min(1.0, effUDrop * 2.0);
                                    eyeCol *= float3(1.0 - castS * 0.22, 1.0 - castS * 0.24, 1.0 - castS * 0.20);
                                }
                                composed = mix(composed, eyeCol, eyeReveal);
                            }

                            // Soft cheek-lift lower rim for gentle teasing/smug warmth
                            if (lLift > 0.015 && sampleUV.y > lowerEdge - 0.004) {
                                float rimLine = exp(-pow((sampleUV.y - lowerEdge) / 0.0015, 2.0)) * smoothstep(0.92, 0.42, abs(nx));
                                composed = mix(composed, float3(0.56, 0.36, 0.46), rimLine * 0.24);
                            }

                            // Delicate soft anime eyelid crease gliding above the lowered upper lash
                            float creaseY = lidCutV - 0.022;
                            float creaseMask = exp(-pow((sampleUV.y - creaseY) / 0.0015, 2.0))
                                             * smoothstep(0.82, 0.35, abs(nx))
                                             * smoothstep(0.20, 0.42, effUDrop)
                                             * (1.0 - smoothstep(0.74, 0.90, effUDrop)) * 0.24;
                            composed = mix(composed, float3(0.72, 0.54, 0.62), creaseMask);

                            // Layer 2: REAL artist-drawn winged upper eyelash deformed smoothly down by `dropV` (ZERO alpha crossfade!)
                            float4 lashSample = upperLashTex.sample(samp, float2(sampleUV.x, sampleUV.y - dropV));
                            composed = lashSample.rgb + composed * (1.0 - lashSample.a);

                            // Layer 3: Hair-free `eyeSocket` composite -> front purple bangs stay 100% crisp in front!
                            float sockFill = smoothstep(0.05, 0.45, eyeSocket);
                            activeFaceCol.rgb = mix(activeFaceCol.rgb, composed, sockFill);
                        }

                        // 2) Crisp physical blink-bridge compression for neutral / smile-plane / illustrated cross-plate transitions
                        if (!useUnifiedParametricBlink && eyeScale < 0.995) {
                            float3 eyeRGB;
                            if (eyeScale <= 0.24) {
                                eyeRGB = smilePlane ? happySample.rgb : blinkSample.rgb;
                            } else {
                                float warpedV = closeY + (sampleUV.y - closeY) / eyeScale;
                                float3 cleanSkin = (sampleUV.y < closeY) ? blinkSample.rgb : (smilePlane ? happySample.rgb : activeFaceCol.rgb);
                                eyeRGB = cleanSkin;
                                if (warpedV >= topOpenY && warpedV <= botOpenY) {
                                    float2 wUV = float2(gazeUV.x, warpedV - u.lookY * 0.0024 * irisMask);
                                    float3 wrgb = (u.faceOverlayActive > 0.5) ? faceTex.sample(samp, wUV).rgb : mainTex.sample(samp, wUV).rgb;
                                    float fTop = smoothstep(topOpenY, topOpenY + 0.006, warpedV);
                                    float fBot = smilePlane ? smoothstep(botOpenY, botOpenY - 0.006, warpedV) : 1.0;
                                    eyeRGB = mix(cleanSkin, wrgb, fTop * fBot);
                                }
                            }
                            float eyeW = max(eyeSocket, smoothstep(0.0, 0.22, maxE) * smoothstep(0.012, 0.075, abs(activeFaceCol.r - blinkSample.r) + abs(activeFaceCol.g - blinkSample.g) + abs(activeFaceCol.b - blinkSample.b)));
                            activeFaceCol.rgb = mix(activeFaceCol.rgb, eyeRGB, eyeW);
                        }
                    } else if (isClosedPlate >= 0.5 && eyeScale < 0.995) {
                        // Smooth gentle vertical squeeze for closed-to-closed transitions (`happySmile ^ ^ <-> cozyPeace ◡ ◡`)!
                        float eyeCX = isLeft ? 0.436 : 0.608;
                        float closeY = isLeft ? 0.456 : 0.450;
                        float4 blinkSample = blinkTex.sample(samp, sampleUV);
                        float warpedV = closeY + (sampleUV.y - closeY) / max(0.32, eyeScale);
                        float3 safeSkin = float3(0.996, 0.915, 0.890);
                        float3 squeezedRGB = safeSkin;
                        if (warpedV >= 0.415 && warpedV <= 0.488) {
                            squeezedRGB = (u.faceOverlayActive > 0.5)
                                ? faceTex.sample(samp, float2(sampleUV.x, warpedV)).rgb
                                : blinkSample.rgb;
                        }
                        float sockFill = smoothstep(0.06, 0.44, eyeSocket);
                        activeFaceCol.rgb = mix(activeFaceCol.rgb, squeezedRGB, sockFill * smoothstep(0.070, 0.030, abs(sampleUV.x - eyeCX)));
                    }
                }

                if (u.faceOverlayActive > 0.5) {
                    baseCol = mix(baseCol, activeFaceCol, fMask);
                } else {
                    baseCol.rgb = activeFaceCol.rgb;
                }
            }
        }
        sampleUV = gazeUV;

        // 8. Star Hairclip Mode Aura, Soft Thermal Cheek Warmth, Wet Iris Twinkle & Holographic Cast-Light
        if (baseCol.a >= 0.003) {
            float clipZone = radialMask(sampleUV, float2(0.695, 0.295), float2(0.100, 0.100));
            float sheenSpeed = 0.95 + u.modeBoostAura * 2.2 + u.modeSwarmAura * 0.7;
            float sheenBand = sin((sampleUV.x * 5.5 - sampleUV.y * 3.5) - u.time * sheenSpeed - u.headTiltAngle * 10.0);
            float starClipSheen = pow(saturate(sheenBand), 8.0) * clipZone;
            float3 sheenTint = float3(0.95, 0.88, 1.0) * (starClipSheen * 0.28);

            // Mode-specific living star-hairclip aura (rim-focused so the crystal facets stay razor-sharp!)
            float clipDist = length((sampleUV - float2(0.695, 0.295)) / float2(0.095, 0.095));
            float clipRim = smoothstep(0.32, 0.78, clipDist) * smoothstep(1.22, 0.80, clipDist);
            if (clipRim > 0.01) {
                if (u.modeBoostAura > 0.01) {
                    float turboWave = 0.5 + 0.5 * sin(u.time * 4.2 + sampleUV.x * 16.0 - sampleUV.y * 12.0);
                    float3 turboTint = mix(float3(0.38, 0.96, 1.0), float3(1.0, 0.86, 0.36), turboWave);
                    sheenTint += turboTint * (clipRim * u.modeBoostAura * (0.24 + 0.14 * turboWave));
                }
                if (u.modeSwarmAura > 0.01) {
                    float swarmPulse = 0.65 + 0.35 * sin(u.time * 2.8);
                    sheenTint += float3(1.0, 0.82, 0.34) * (clipRim * u.modeSwarmAura * 0.28 * swarmPulse);
                }
                if (u.modeGoalAura > 0.01) {
                    float goalPulse = 0.60 + 0.40 * sin(u.time * 1.7);
                    sheenTint += float3(0.62, 0.96, 0.72) * (clipRim * u.modeGoalAura * 0.22 * goalPulse);
                }
                if (u.modeAwaitingAura > 0.01) {
                    float waitPulse = 0.55 + 0.45 * sin(u.time * 2.6);
                    sheenTint += float3(1.0, 0.68, 0.86) * (clipRim * u.modeAwaitingAura * 0.26 * waitPulse);
                }
            }

            if (u.cheekWarmth > 0.14) {
                float exAmt = saturate((u.cheekWarmth - 0.10) / 0.85);
                float cheekL = radialMask(sampleUV, float2(0.422, 0.498), float2(0.050, 0.030));
                float cheekR = radialMask(sampleUV, float2(0.618, 0.490), float2(0.046, 0.028));
                float bZone = max(cheekL, cheekR) * (0.93 + 0.07 * sin(u.time * 1.4));
                baseCol.rgb = mix(baseCol.rgb, float3(0.99, 0.60, 0.67) * baseCol.a, bZone * exAmt * 0.18);
            }

            float glintL = radialMask(sampleUV, float2(0.424, 0.444), float2(0.010, 0.009)) * openL;
            float glintR = radialMask(sampleUV, float2(0.603, 0.439), float2(0.009, 0.009)) * openR;
            float twinkle = (0.5 + 0.5 * sin(u.time * (2.2 + u.modeBoostAura * 2.0))) * (0.035 + u.modeBoostAura * 0.035);
            float3 eyeGlint = float3(1.0, 0.99, 1.0) * (max(glintL, glintR) * twinkle);

            float bounceGlowZone = radialMask(sampleUV, float2(0.56, 0.69), float2(0.28, 0.20));
            float3 keyBounceCol = mix(
                mix(float3(0.80, 0.66, 1.0), float3(0.48, 0.96, 1.0), u.modeBoostAura),
                float3(1.0, 0.84, 0.46),
                u.modeSwarmAura
            );
            float3 keyBounceLight = keyBounceCol * ((u.keyGlow + u.modeBoostAura * 0.22) * bounceGlowZone * 0.16);

            float holoFaceMask = radialMask(sampleUV, float2(0.552, 0.505), float2(0.23, 0.16));
            float3 baseHoloCast = float3(0.56, 0.88, 1.0);
            baseHoloCast = mix(baseHoloCast, float3(1.00, 0.84, 0.44), saturate(u.modeSwarmAura));
            baseHoloCast = mix(baseHoloCast, float3(0.42, 0.96, 1.00), saturate(u.modeBoostAura));
            baseHoloCast = mix(baseHoloCast, float3(1.00, 0.72, 0.88), saturate(u.modeAwaitingAura));
            float3 holoCastTint = mix(
                mix(baseHoloCast, float3(0.36, 0.98, 0.76), saturate(u.holoSuccessFlash)),
                float3(1.0, 0.60, 0.30),
                saturate(u.holoGlitchAlert)
            );
            float3 holoFaceLight = holoCastTint * (saturate(u.holoOpen) * holoFaceMask * 0.135);

            // Circadian Late-Night Desk-Lamp Rim + Cool Moonlit Contour & Living Mug Liquid Level / Chamomile Tea
            if (u.nightAmbient > 0.005) {
                float moonShadow = radialMask(sampleUV, float2(0.32, 0.28), float2(0.42, 0.36));
                baseCol.rgb = mix(baseCol.rgb, baseCol.rgb * float3(0.89, 0.91, 1.04), moonShadow * u.nightAmbient * 0.42);
                float deskLampZone = radialMask(sampleUV, float2(0.72, 0.75), float2(0.45, 0.38));
                sheenTint += float3(1.00, 0.78, 0.44) * (deskLampZone * u.nightAmbient * 0.145);
            }

            // Living drink level & midnight golden chamomile tea inside the stationary lavender latte mug
            float mugOval = radialMask(sampleUV, float2(0.8672, 0.7867), float2(0.0525, 0.0215));
            if (mugOval > 0.01) {
                // As drink is sipped (`drinkFillLevel: 1.0 -> 0.25`), reveal warm inner ceramic wall shadow along upper rim
                float sippedAmount = saturate(1.0 - u.drinkFillLevel);
                float rimDropY = 0.766 + sippedAmount * 0.019;
                float exposedInnerWall = smoothstep(rimDropY + 0.005, rimDropY - 0.003, sampleUV.y) * smoothstep(0.0, 0.25, mugOval);
                baseCol.rgb = mix(baseCol.rgb, float3(0.76, 0.70, 0.85) * baseCol.a, exposedInnerWall * sippedAmount * 0.62);

                // After midnight (`chamomileTeaBlend > 0`), warm espresso latte morphs into golden chamomile starlight tea!
                if (u.chamomileTeaBlend > 0.01) {
                    float teaSurface = (1.0 - exposedInnerWall * sippedAmount) * smoothstep(0.05, 0.55, mugOval);
                    float teaRipple = 0.92 + 0.08 * sin(u.time * 2.1 + sampleUV.x * 90.0);
                    float3 teaGold = float3(0.97, 0.78, 0.35) * teaRipple * baseCol.a;
                    baseCol.rgb = mix(baseCol.rgb, teaGold, teaSurface * u.chamomileTeaBlend * 0.56);
                }
            }

            baseCol.rgb = min(baseCol.rgb + (sheenTint + eyeGlint + keyBounceLight + holoFaceLight) * baseCol.a, float3(baseCol.a));
        } else {
            baseCol = float4(0.0);
        }

        // 9. 3D Isometric-Perspective Translucent Holographic Screen Facing Hakimi's 3/4 Gaze (`(0.568, 0.652)`)
        //    - Vertical side edges stand plumb upright (`dx = 0`, matching the keyboard case & mug walls, never tipped/crooked);
        //    - Top & bottom horizontal edges + interior code lines run along `-9.76°` (`slope = -0.172`) strictly parallel
        //      to her mechanical keyboard rows, with subtle 3D perspective depth foreshortening (`1.0 - 0.355 * relS.x`)!
        if (u.holoOpen > 0.004) {
            float open = saturate(u.holoOpen);
            float hoverBob = sin(u.time * 1.35) * 0.0026;
            float2 screenCenter = float2(0.568, 0.652 + hoverBob);
            float2 relS = uv - screenCenter;

            float depthScaleY = max(0.75, 1.0 - 0.355 * relS.x);
            float glitchBand = floor((relS.y + 0.08) * 95.0 + u.time * 18.0);
            float glitchJitter = (u.holoGlitchAlert > 0.01)
                ? (sin(glitchBand * 19.7) * step(0.72, fract(sin(glitchBand * 43.1 + u.time * 9.0) * 157.3)) * 0.011 * u.holoGlitchAlert)
                : 0.0;
            float2 ortho = float2(relS.x + glitchJitter, (relS.y + 0.172 * relS.x) / depthScaleY);

            // Two-stage unfold: crisp isometric beam first (`0..0.36`), then smooth vertical glass expansion (`0.22..1.0`)
            float widthOpen = smoothstep(0.0, 0.36, open);
            float heightOpen = smoothstep(0.22, 1.0, open);
            float2 halfSize = float2(0.182 * max(0.08, widthOpen), 0.075 * max(0.035, heightOpen));
            float cornerR = min(0.018, halfSize.y * 0.62);

            // Soft isometric projection light fan rising from the keyboard top plane into the bottom of the 3D glass
            if (heightOpen > 0.15 && abs(ortho.x) < halfSize.x * 0.84 && ortho.y > halfSize.y && ortho.y < halfSize.y + 0.038) {
                float beamV = 1.0 - saturate((ortho.y - halfSize.y) / 0.038);
                float beamH = 1.0 - pow(abs(ortho.x) / (halfSize.x * 0.84), 2.0);
                float beamA = beamV * beamV * beamH * 0.082 * open;
                float3 beamRGB = float3(0.64, 0.90, 1.0) * beamA;
                baseCol = float4(beamRGB + baseCol.rgb * (1.0 - beamA), beamA + baseCol.a * (1.0 - beamA));
            }

            float dBox = sdRoundedBox(ortho, halfSize, cornerR);
            if (dBox < 0.015) {
                float outerGlow = exp(-max(dBox, 0.0) * 250.0) * (dBox > 0.0 ? 0.15 : 0.0) * open;
                if (outerGlow > 0.001) {
                    float3 haloRGB = float3(0.60, 0.87, 1.0) * outerGlow;
                    baseCol = float4(haloRGB + baseCol.rgb * (1.0 - outerGlow), outerGlow + baseCol.a * (1.0 - outerGlow));
                }
            }

            if (dBox <= 0.0015) {
                float edgeAA = smoothstep(0.0015, -0.0018, dBox);

                // Subtle glass IOR refraction on Hakimi's collar & hands behind the translucent screen
                if (baseCol.a > 0.05) {
                    float2 refractOffset = float2(ortho.x * 0.005, -0.0022);
                    float4 refracted = mainTex.sample(samp, clamp(sampleUV + refractOffset, 0.0, 1.0));
                    baseCol = mix(baseCol, refracted, 0.50 * edgeAA);
                }

                // Normalized local 3D screen coordinates `p in [-1, 1] x [-1, 1]`
                float2 p = ortho / max(halfSize, float2(0.001));

                // 1. Clear Airy Glass Body (morphs smoothly per Antigravity Mode: Swarm Gold, Boost Prismatic, Plan Sapphire, Goal Mint, Awaiting Rose, Success Emerald, Error Amber!)
                float3 modeTop = float3(0.62, 0.92, 1.00);
                float3 modeBot = float3(0.75, 0.66, 1.00);
                modeTop = mix(modeTop, float3(1.00, 0.86, 0.44), saturate(u.modeSwarmAura));
                modeBot = mix(modeBot, float3(0.78, 0.62, 1.00), saturate(u.modeSwarmAura));
                modeTop = mix(modeTop, float3(0.42, 0.96, 1.00), saturate(u.modeBoostAura));
                modeBot = mix(modeBot, float3(1.00, 0.86, 0.46), saturate(u.modeBoostAura));
                modeTop = mix(modeTop, float3(0.52, 0.78, 1.00), saturate(u.holoPlanWeight));
                modeBot = mix(modeBot, float3(0.48, 0.56, 0.98), saturate(u.holoPlanWeight));
                modeTop = mix(modeTop, float3(0.98, 0.88, 0.54), saturate(u.modeGoalAura * 0.75));
                modeBot = mix(modeBot, float3(0.46, 0.88, 0.76), saturate(u.modeGoalAura * 0.75));
                modeTop = mix(modeTop, float3(1.00, 0.76, 0.90), saturate(u.modeAwaitingAura));
                modeBot = mix(modeBot, float3(0.80, 0.68, 1.00), saturate(u.modeAwaitingAura));

                float3 glassTop = mix(
                    mix(modeTop, float3(0.36, 0.98, 0.78), saturate(u.holoSuccessFlash)),
                    float3(1.00, 0.64, 0.32),
                    saturate(u.holoGlitchAlert)
                );
                float3 glassBot = mix(
                    mix(modeBot, float3(0.24, 0.82, 0.74), saturate(u.holoSuccessFlash)),
                    float3(0.95, 0.38, 0.36),
                    saturate(u.holoGlitchAlert)
                );
                float3 glassTint = mix(glassTop, glassBot, saturate(p.y * 0.5 + 0.5));
                float sheenFreq = 0.50 + u.modeBoostAura * 0.95;
                float diagSheen = pow(saturate(1.0 - abs((p.x * 0.60 + p.y * 0.55) - sin(u.time * sheenFreq) * 0.45)), 5.0);
                float glassAlpha = (0.19 + diagSheen * 0.08 + u.modeBoostAura * 0.03) * open;
                float3 accumRGB = glassTint * glassAlpha + float3(1.0) * (diagSheen * 0.06 * open);
                float accumA = glassAlpha;

                // 2. Crisp 3D Specular Rim + Nearer-Edge Glass Thickness Bevel + 4 Luminous Corner Brackets
                float rimMask = smoothstep(-0.0055, -0.0010, dBox);
                float topLit = saturate(0.70 - p.y * 0.35 - p.x * 0.15);
                float rimAlpha = rimMask * (0.34 + 0.34 * topLit) * open;
                accumRGB += mix(float3(0.74, 0.94, 1.0), float3(1.0), topLit) * rimAlpha;
                accumA = saturate(accumA + rimAlpha * 0.65);

                // Subtle double-bevel depth gleam on the nearer viewer-left edge (`p.x ~ -0.94`) selling 3D glass thickness
                float nearThicknessBevel = smoothstep(0.025, 0.0, abs(p.x + 0.945)) * step(abs(p.y), 0.86) * 0.20 * open;
                accumRGB += float3(0.88, 0.97, 1.0) * nearThicknessBevel;
                accumA = saturate(accumA + nearThicknessBevel * 0.35);

                float cornerZone = step(0.78, abs(p.x)) * step(0.68, abs(p.y));
                float cornerBracket = rimMask * cornerZone * 0.42 * open;
                accumRGB += float3(0.88, 0.98, 1.0) * cornerBracket;
                accumA = saturate(accumA + cornerBracket * 0.5);

                // 3. Interior Holographic Graphics in 3D Perspective Space coupled to Hakimi's live eye gaze (`u.lookX`)!
                float contentFade = smoothstep(0.55, 0.92, heightOpen);
                if (contentFade > 0.01) {
                    float headerLine = smoothstep(0.035, 0.0, abs(p.y + 0.66)) * step(abs(p.x), 0.88);
                    accumRGB += float3(0.84, 0.96, 1.0) * (headerLine * 0.20 * contentFade);

                    for (int d = 0; d < 3; d++) {
                        float2 dotPos = float2(0.78 - float(d) * 0.082, -0.78);
                        float dotMask = smoothstep(0.036, 0.015, length((p - dotPos) * float2(2.3, 1.0)));
                        float3 dotCol = (d == 0) ? float3(1.0, 0.88, 0.60) : float3(0.74, 0.94, 1.0);
                        accumRGB += dotCol * (dotMask * 0.46 * contentFade);
                        accumA = saturate(accumA + dotMask * 0.24 * contentFade);
                    }

                    // Live gaze focus cursor on the 3D screen matching where her pupils are sweeping!
                    float2 gazeFocus = float2(clamp((u.lookX - 0.16) * 1.35, -0.74, 0.74), sin(u.time * 0.95) * 0.36);

                    // --- Mode A (`fileInspector`): Scrolling Code Lines + Eye-Coupled Reading Spotlight ---
                    float fileWeight = u.holoFileWeight * contentFade;
                    if (fileWeight > 0.01 && p.y > -0.54 && p.y < 0.84 && abs(p.x) < 0.86) {
                        float scrollY = (p.y + 0.50) * 4.5 + u.time * 0.50;
                        float rowIdx = floor(scrollY);
                        float rowFrac = fract(scrollY);
                        float lineBand = smoothstep(0.18, 0.34, rowFrac) * smoothstep(0.76, 0.60, rowFrac);

                        float h1 = fract(sin(rowIdx * 12.9898 + 1.7) * 43758.5453);
                        float h2 = fract(sin(rowIdx * 78.2330 + 4.3) * 24634.6345);
                        float rightStart = 0.80 - floor(h1 * 3.0) * 0.11;
                        float lineLen = 0.45 + h2 * 0.92;
                        float leftEnd = rightStart - lineLen;

                        float gapCenter = rightStart - lineLen * (0.35 + 0.25 * h1);
                        float tokenGap = smoothstep(0.025, 0.055, abs(p.x - gapCenter));
                        float inToken = smoothstep(leftEnd - 0.03, leftEnd + 0.02, p.x)
                                      * smoothstep(rightStart + 0.03, rightStart - 0.02, p.x)
                                      * tokenGap;

                        float gazeDist = length((p - gazeFocus) * float2(0.85, 2.2));
                        float gazeGlow = exp(-gazeDist * gazeDist * 3.2);

                        float3 tokenTint = (h2 > 0.66)
                            ? float3(1.00, 0.90, 0.66)
                            : ((h1 > 0.5) ? float3(0.70, 0.95, 1.00) : float3(0.85, 0.77, 1.00));
                        float tokenAlpha = lineBand * inToken * (0.32 + gazeGlow * 0.42) * fileWeight;
                        accumRGB += tokenTint * tokenAlpha;
                        accumA = saturate(accumA + tokenAlpha * 0.52);

                        float scanBar = exp(-pow((p.y - gazeFocus.y) / 0.15, 2.0)) * 0.09 * fileWeight * step(abs(p.x), 0.84);
                        accumRGB += float3(0.96, 0.94, 1.0) * scanBar;
                    }

                    // --- Mode B (`deepAnalysis`): Centered Star-Prism Reticle + Symmetric Spectrum Bars ---
                    float anaWeight = u.holoAnalysisWeight * contentFade;
                    if (anaWeight > 0.01 && p.y > -0.54 && p.y < 0.84) {
                        float2 orbP = (p - float2(0.42, 0.16)) * float2(2.4, 1.0);
                        float orbDist = length(orbP);
                        float ring = smoothstep(0.045, 0.010, abs(orbDist - (0.44 + 0.04 * sin(u.time * 1.8))));
                        float star = fourPointStarMask(orbP, 0.34 + 0.05 * sin(u.time * 2.2));
                        float prismGlow = (ring * 0.40 + star * 0.60) * anaWeight;
                        accumRGB += mix(float3(0.70, 0.94, 1.0), float3(1.0, 0.90, 0.68), star) * prismGlow;
                        accumA = saturate(accumA + prismGlow * 0.42);

                        for (int b = 0; b < 4; b++) {
                            float by = -0.32 + float(b) * 0.30;
                            float bBand = smoothstep(0.09, 0.03, abs(p.y - by));
                            float bLen = 0.42 + 0.34 * (0.5 + 0.5 * sin(u.time * 1.9 + float(b) * 1.3));
                            float inBar = smoothstep(-0.78, -0.74, p.x) * smoothstep(-0.76 + bLen, -0.80 + bLen, p.x);
                            float barA = bBand * inBar * 0.42 * anaWeight;
                            accumRGB += ((b % 2 == 0) ? float3(0.70, 0.94, 1.0) : float3(0.85, 0.75, 1.0)) * barA;
                            accumA = saturate(accumA + barA * 0.42);
                        }
                    }

                    // --- Mode C (`terminalMatrix`): Live Oscilloscope Pulse Wave + Vertical Build Matrix Bars ---
                    float termWeight = u.holoTerminalWeight * contentFade;
                    if (termWeight > 0.01 && p.y > -0.54 && p.y < 0.84 && abs(p.x) < 0.86) {
                        float waveFreq = (u.holoGlitchAlert > 0.2) ? 14.0 : 8.5;
                        float waveY = 0.06 + sin(p.x * waveFreq - u.time * 5.6) * cos(p.x * 2.3 + u.time * 1.7) * (0.28 + 0.12 * u.holoGlitchAlert);
                        float oscGlow = exp(-abs(p.y - waveY) * 16.0) * 0.56 * termWeight;
                        float3 oscColor = mix(
                            mix(float3(0.44, 0.96, 0.92), float3(0.32, 1.00, 0.72), saturate(u.holoSuccessFlash)),
                            float3(1.00, 0.58, 0.26),
                            saturate(u.holoGlitchAlert)
                        );
                        accumRGB += oscColor * oscGlow;
                        accumA = saturate(accumA + oscGlow * 0.48);

                        // 6 subtle animated build-matrix columns along bottom half
                        float colCoord = (p.x + 0.78) / 1.56 * 6.0;
                        float colIdx = floor(colCoord);
                        float colFrac = fract(colCoord);
                        if (colIdx >= 0.0 && colIdx < 6.0) {
                            float colMask = smoothstep(0.12, 0.24, colFrac) * smoothstep(0.88, 0.76, colFrac);
                            float barTop = 0.74 - (0.25 + 0.48 * (0.5 + 0.5 * sin(u.time * 3.1 + colIdx * 1.45)));
                            float inCol = colMask * smoothstep(barTop - 0.04, barTop + 0.04, p.y) * smoothstep(0.82, 0.76, p.y);
                            float colA = inCol * 0.30 * termWeight;
                            accumRGB += oscColor * colA;
                            accumA = saturate(accumA + colA * 0.35);
                        }
                    }

                    // --- Mode D (`swarmNetwork`): Hexagonal Swarm Constellation Network (`/swarm`) ---
                    float swarmW = u.holoSwarmWeight * contentFade;
                    if (swarmW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.90) {
                        float2 netCenter = float2(0.0, 0.14);
                        float2 q = (p - netCenter) * float2(1.0, 1.0);
                        // Central honey-gold coordinator star
                        float hubStar = fourPointStarMask(q * float2(2.3, 1.0), 0.24 + 0.03 * sin(u.time * 3.0));
                        accumRGB += float3(1.00, 0.88, 0.42) * (hubStar * 0.72 * swarmW);
                        accumA = saturate(accumA + hubStar * 0.46 * swarmW);

                        float activeNodes = clamp(u.swarmNodeCount, 2.0, 6.0);
                        for (int n = 0; n < 6; n++) {
                            float ang = float(n) * 1.0471975 + u.time * 0.28;
                            float2 nodeP = netCenter + float2(cos(ang) * 0.56, sin(ang) * 0.42);
                            // Constellation link line from hub to node with traveling data-packet pulse
                            float2 seg = nodeP - netCenter;
                            float segLen2 = max(0.0001, dot(seg, seg));
                            float proj = clamp(dot(p - netCenter, seg) / segLen2, 0.0, 1.0);
                            float2 closest = netCenter + seg * proj;
                            float lineD = length((p - closest) * float2(1.0, 2.1));
                            float isLit = (float(n) < activeNodes) ? 1.0 : 0.28;
                            float packet = exp(-pow((proj - fract(u.time * 0.65 + float(n) * 0.17)) / 0.14, 2.0));
                            float lineGlow = smoothstep(0.032, 0.006, lineD) * (0.24 + 0.46 * packet) * isLit * swarmW;
                            float3 nodeCol = (n % 3 == 0)
                                ? float3(1.00, 0.86, 0.40)
                                : ((n % 3 == 1) ? float3(0.46, 0.95, 1.00) : float3(0.98, 0.66, 0.94));
                            accumRGB += nodeCol * lineGlow;
                            accumA = saturate(accumA + lineGlow * 0.34);

                            float nd = length((p - nodeP) * float2(1.0, 2.15));
                            float nodeCore = smoothstep(0.115, 0.038, nd) * isLit * swarmW;
                            float nodeRing = smoothstep(0.035, 0.008, abs(nd - 0.135)) * isLit * swarmW * 0.55;
                            accumRGB += mix(nodeCol, float3(1.0), nodeCore * 0.45) * (nodeCore * 0.65 + nodeRing);
                            accumA = saturate(accumA + (nodeCore * 0.45 + nodeRing * 0.35));
                        }
                    }

                    // --- Mode E (`boostOverdrive`): Prismatic Twin-Prism & High-Tempo Harmonic Wave (`/boost`) ---
                    float boostW = u.holoBoostWeight * contentFade;
                    if (boostW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.90) {
                        // Counter-rotating twin star-prism reticle on the right half
                        float2 bp = (p - float2(0.42, 0.15)) * float2(2.35, 1.0);
                        float ca = cos(u.time * 1.45), sa = sin(u.time * 1.45);
                        float2 rotP = float2(bp.x * ca - bp.y * sa, bp.x * sa + bp.y * ca);
                        float outerR = smoothstep(0.042, 0.010, abs(length(bp) - (0.50 + 0.04 * sin(u.time * 3.8))));
                        float innerR = smoothstep(0.036, 0.008, abs(length(bp) - 0.30));
                        float starA = fourPointStarMask(bp, 0.38 + 0.04 * sin(u.time * 4.2));
                        float starB = fourPointStarMask(rotP, 0.28);
                        float3 prismCol = mix(float3(0.42, 0.96, 1.00), float3(1.00, 0.88, 0.40), saturate(starA * 0.65 + starB * 0.5));
                        float prismA = (outerR * 0.45 + innerR * 0.38 + max(starA, starB * 0.85) * 0.72) * boostW;
                        accumRGB += prismCol * prismA;
                        accumA = saturate(accumA + prismA * 0.48);

                        // Dual high-tempo turbo harmonic waves sweeping across left side
                        if (p.x < 0.08 && p.x > -0.84) {
                            float w1Y = 0.14 + sin(p.x * 11.5 - u.time * 7.2) * 0.26;
                            float w2Y = 0.14 + cos(p.x * 9.0 - u.time * 5.6 + 1.2) * 0.20;
                            float g1 = exp(-abs(p.y - w1Y) * 15.0) * 0.62 * boostW;
                            float g2 = exp(-abs(p.y - w2Y) * 15.0) * 0.50 * boostW;
                            accumRGB += float3(0.44, 0.96, 1.00) * g1 + float3(1.00, 0.86, 0.42) * g2;
                            accumA = saturate(accumA + (g1 + g2) * 0.44);
                        }
                    }

                    // --- Mode F (`planBlueprint`): Structured Sapphire Blueprint Checklist HUD (`/plan`) ---
                    float planW = u.holoPlanWeight * contentFade;
                    if (planW > 0.01 && p.y > -0.54 && p.y < 0.86 && abs(p.x) < 0.88) {
                        for (int row = 0; row < 4; row++) {
                            float ry = -0.34 + float(row) * 0.32;
                            // Left circular step node
                            float nd = length((p - float2(-0.68, ry)) * float2(1.0, 2.2));
                            float isDone = (row < 2) ? 1.0 : 0.0;
                            float isCur = (row == 2) ? 1.0 : 0.0;
                            float pulse = isCur * (0.72 + 0.28 * sin(u.time * 3.4));
                            float dotA = smoothstep(0.085, 0.032, nd) * (0.45 + 0.55 * max(isDone, pulse)) * planW;
                            float3 rowCol = isDone > 0.5
                                ? float3(0.44, 0.96, 0.82)
                                : (isCur > 0.5 ? float3(1.00, 0.88, 0.52) : float3(0.68, 0.84, 1.00));
                            accumRGB += rowCol * dotA;
                            accumA = saturate(accumA + dotA * 0.46);

                            // Horizontal step bar
                            float bBand = smoothstep(0.075, 0.024, abs(p.y - ry));
                            float bLen = (row == 0) ? 1.10 : ((row == 1) ? 0.92 : ((row == 2) ? 1.22 : 0.78));
                            float inBar = smoothstep(-0.54, -0.50, p.x) * smoothstep(-0.52 + bLen, -0.56 + bLen, p.x);
                            float barA = bBand * inBar * (0.30 + 0.26 * max(isDone, pulse)) * planW;
                            accumRGB += rowCol * barA;
                            accumA = saturate(accumA + barA * 0.38);
                        }
                        // Gentle sapphire blueprint scanner bar
                        float scanY = -0.36 + fract(u.time * 0.28) * 1.12;
                        float scanGlow = exp(-pow((p.y - scanY) / 0.09, 2.0)) * 0.14 * planW;
                        accumRGB += float3(0.64, 0.88, 1.00) * scanGlow;
                    }

                    // Triumphant Emerald Sweep Wave (`holoSuccessFlash`) & Amber Glitch Warning Ripple (`holoGlitchAlert`)
                    if (u.holoSuccessFlash > 0.01) {
                        float sweepPos = fract(u.time * 0.85) * 2.4 - 1.2;
                        float sweepBand = exp(-pow((p.x - p.y * 0.35 - sweepPos) / 0.24, 2.0)) * u.holoSuccessFlash * 0.40;
                        accumRGB += float3(0.45, 1.00, 0.80) * sweepBand;
                        accumA = saturate(accumA + sweepBand * 0.35);
                    }
                    if (u.holoGlitchAlert > 0.01) {
                        float ringR = fract(u.time * 1.35) * 1.15;
                        float ripple = smoothstep(0.09, 0.01, abs(length(p * float2(1.2, 0.85)) - ringR)) * (1.0 - ringR / 1.2) * u.holoGlitchAlert * 0.52;
                        accumRGB += float3(1.00, 0.54, 0.24) * ripple;
                        accumA = saturate(accumA + ripple * 0.42);
                    }
                }

                accumRGB *= edgeAA;
                accumA *= edgeAA;
                baseCol = float4(
                    accumRGB + baseCol.rgb * (1.0 - accumA),
                    accumA + baseCol.a * (1.0 - accumA)
                );
            }
        }

        // 10. Ambient Cozy Latte Steam Wisps
        float steamOriginX = 0.858;
        float steamOriginY = 0.744;
        if (abs(uv.x - steamOriginX) < 0.075 && uv.y > (steamOriginY - 0.23) && uv.y < steamOriginY + 0.004) {
            float hNorm = saturate((steamOriginY - uv.y) / 0.225);
            float env = smoothstep(0.0, 0.16, hNorm) * pow(1.0 - hNorm, 1.55);

            float scroll1 = hNorm * 4.2 - u.time * 0.78;
            float center1 = (steamOriginX - 0.006) + sin(scroll1) * (0.006 + hNorm * 0.014);
            float width1  = 0.010 + hNorm * 0.016;
            float wisp1   = exp(-pow((uv.x - center1) / width1, 2.0)) * (0.68 + 0.32 * sin(scroll1 * 0.7 + 1.1));

            float scroll2 = hNorm * 4.8 - u.time * 0.62 + 2.3;
            float center2 = (steamOriginX + 0.008) + cos(scroll2) * (0.005 + hNorm * 0.013);
            float width2  = 0.009 + hNorm * 0.015;
            float wisp2   = exp(-pow((uv.x - center2) / width2, 2.0)) * (0.62 + 0.38 * cos(scroll2 * 0.6));

            float steamScale = 0.26 + 0.74 * saturate(u.drinkFillLevel);
            float steamAlpha = saturate((wisp1 * 0.24 + wisp2 * 0.19) * env * steamScale);
            float3 steamTint = mix(float3(1.0, 0.985, 0.995), float3(1.0, 0.92, 0.70), saturate(u.chamomileTeaBlend * 0.75));
            float3 steamRGB = steamTint * steamAlpha;
            baseCol = float4(
                steamRGB + baseCol.rgb * (1.0 - steamAlpha),
                steamAlpha + baseCol.a * (1.0 - steamAlpha)
            );
        }

        // 11. Multi-Agent & Multi-Session Constellation Cat-Star Wisps (up to 6 zero-cost early-out slots!)
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp0X, u.wisp0Y), u.wisp0Alpha, u.wisp0Kind, u.time);
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp1X, u.wisp1Y), u.wisp1Alpha, u.wisp1Kind, u.time);
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp2X, u.wisp2Y), u.wisp2Alpha, u.wisp2Kind, u.time);
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp3X, u.wisp3Y), u.wisp3Alpha, u.wisp3Kind, u.time);
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp4X, u.wisp4Y), u.wisp4Alpha, u.wisp4Kind, u.time);
        baseCol = compositeCatStarWisp(baseCol, uv, float2(u.wisp5X, u.wisp5Y), u.wisp5Alpha, u.wisp5Kind, u.time);

        if (baseCol.a < 0.002) {
            return float4(0.0);
        }
        return baseCol;
    }
    """#
}
