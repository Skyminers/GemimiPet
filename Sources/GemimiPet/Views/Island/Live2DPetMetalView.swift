import AppKit
import Metal
import MetalKit
import simd
import SwiftUI

/// Direct zero-latency bridge from `GardenerBrain` (HID callback) straight into the Metal `MTKView` coordinator.
@MainActor
public final class Live2DAnimationBridge {
    fileprivate weak var coordinator: Live2DPetMetalView.Coordinator?

    public init() {}

    public func notifyKeyTap(hand: TapHand, intensity: Float = 1.0) {
        coordinator?.receiveDirectKeyTap(hand: hand, intensity: intensity)
    }

    public func notifyPokeOrPet() {
        coordinator?.receiveDirectPokeBounce()
    }
}

struct TailVertex {
    var position: SIMD2<Float> // Metal NDC [-1, 1] x [-1, 1]
    var uv: SIMD2<Float>       // Texture UV [0, 1] x [0, 1]
}

private struct CharacterUniforms {
    var time: Float
    var headTiltAngle: Float   // Pure rigid rotation angle (radians) around neck pivot
    var bodyPressY: Float      // Crisp rigid downward key-press dip (uniform across head -> 0% face squish!)
    var ahogeWhipY: Float      // Vertical secondary bounce on ahoge & cat ear tips trailing key press
    var lookX: Float
    var lookY: Float
    var pendulumX: Float
    var tapStrikeL: Float
    var tapStrikeR: Float
    var blinkAmount: Float
    var earTwitchL: Float
    var earTwitchR: Float
    var keyGlow: Float
    var pad: Float = 0
}

public final class PassthroughMTKView: MTKView {
    public override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Two-pass 60fps Metal renderer:
/// - Pass 1 (Back Layer): 18-segment constant-arc-length skeletal bone-chain ribbon mesh for `hakimi_tail.png`
///   tucked behind her flowing hair (zero thickness scaling, genuine feline S-curve follow-through).
/// - Pass 2 (Front Layer): Tail-free character with strict Euclidean rigid neck-pivot head tilt (zero vertical bobbing, zero face scaling).
public struct Live2DPetMetalView: NSViewRepresentable {
    public var idleOrMoodPose: SpriteName
    public var bridge: Live2DAnimationBridge

    public init(idleOrMoodPose: SpriteName, bridge: Live2DAnimationBridge) {
        self.idleOrMoodPose = idleOrMoodPose
        self.bridge = bridge
    }

    public func makeCoordinator() -> Coordinator {
        let coord = Coordinator()
        bridge.coordinator = coord
        return coord
    }

    public func makeNSView(context: Context) -> PassthroughMTKView {
        let mtkView = PassthroughMTKView()
        mtkView.device = context.coordinator.device
        mtkView.delegate = context.coordinator
        mtkView.framebufferOnly = false
        mtkView.colorPixelFormat = .bgra8Unorm
        mtkView.clearColor = MTLClearColorMake(0, 0, 0, 0)
        mtkView.preferredFramesPerSecond = 36
        mtkView.isPaused = false
        mtkView.enableSetNeedsDisplay = false

        mtkView.wantsLayer = true
        mtkView.layer?.isOpaque = false
        mtkView.layer?.backgroundColor = NSColor.clear.cgColor
        if let metalLayer = mtkView.layer as? CAMetalLayer {
            metalLayer.isOpaque = false
            metalLayer.pixelFormat = .bgra8Unorm
        }

        bridge.coordinator = context.coordinator
        context.coordinator.attach(to: mtkView)
        context.coordinator.baseMoodPose = idleOrMoodPose
        return mtkView
    }

    public func updateNSView(_ nsView: PassthroughMTKView, context: Context) {
        bridge.coordinator = context.coordinator
        context.coordinator.baseMoodPose = idleOrMoodPose
    }

    // MARK: - Metal Coordinator & Skeletal Rig Solver

    @MainActor
    public final class Coordinator: NSObject, MTKViewDelegate {
        let device: MTLDevice?
        private let commandQueue: MTLCommandQueue?
        private var tailPipeline: MTLRenderPipelineState?
        private var charPipeline: MTLRenderPipelineState?
        private var samplerState: MTLSamplerState?
        private var textures: [SpriteName: MTLTexture] = [:]
        private weak var hostedView: MTKView?

        var baseMoodPose: SpriteName = .idle
        private var typingOverridePose: SpriteName?
        private var typingHoldRemaining: Float = 0
        private var sameHandLiftRemaining: Float = 0

        private var lastFrameTimestamp: CFTimeInterval = CACurrentMediaTime()
        private var elapsedTime: Float = 0

        // Smooth mouse gaze & head tilt spring
        private var lookPos = SIMD2<Float>(0, 0)
        private var lookVel = SIMD2<Float>(0, 0)

        // Smooth typing groove factor [0, 1] (no per-key vertical head jerking!)
        private var typingGroove: Float = 0

        // Secondary pendulum spring for top ahoge & loose hair tips
        private var pendulumPos: Float = 0
        private var pendulumVel: Float = 0
        private var prevHeadAngle: Float = 0

        // Cute head-tilt perk impulse when poked/petted
        private var pokeTiltPos: Float = 0
        private var pokeTiltVel: Float = 0

        // Tactile Key-Press Upper-Body/Head Rigid Dip Spring + Secondary Vertical Whip!
        private var pressPosY: Float = 0
        private var pressVelY: Float = 0
        private var prevPressY: Float = 0
        private var ahogeWhipPosY: Float = 0
        private var ahogeWhipVelY: Float = 0
        private var strikeLeanAngle: Float = 0

        // Wrist-only strike & keyboard light
        private var strikeL: Float = 0
        private var strikeR: Float = 0
        private var keyGlow: Float = 0

        // Skeletal Cat-Tail Phase & Amplitude
        private var tailPhase: Float = 0
        private var tailAmp: Float = 0.19

        // Natural Eyelid Blink State Machine
        private var nextBlinkCountdown: Float = 2.4
        private var blinkProgress: Float = -1.0
        private var pendingDoubleBlink: Bool = false

        // Periodic Cute Cat-Ear Tip Flick
        private var nextEarTwitchCountdown: Float = 4.2
        private var earTwitchL: Float = 0
        private var earTwitchR: Float = 0

        private static let tailSegments = 18

        override init() {
            let dev = MTLCreateSystemDefaultDevice()
            self.device = dev
            self.commandQueue = dev?.makeCommandQueue()
            super.init()
            if let dev {
                buildPipelines(device: dev)
                loadAllSpriteTextures(device: dev)
            }
        }

        func attach(to view: MTKView) {
            self.hostedView = view
        }

        func receiveDirectKeyTap(hand: TapHand, intensity: Float = 1.0) {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }

            let targetPose: SpriteName = (hand == .left) ? .tapLeft : .tapRight
            if typingOverridePose == targetPose && typingHoldRemaining > 0.03 {
                sameHandLiftRemaining = 0.042
            } else {
                sameHandLiftRemaining = 0
            }
            typingOverridePose = targetPose

            // Snappy downward press-into-keyboard impulse!
            // Re-sets crisp downward velocity on EVERY key so rapid typing feels bouncy & rhythmic!
            pressVelY = 0.24 * intensity
            // Slight immediate partial dip reset if already pressed so consecutive keys visibly re-pump!
            pressPosY *= 0.35

            if hand == .left {
                strikeL = 1.0 * intensity
                strikeR *= 0.2
                strikeLeanAngle = -0.011 * intensity // Subtle lean into viewer-left hand
            } else {
                strikeR = 1.0 * intensity
                strikeL *= 0.2
                strikeLeanAngle = 0.011 * intensity  // Subtle lean into viewer-right hand
            }
            typingHoldRemaining = 0.23
            keyGlow = min(1.3, 1.0 * intensity)
        }

        func receiveDirectPokeBounce() {
            if hostedView?.preferredFramesPerSecond != 60 {
                hostedView?.preferredFramesPerSecond = 60
            }
            // Playful inquisitive head-tilt perk + ear twitch (zero vertical squishing!)
            pokeTiltVel += (Bool.random() ? 0.85 : -0.85)
            earTwitchL = 1.0
            earTwitchR = 1.0
        }

        public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

        public func draw(in view: MTKView) {
            let now = CACurrentMediaTime()
            let dt = Float(min(max(now - lastFrameTimestamp, 1.0 / 240.0), 0.05))
            lastFrameTimestamp = now
            let headAngle = stepPhysicsAndComputeHeadAngle(dt: dt, view: view)

            let activePose: SpriteName
            if sameHandLiftRemaining > 0 {
                activePose = .idle
            } else {
                activePose = typingOverridePose ?? baseMoodPose
            }

            guard let commandQueue,
                  let tailPipeline,
                  let charPipeline,
                  let samplerState,
                  let drawable = view.currentDrawable,
                  let passDesc = view.currentRenderPassDescriptor,
                  let mainTex = textures[activePose] ?? textures[.idle],
                  let tailTex = textures[.tail],
                  let cmdBuf = commandQueue.makeCommandBuffer(),
                  let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
                return
            }
            let blinkTex = textures[.blink] ?? mainTex

            // PASS 1 (Back Layer): Constant-Length 18-Bone Skeletal Cat Tail Ribbon behind her hair!
            var tailVerts = buildSkeletalTailRibbon()
            encoder.setRenderPipelineState(tailPipeline)
            encoder.setVertexBytes(&tailVerts, length: MemoryLayout<TailVertex>.stride * tailVerts.count, index: 0)
            encoder.setFragmentTexture(tailTex, index: 0)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVerts.count)

            // PASS 2 (Front Layer): Tail-Free Character with Rigid Neck-Pivot Head Tilt
            var uniforms = CharacterUniforms(
                time: elapsedTime,
                headTiltAngle: headAngle,
                bodyPressY: pressPosY,
                ahogeWhipY: ahogeWhipPosY,
                lookX: lookPos.x,
                lookY: lookPos.y,
                pendulumX: pendulumPos,
                tapStrikeL: strikeL,
                tapStrikeR: strikeR,
                blinkAmount: activePose == .pout ? 0.0 : computeBlinkWeight(),
                earTwitchL: earTwitchL,
                earTwitchR: earTwitchR,
                keyGlow: keyGlow
            )

            encoder.setRenderPipelineState(charPipeline)
            encoder.setFragmentTexture(mainTex, index: 0)
            encoder.setFragmentTexture(blinkTex, index: 1)
            encoder.setFragmentSamplerState(samplerState, index: 0)
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CharacterUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            encoder.endEncoding()
            cmdBuf.present(drawable)
            cmdBuf.commit()
        }

        // MARK: - 18-Bone Constant-Length Skeletal Tail Ribbon Builder

        func buildSkeletalTailRibbon(overridePhase: Float? = nil, overrideAmp: Float? = nil) -> [TailVertex] {
            let n = Self.tailSegments
            var verts = [TailVertex]()
            verts.reserveCapacity((n + 1) * 2)

            let phase = overridePhase ?? tailPhase
            let amp = overrideAmp ?? tailAmp

            // Root tucked behind her lower-left hair (`(0.315, 0.775)`), calibrated so even at max typing wag
            // 100% of the ribbon stays strictly inside NDC `[-1, 1]` without clipping the left viewport edge!
            var jointUV = SIMD2<Float>(0.320, 0.775)
            let totalSpineLen: Float = 0.415
            let segLen = totalSpineLen / Float(n)
            // Tightly encloses opaque tail bounds `u in [0.379, 0.689]` -> `[0.36, 0.70]` (`Δu = 0.34`)
            let halfWidth: Float = 0.5 * totalSpineLen * (0.34 / 0.82)

            let baseSwing = amp * sin(phase)

            for i in 0...n {
                let s = Float(i) / Float(n)

                let restAngle: Float = 1.08 * pow(1.0 - s, 1.45) - typingGroove * 0.05
                let tipFollow = amp * 0.78 * sin(phase - s * 2.25) * pow(s, 0.85)
                let alpha = restAngle + baseSwing * 0.36 + tipFollow

                let dir = SIMD2<Float>(-sin(alpha), -cos(alpha))
                let norm = SIMD2<Float>(cos(alpha), -sin(alpha))

                let leftUVPos = jointUV - norm * halfWidth
                let rightUVPos = jointUV + norm * halfWidth

                let leftNDC = SIMD2<Float>(leftUVPos.x * 2.0 - 1.0, 1.0 - leftUVPos.y * 2.0)
                let rightNDC = SIMD2<Float>(rightUVPos.x * 2.0 - 1.0, 1.0 - rightUVPos.y * 2.0)

                let texV = 0.90 - s * 0.82
                verts.append(TailVertex(position: leftNDC, uv: SIMD2<Float>(0.36, texV)))
                verts.append(TailVertex(position: rightNDC, uv: SIMD2<Float>(0.70, texV)))

                if i < n {
                    jointUV += dir * segLen
                }
            }
            return verts
        }

        // MARK: - Rigid Head-Tilt & Secondary Physics Solver

        private func stepPhysicsAndComputeHeadAngle(dt: Float, view: MTKView) -> Float {
            elapsedTime += dt

            if sameHandLiftRemaining > 0 {
                sameHandLiftRemaining = max(0, sameHandLiftRemaining - dt)
            }
            if typingHoldRemaining > 0 {
                typingHoldRemaining -= dt
                typingGroove = min(1.0, typingGroove + dt * 3.8)
                if typingHoldRemaining <= 0 {
                    typingHoldRemaining = 0
                    typingOverridePose = nil
                }
            } else {
                typingGroove = max(0.0, typingGroove - dt * 1.8)
                if keyGlow < 0.02 && typingGroove < 0.01 && view.preferredFramesPerSecond != 36 {
                    view.preferredFramesPerSecond = 36
                }
            }

            // 1. Smooth damped cursor gaze
            var targetLook = SIMD2<Float>(0, 0)
            if let win = hostedView?.window {
                let mouse = NSEvent.mouseLocation
                let center = NSPoint(x: win.frame.midX, y: win.frame.midY + 18)
                let dx = Float(mouse.x - center.x) / 420.0
                let dy = Float(center.y - mouse.y) / 340.0
                targetLook = SIMD2<Float>(simd_clamp(dx, -1.0, 1.0), simd_clamp(dy, -1.0, 1.0))
            }
            let lookAccel = (targetLook - lookPos) * 18.0 - lookVel * 8.5
            lookVel += lookAccel * dt
            lookPos += lookVel * dt

            // 2. Poke head-tilt spring
            let pokeAccel = -pokeTiltPos * 42.0 - pokeTiltVel * 7.5
            pokeTiltVel += pokeAccel * dt
            pokeTiltPos = simd_clamp(pokeTiltPos + pokeTiltVel * dt, -0.06, 0.06)

            // 3. Tactile Rigid Key-Press Dip Spring (fast snappy press & rebound — ~95ms!)
            let pressAccel = -pressPosY * 210.0 - pressVelY * 22.0
            pressVelY += pressAccel * dt
            pressPosY = simd_clamp(pressPosY + pressVelY * dt, -0.005, 0.014)

            // Secondary vertical whip on ahoge & cat ear tips trailing the head press!
            let pressDeltaVel = (pressPosY - prevPressY) / max(dt, 0.001)
            prevPressY = pressPosY
            let whipAccel = -ahogeWhipPosY * 140.0 - ahogeWhipVelY * 11.0 - pressDeltaVel * 1.4
            ahogeWhipVelY += whipAccel * dt
            ahogeWhipPosY = simd_clamp(ahogeWhipPosY + ahogeWhipVelY * dt, -0.016, 0.016)

            strikeLeanAngle *= exp(-dt * 16.0)

            // 4. Pure Rigid Neck-Pivot Head Tilt Angle (idle slow sway + cursor follow + active-hand lean)
            let idleSway = sin(elapsedTime * 1.05) * 0.018
            let grooveSway = sin(elapsedTime * 4.3) * 0.016 * typingGroove
            let headAngle = idleSway + grooveSway + lookPos.x * 0.035 + pokeTiltPos + strikeLeanAngle

            // 4. Secondary pendulum lag for ahoge & loose hair tips driven smoothly by angular velocity
            let headAngVel = (headAngle - prevHeadAngle) / max(dt, 0.001)
            prevHeadAngle = headAngle
            let breeze = sin(elapsedTime * 1.55) * 0.25
            let pendAccel = -pendulumPos * 28.0 - pendulumVel * 5.8 - headAngVel * 14.0 + breeze * 4.5
            pendulumVel += pendAccel * dt
            pendulumPos = simd_clamp(pendulumPos + pendulumVel * dt, -1.2, 1.2)

            // 5. Wrist strike & keyboard bounce light decay
            strikeL *= exp(-dt * 18.0)
            strikeR *= exp(-dt * 18.0)
            keyGlow *= exp(-dt * 9.0)

            // 6. Smooth cat-tail speed & amplitude blend (lazy cozy idle <-> cheerful typing wag!)
            let targetTailAmp: Float = 0.17 + typingGroove * 0.10
            tailAmp += (targetTailAmp - tailAmp) * min(1.0, dt * 4.0)
            let tailSpeed: Float = 2.05 + typingGroove * 2.55
            tailPhase += dt * tailSpeed

            // 7. Natural Blink
            if blinkProgress >= 0 {
                blinkProgress += dt / 0.21
                if blinkProgress >= 1.0 {
                    blinkProgress = -1.0
                    if pendingDoubleBlink {
                        pendingDoubleBlink = false
                        nextBlinkCountdown = 0.11
                    } else {
                        nextBlinkCountdown = Float.random(in: 2.8...5.6)
                    }
                }
            } else {
                nextBlinkCountdown -= dt
                if nextBlinkCountdown <= 0 {
                    blinkProgress = 0.0
                    pendingDoubleBlink = Float.random(in: 0...1) < 0.24
                }
            }

            // 8. Periodic Cat-Ear Tip Flick
            earTwitchL *= exp(-dt * 11.0)
            earTwitchR *= exp(-dt * 11.0)
            nextEarTwitchCountdown -= dt
            if nextEarTwitchCountdown <= 0 {
                nextEarTwitchCountdown = Float.random(in: 4.0...8.0)
                if Bool.random() { earTwitchL = 1.0 } else { earTwitchR = 1.0 }
            }

            return headAngle
        }

        private func computeBlinkWeight() -> Float {
            guard blinkProgress >= 0 else { return 0 }
            return sin(.pi * simd_clamp(blinkProgress, 0, 1))
        }

        // MARK: - Textures & Pipelines

        private func loadAllSpriteTextures(device: MTLDevice) {
            for name in SpriteName.allCases {
                if let img = SpriteCatalog.image(for: name),
                   let tex = makePremultipliedTexture(from: img, device: device) {
                    textures[name] = tex
                }
            }
        }

        private func makePremultipliedTexture(from nsImage: NSImage, device: MTLDevice) -> MTLTexture? {
            guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
            let w = cg.width
            let h = cg.height
            var raw = [UInt8](repeating: 0, count: w * h * 4)
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: &raw,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

            let desc = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm,
                width: w,
                height: h,
                mipmapped: false
            )
            desc.usage = [.shaderRead]
            guard let tex = device.makeTexture(descriptor: desc) else { return nil }
            tex.replace(
                region: MTLRegionMake2D(0, 0, w, h),
                mipmapLevel: 0,
                withBytes: raw,
                bytesPerRow: w * 4
            )
            return tex
        }

        var isPipelineValid: Bool { tailPipeline != nil && charPipeline != nil }

        private func buildPipelines(device: MTLDevice) {
            let sampDesc = MTLSamplerDescriptor()
            sampDesc.minFilter = .linear
            sampDesc.magFilter = .linear
            sampDesc.sAddressMode = .clampToZero
            sampDesc.tAddressMode = .clampToZero
            self.samplerState = device.makeSamplerState(descriptor: sampDesc)

            guard let library = try? device.makeLibrary(source: Self.metalShaderSource, options: nil),
                  let tailV = library.makeFunction(name: "tailRibbonVertex"),
                  let tailF = library.makeFunction(name: "tailRibbonFragment"),
                  let charV = library.makeFunction(name: "live2dVertex"),
                  let charF = library.makeFunction(name: "live2dFragment") else {
                return
            }

            func makeBlendedPipeline(vfn: MTLFunction, ffn: MTLFunction) -> MTLRenderPipelineState? {
                let desc = MTLRenderPipelineDescriptor()
                desc.vertexFunction = vfn
                desc.fragmentFunction = ffn
                desc.colorAttachments[0].pixelFormat = .bgra8Unorm
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .one
                desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try? device.makeRenderPipelineState(descriptor: desc)
            }

            self.tailPipeline = makeBlendedPipeline(vfn: tailV, ffn: tailF)
            self.charPipeline = makeBlendedPipeline(vfn: charV, ffn: charF)
        }

        private static let metalShaderSource = #"""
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

        struct CharacterUniforms {
            float time;
            float headTiltAngle;
            float bodyPressY;
            float ahogeWhipY;
            float lookX;
            float lookY;
            float pendulumX;
            float tapStrikeL;
            float tapStrikeR;
            float blinkAmount;
            float earTwitchL;
            float earTwitchR;
            float keyGlow;
            float pad;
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

        // --- PASS 2: Tail-Free Character with Euclidean Rigid Neck-Pivot Head Tilt ---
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

        fragment float4 live2dFragment(
            VertexOut in [[stage_in]],
            texture2d<float> mainTex [[texture(0)]],
            texture2d<float> blinkTex [[texture(1)]],
            sampler samp [[sampler(0)]],
            constant CharacterUniforms& u [[buffer(0)]]
        ) {
            float2 uv = in.uv;

            // 1. Tactile Rigid Key-Press Downward Dip (`bodyPressY`):
            // Uniform `1.0` across 100% of her head, face & collar (`uv.y <= 0.585`) so her head NEVER squishes flat,
            // while giving that crisp, weighty "pressing down into the mechanical keyboard" punch!
            // Absorbed smoothly at the lower waist behind the keyboard (`0.585 ... 0.745`).
            float pressWeight = smoothstep(0.745, 0.585, uv.y);
            float2 pressedUV = float2(uv.x, uv.y - u.bodyPressY * pressWeight);

            // 2. Pure Euclidean Rigid Rotation around Neck Joint `(0.505, 0.575)`!
            float rotWeight = smoothstep(0.725, 0.535, pressedUV.y);
            float theta = u.headTiltAngle * rotWeight;
            float c = cos(theta);
            float s = sin(theta);
            float2 neckPivot = float2(0.505, 0.575);
            float2 rel = pressedUV - neckPivot;
            float2 sampleUV = neckPivot + float2(rel.x * c + rel.y * s, -rel.x * s + rel.y * c);

            // 3. Secondary Follow-Through Whip on Extreme Tips (Ahoge & Cat Ear Tips bounce elastically when pressing keys!)
            float ahogeTip = radialMask(sampleUV, float2(0.505, 0.090), float2(0.10, 0.085)) * smoothstep(0.18, 0.04, sampleUV.y);
            sampleUV.x -= u.pendulumX * 0.014 * ahogeTip;
            sampleUV.y -= u.ahogeWhipY * 0.95 * ahogeTip;

            float earTipL = radialMask(sampleUV, float2(0.285, 0.145), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            float earTipR = radialMask(sampleUV, float2(0.685, 0.135), float2(0.085, 0.085)) * smoothstep(0.22, 0.08, sampleUV.y);
            sampleUV.x += u.earTwitchL * 0.009 * earTipL;
            sampleUV.y -= (u.earTwitchL * 0.007 + u.ahogeWhipY * 0.45) * earTipL;
            sampleUV.x -= u.earTwitchR * 0.009 * earTipR;
            sampleUV.y -= (u.earTwitchR * 0.007 + u.ahogeWhipY * 0.45) * earTipR;

            // Gentle silk breeze only on lower loose hair tips (`y in 0.56 ... 0.75`, away from face & desk)
            float lowerHairBand = smoothstep(0.54, 0.62, sampleUV.y) * smoothstep(0.76, 0.69, sampleUV.y);
            float outerHairSides = smoothstep(0.35, 0.24, sampleUV.x) + smoothstep(0.66, 0.76, sampleUV.x);
            sampleUV.x -= (sin(u.time * 1.9 + sampleUV.y * 9.0) * 0.0032 + u.pendulumX * 0.0045) * lowerHairBand * outerHairSides;

            // 3. Subtle Iris-Only Micro-Glance (`±1.5px` strictly inside her ruby & amber irises)
            float openEye = 1.0 - u.blinkAmount;
            float irisL = radialMask(sampleUV, float2(0.435, 0.456), float2(0.038, 0.036));
            float irisR = radialMask(sampleUV, float2(0.612, 0.450), float2(0.036, 0.036));
            float irisMask = max(irisL, irisR) * openEye;
            sampleUV.x -= u.lookX * 0.0028 * irisMask;
            sampleUV.y -= u.lookY * 0.0022 * irisMask;

            // 4. Wrist + Keycap Tactile Micro-Press (`y >= 0.69`)
            float handLMask = radialMask(uv, float2(0.445, 0.775), float2(0.092, 0.055));
            float handRMask = radialMask(uv, float2(0.690, 0.745), float2(0.092, 0.055));
            sampleUV.y -= u.tapStrikeL * 0.013 * handLMask;
            sampleUV.y -= u.tapStrikeR * 0.013 * handRMask;

            float4 baseCol = mainTex.sample(samp, sampleUV);

            // 5. Natural Eyelid Blink Composite (aligned in head-local `sampleUV`!)
            if (u.blinkAmount > 0.01) {
                float eyePatch = radialMask(sampleUV, float2(0.525, 0.452), float2(0.195, 0.072));
                float blendW = smoothstep(0.08, 0.55, eyePatch) * smoothstep(0.0, 0.85, u.blinkAmount);
                if (blendW > 0.001) {
                    float4 blinkCol = blinkTex.sample(samp, sampleUV);
                    baseCol = mix(baseCol, blinkCol, blendW);
                }
            }

            if (baseCol.a < 0.003) {
                return float4(0.0);
            }

            // 6. Subtle Star Hairclip Shimmer & Keyboard Upward Starlight Bounce
            float sheenBand = sin((sampleUV.x * 5.5 - sampleUV.y * 3.5) - u.time * 1.5 - u.headTiltAngle * 14.0);
            float starClipSheen = pow(saturate(sheenBand), 8.0) * radialMask(sampleUV, float2(0.695, 0.295), float2(0.095, 0.095));
            float3 sheenTint = float3(0.95, 0.88, 1.0) * (starClipSheen * 0.30);

            float bounceGlowZone = radialMask(sampleUV, float2(0.56, 0.69), float2(0.28, 0.20));
            float3 keyBounceLight = float3(0.80, 0.66, 1.0) * (u.keyGlow * bounceGlowZone * 0.18);

            baseCol.rgb = min(baseCol.rgb + (sheenTint + keyBounceLight) * baseCol.a, float3(baseCol.a));
            return baseCol;
        }
        """#
    }
}
