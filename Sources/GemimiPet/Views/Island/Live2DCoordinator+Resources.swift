import AppKit
import Metal
import MetalKit
import simd

/// Textures, pipelines and the offscreen proof renderer used by tests.
extension Live2DPetMetalView.Coordinator {
    /// Compiled pipelines and decoded sprites never change after loading, so one copy serves every renderer.
    private struct SharedResources {
        let sampler: MTLSamplerState?
        let tail, part, character: MTLRenderPipelineState?
        let sprites, earStripped: [SpriteName: MTLTexture]
        let layers: [Live2DLayerAsset: MTLTexture]
    }
    private static var shared: SharedResources?

    func loadSharedResources(device: MTLDevice) {
        if let shared = Self.shared {
            samplerState = shared.sampler
            (tailPipeline, detachedPartPipeline, charPipeline) = (shared.tail, shared.part, shared.character)
            (textures, earStrippedTextures, layerTextures) = (shared.sprites, shared.earStripped, shared.layers)
            return
        }
        buildPipelines(device: device)
        loadAllSpriteTextures(device: device)
        guard isPipelineValid else { return }
        Self.shared = SharedResources(
            sampler: samplerState, tail: tailPipeline, part: detachedPartPipeline, character: charPipeline,
            sprites: textures, earStripped: earStrippedTextures, layers: layerTextures
        )
    }

    // MARK: - Textures & Pipelines

    func loadAllSpriteTextures(device: MTLDevice) {
        for name in SpriteName.allCases {
            if let img = SpriteCatalog.image(for: name),
               let tex = makePremultipliedTexture(from: img, device: device) {
                textures[name] = tex
            }
        }
        for layer in Live2DLayerAsset.allCases {
            if let img = SpriteCatalog.image(for: layer) {
                let tex = (layer == .rigMasks)
                    ? makeRawMaskTexture(from: img, device: device)
                    : makePremultipliedTexture(from: img, device: device)
                if let tex {
                    layerTextures[layer] = tex
                }
            }
        }
        // Strip baked top ears & ahoge (`y < 200`) from `tapLeft`, `tapRight`, and `pout` in memory using `bodyNoEars`'s exact alpha silhouette
        // so Pass 2's 60-120 FPS detached live ears & ahoge stay 100% seamless across typing AND pout!
        if let bodyNoEarsImg = SpriteCatalog.image(for: .bodyNoEars),
           let earMaskBytes = extractPremultipliedRGBA(from: bodyNoEarsImg) {
            for name in [SpriteName.tapLeft, .tapRight, .pout] {
                if let img = SpriteCatalog.image(for: name),
                   let strippedTex = makeEarStrippedTexture(from: img, earMaskBytes: earMaskBytes, device: device) {
                    earStrippedTextures[name] = strippedTex
                }
            }
        }
    }

    func extractPremultipliedRGBA(from nsImage: NSImage) -> (width: Int, height: Int, bytes: [UInt8])? {
        guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width, h = cg.height
        var raw = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &raw, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return (w, h, raw)
    }

    func makeEarStrippedTexture(
        from nsImage: NSImage,
        earMaskBytes: (width: Int, height: Int, bytes: [UInt8]),
        device: MTLDevice
    ) -> MTLTexture? {
        guard var extracted = extractPremultipliedRGBA(from: nsImage),
              extracted.width == earMaskBytes.width,
              extracted.height == earMaskBytes.height else {
            return makePremultipliedTexture(from: nsImage, device: device)
        }
        let w = extracted.width
        let h = extracted.height
        let stripLimitY = min(h, (200 * h) / 640)
        for y in 0..<stripLimitY {
            for x in 0..<w {
                let i = (y * w + x) * 4
                let maskA = Int(earMaskBytes.bytes[i + 3])
                if maskA < 255 {
                    extracted.bytes[i]     = UInt8((Int(extracted.bytes[i])     * maskA) / 255)
                    extracted.bytes[i + 1] = UInt8((Int(extracted.bytes[i + 1]) * maskA) / 255)
                    extracted.bytes[i + 2] = UInt8((Int(extracted.bytes[i + 2]) * maskA) / 255)
                    extracted.bytes[i + 3] = UInt8((Int(extracted.bytes[i + 3]) * maskA) / 255)
                }
            }
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = [.shaderRead]
        guard let tex = device.makeTexture(descriptor: desc) else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: extracted.bytes, bytesPerRow: w * 4)
        return tex
    }

    func makeRawMaskTexture(from nsImage: NSImage, device: MTLDevice) -> MTLTexture? {
        guard let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = cg.width
        let h = cg.height
        var raw = [UInt8](repeating: 255, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &raw,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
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

    /// Offscreen GPU proof renderer executing the exact production 3-pass Metal pipeline for visual & automated verification.
    internal func renderOffscreenProofCGImage(
        size: Int = 360,
        expression: FacialExpression = .neutral,
        bodyPose: SpriteName = .idle,
        chordActive: Bool = false,
        look: SIMD2<Float> = .zero,
        headYaw: Float = 0.0,
        headPitch: Float = 0.0,
        headTilt: Float = 0.0,
        time: Float = 1.2,
        earTiltL: Float? = nil,
        earTiltR: Float? = nil,
        earSampleL: EarMotionSample? = nil,
        earSampleR: EarMotionSample? = nil,
        overrideEyeScaleL: Float? = nil,
        overrideEyeScaleR: Float? = nil,
        overridePendulumX: Float? = nil,
        overrideHoloMode: HoloScreenMode? = nil,
        overrideWorkMode: AntigravityWorkMode = .normal,
        overrideWisps: [SubagentWispKind] = [],
        overrideIsAwaitingUser: Bool = false,
        bgColor: MTLClearColor = MTLClearColorMake(0.08, 0.09, 0.14, 1.0)
    ) -> CGImage? {
        guard let device,
              let commandQueue,
              let tailPipeline,
              let charPipeline,
              let samplerState,
              let fallbackMainTex = textures[.idle],
              let tailTex = textures[.tail] else {
            return nil
        }

        let texDesc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: size,
            height: size,
            mipmapped: false
        )
        texDesc.usage = [.renderTarget, .shaderRead]
        texDesc.storageMode = .managed
        guard let targetTex = device.makeTexture(descriptor: texDesc) else { return nil }

        let passDesc = MTLRenderPassDescriptor()
        passDesc.colorAttachments[0].texture = targetTex
        passDesc.colorAttachments[0].loadAction = .clear
        passDesc.colorAttachments[0].storeAction = .store
        passDesc.colorAttachments[0].clearColor = bgColor

        guard let cmdBuf = commandQueue.makeCommandBuffer(),
              let encoder = cmdBuf.makeRenderCommandEncoder(descriptor: passDesc) else {
            return nil
        }

        let effPose: SpriteName = (expression == .pout) ? .pout : bodyPose
        let useDetached = hasDetachedEarAssets

        let blinkTex = textures[.blink] ?? fallbackMainTex
        let faceTex = textures[expression.spriteName] ?? fallbackMainTex
        let happyTex = textures[.happy] ?? fallbackMainTex
        let irisesTex = layerTextures[.irises] ?? fallbackMainTex
        let scleraTex = layerTextures[.scleraPlate] ?? fallbackMainTex
        let rigMasksTex = layerTextures[.rigMasks] ?? fallbackMainTex
        let eyelidSkinTex = layerTextures[.eyelidSkin] ?? blinkTex
        let upperLashTex = layerTextures[.upperLash] ?? fallbackMainTex
        let tapLeftTex = (useDetached ? earStrippedTextures[.tapLeft] : nil) ?? textures[.tapLeft] ?? fallbackMainTex
        let tapRightTex = (useDetached ? earStrippedTextures[.tapRight] : nil) ?? textures[.tapRight] ?? fallbackMainTex

        let isPoutBody = (effPose == .pout)
        let mainTex: MTLTexture
        if isPoutBody {
            mainTex = (useDetached ? earStrippedTextures[.pout] : nil) ?? textures[.pout] ?? fallbackMainTex
        } else if useDetached, let bodyTex = layerTextures[.bodyNoEars] {
            mainTex = bodyTex
        } else {
            mainTex = textures[.idle] ?? fallbackMainTex
        }

        // Pass 1: Tail
        var tailVerts = buildSkeletalTailRibbon(overridePhase: time * 1.1, overrideAmp: 0.14)
        encoder.setRenderPipelineState(tailPipeline)
        encoder.setVertexBytes(&tailVerts, length: MemoryLayout<TailVertex>.stride * tailVerts.count, index: 0)
        encoder.setFragmentTexture(tailTex, index: 0)
        encoder.setFragmentSamplerState(samplerState, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: tailVerts.count)

        let rig = expression.rigParameters
        let proofBreath: Float = (time == 0.0) ? 0.0 : 0.0010
        // Pass 2: Detached Ears & Ahoge
        if useDetached,
           let partPipeline = detachedPartPipeline,
           let earLTex = layerTextures[.earLeft],
           let earRTex = layerTextures[.earRight],
           let ahogeTex = layerTextures[.ahoge] {
            encoder.setRenderPipelineState(partPipeline)
            encoder.setFragmentSamplerState(samplerState, index: 0)

            let eSL = earSampleL ?? EarMotionSample(lift: rig.earAngleBiasL + headYaw * 0.030)
            let eSR = earSampleR ?? EarMotionSample(lift: rig.earAngleBiasR - headYaw * 0.030)
            let effAngleL = earTiltL ?? eSL.lift
            let effAngleR = earTiltR ?? (-eSR.lift)

            var earLU = DetachedPartUniforms(
                neckPivotX: 0.505, neckPivotY: 0.575,
                headTiltAngle: headTilt,
                bodyVertOffset: -proofBreath,
                partPivotX: 0.362, partPivotY: 0.206,
                partAngle: effAngleL,
                parallaxX: headYaw * 0.0045,
                parallaxY: headPitch * 0.0035,
                nightAmbient: 0.0,
                partAlpha: 1.0,
                spineX: -0.672, spineY: -0.741,
                perpX:   0.741, perpY:  -0.672,
                tipBend: eSL.tipBend,
                scaleAlong: eSL.scaleAlong,
                scaleAcross: eSL.scaleAcross
            )
            encoder.setFragmentTexture(earLTex, index: 0)
            encoder.setFragmentBytes(&earLU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            var earRU = DetachedPartUniforms(
                neckPivotX: 0.505, neckPivotY: 0.575,
                headTiltAngle: headTilt,
                bodyVertOffset: -proofBreath,
                partPivotX: 0.644, partPivotY: 0.191,
                partAngle: effAngleR,
                parallaxX: headYaw * 0.0045,
                parallaxY: headPitch * 0.0035,
                nightAmbient: 0.0,
                partAlpha: 1.0,
                spineX:  0.618, spineY: -0.786,
                perpX:  -0.786, perpY:  -0.618,
                tipBend: eSR.tipBend,
                scaleAlong: eSR.scaleAlong,
                scaleAcross: eSR.scaleAcross
            )
            encoder.setFragmentTexture(earRTex, index: 0)
            encoder.setFragmentBytes(&earRU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

            var ahogeU = DetachedPartUniforms(
                neckPivotX: 0.505, neckPivotY: 0.575,
                headTiltAngle: headTilt,
                bodyVertOffset: -proofBreath,
                partPivotX: 0.495, partPivotY: 0.145,
                partAngle: -headYaw * 0.08,
                parallaxX: headYaw * 0.0050,
                parallaxY: headPitch * 0.0040,
                nightAmbient: 0.0,
                partAlpha: 1.0,
                spineX: 0.0, spineY: 0.0,
                perpX:  1.0, perpY:  0.0,
                tipBend: 0.0,
                scaleAlong: 1.0,
                scaleAcross: 1.0
            )
            encoder.setFragmentTexture(ahogeTex, index: 0)
            encoder.setFragmentBytes(&ahogeU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }

        // Pass 3: Character Rig
        let isLiveBaseBody = (effPose != .pout)
        let faceOverlayActive: Float = (isLiveBaseBody && expression != .neutral && expression.spriteName != .idle) ? 1.0 : 0.0
        let canParametric: Float = (isLiveBaseBody && expression.usesParametricOpenEyeRig) ? 1.0 : 0.0
        let proofHolo = overrideHoloMode ?? .hidden
        let proofHoloOpen: Float = (proofHolo != .hidden) ? 1.0 : 0.0
        let proofSuccess: Float = (proofHolo == .emeraldSuccess) ? 1.0 : 0.0
        let proofGlitch: Float = (proofHolo == .amberGlitch) ? 1.0 : 0.0
        func proofWisp(_ idx: Int) -> (Float, Float, Float, Float) {
            guard idx < overrideWisps.count else { return (0, 0, 0, 0) }
            let count = max(1, overrideWisps.count)
            let angle = time * 1.45 + Float(idx) * (Float.pi * 2.0 / Float(count))
            let cx: Float = 0.562
            let cy: Float = (proofHoloOpen > 0.5) ? 0.612 : 0.565
            let rx: Float = (overrideWorkMode == .swarm) ? 0.228 : 0.245
            let ry: Float = (overrideWorkMode == .swarm) ? 0.104 : 0.092
            return (cx + cos(angle) * rx, cy + sin(angle) * ry - cos(angle) * 0.028, 0.96, Float(overrideWisps[idx].rawValue))
        }
        let pw0 = proofWisp(0), pw1 = proofWisp(1), pw2 = proofWisp(2)
        let pw3 = proofWisp(3), pw4 = proofWisp(4), pw5 = proofWisp(5)
        var uniforms = CharacterUniforms(
            time: time,
            headTiltAngle: headTilt,
            bodyPressY: 0.0,
            shoulderBreathY: proofBreath,
            ahogeWhipY: 0.0,
            lookX: look.x,
            lookY: look.y,
            pendulumX: overridePendulumX ?? (-headYaw * 0.25),
            tapStrikeL: (effPose == .tapLeft || chordActive) ? 0.8 : 0.0,
            tapStrikeR: (effPose == .tapRight || chordActive) ? 0.8 : 0.0,
            earTwitchL: 0.0,
            earTwitchR: 0.0,
            keyGlow: (overrideWorkMode == .boost) ? 0.55 : 0.0,
            holoOpen: proofHoloOpen,
            holoFileWeight: (proofHolo == .fileInspector) ? 1.0 : 0.0,
            holoAnalysisWeight: (proofHolo == .deepAnalysis) ? 1.0 : 0.0,
            holoTerminalWeight: (proofHolo == .terminalMatrix || proofHolo == .emeraldSuccess || proofHolo == .amberGlitch) ? 1.0 : 0.0,
            holoSuccessFlash: proofSuccess,
            holoGlitchAlert: proofGlitch,
            faceOverlayActive: faceOverlayActive,
            eyeScaleL: !isLiveBaseBody ? 1.0 : (overrideEyeScaleL ?? 1.0),
            eyeScaleR: !isLiveBaseBody ? 1.0 : (overrideEyeScaleR ?? 1.0),
            useSmilePlane: expression.usesSmileLashPlane ? 1.0 : 0.0,
            mouthScaleY: 1.0,
            cheekWarmth: expression.targetCheekWarmth,
            isLeftClosedPlate: expression.isLeftEyeClosed ? 1.0 : 0.0,
            isRightClosedPlate: expression.isRightEyeClosed ? 1.0 : 0.0,
            nightAmbient: 0.0,
            drinkFillLevel: 1.0,
            chamomileTeaBlend: 0.0,
            wisp0X: pw0.0, wisp0Y: pw0.1, wisp0Alpha: pw0.2, wisp0Kind: pw0.3,
            wisp1X: pw1.0, wisp1Y: pw1.1, wisp1Alpha: pw1.2, wisp1Kind: pw1.3,
            wisp2X: pw2.0, wisp2Y: pw2.1, wisp2Alpha: pw2.2, wisp2Kind: pw2.3,
            headYaw: headYaw,
            headPitch: headPitch,
            leftTapActive: (isLiveBaseBody && (effPose == .tapLeft || chordActive)) ? 1.0 : 0.0,
            rightTapActive: (isLiveBaseBody && (effPose == .tapRight || chordActive)) ? 1.0 : 0.0,
            useParametricEyeRig: canParametric,
            upperLidDropL: rig.upperLidDropL,
            upperLidDropR: rig.upperLidDropR,
            lowerLidLiftL: rig.lowerLidLiftL,
            lowerLidLiftR: rig.lowerLidLiftR,
            lidSlantL: rig.lidSlantL,
            lidSlantR: rig.lidSlantR,
            browLiftL: rig.browLiftL,
            browLiftR: rig.browLiftR,
            browTiltL: rig.browTiltL,
            browTiltR: rig.browTiltR,
            pupilScale: rig.pupilScale,
            mouthSmirk: rig.mouthSmirk,
            useDetachedEars: useDetached ? 1.0 : 0.0,
            wisp3X: pw3.0, wisp3Y: pw3.1, wisp3Alpha: pw3.2, wisp3Kind: pw3.3,
            wisp4X: pw4.0, wisp4Y: pw4.1, wisp4Alpha: pw4.2, wisp4Kind: pw4.3,
            wisp5X: pw5.0, wisp5Y: pw5.1, wisp5Alpha: pw5.2, wisp5Kind: pw5.3,
            holoSwarmWeight: (proofHolo == .swarmNetwork) ? 1.0 : 0.0,
            holoBoostWeight: (proofHolo == .boostOverdrive) ? 1.0 : 0.0,
            holoPlanWeight: (proofHolo == .planBlueprint) ? 1.0 : 0.0,
            modeSwarmAura: (overrideWorkMode == .swarm) ? 1.0 : 0.0,
            modeBoostAura: (overrideWorkMode == .boost) ? 1.0 : 0.0,
            modeGoalAura: (overrideWorkMode == .goal) ? 1.0 : 0.0,
            modeAwaitingAura: overrideIsAwaitingUser ? 1.0 : 0.0,
            swarmNodeCount: Float(max(overrideWisps.count, overrideWorkMode == .swarm ? 4 : 0))
        )
        encoder.setRenderPipelineState(charPipeline)
        encoder.setFragmentTexture(mainTex, index: 0)
        encoder.setFragmentTexture(blinkTex, index: 1)
        encoder.setFragmentTexture(faceTex, index: 2)
        encoder.setFragmentTexture(happyTex, index: 3)
        encoder.setFragmentTexture(irisesTex, index: 4)
        encoder.setFragmentTexture(scleraTex, index: 5)
        encoder.setFragmentTexture(rigMasksTex, index: 6)
        encoder.setFragmentTexture(eyelidSkinTex, index: 7)
        encoder.setFragmentTexture(upperLashTex, index: 8)
        encoder.setFragmentTexture(tapLeftTex, index: 9)
        encoder.setFragmentTexture(tapRightTex, index: 10)
        encoder.setFragmentSamplerState(samplerState, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<CharacterUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        // Pass 4 (Proof): Mode Accessories (`/swarm` Commander Cap & `/boost` Forehead Goggles)
        if let partPipeline = detachedPartPipeline, !isPoutBody {
            if overrideWorkMode == .swarm, let capTex = layerTextures[.accSwarm] {
                encoder.setRenderPipelineState(partPipeline)
                encoder.setFragmentSamplerState(samplerState, index: 0)
                var capU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headTilt,
                    bodyVertOffset: -proofBreath,
                    partPivotX: 0.464, partPivotY: 0.172,
                    partAngle: 0.0,
                    parallaxX: headYaw * 0.0055,
                    parallaxY: headPitch * 0.0040,
                    nightAmbient: 0.0,
                    partAlpha: 1.0,
                    spineX: 0.0, spineY: 1.0,
                    perpX: 1.0, perpY: 0.0,
                    tipBend: 0.0,
                    scaleAlong: 1.0,
                    scaleAcross: 1.0
                )
                encoder.setFragmentTexture(capTex, index: 0)
                encoder.setFragmentBytes(&capU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            } else if overrideWorkMode == .boost, let gogglesTex = layerTextures[.accBoost] {
                encoder.setRenderPipelineState(partPipeline)
                encoder.setFragmentSamplerState(samplerState, index: 0)
                var gogU = DetachedPartUniforms(
                    neckPivotX: 0.505, neckPivotY: 0.575,
                    headTiltAngle: headTilt,
                    bodyVertOffset: -proofBreath,
                    partPivotX: 0.486, partPivotY: 0.278,
                    partAngle: 0.0,
                    parallaxX: headYaw * 0.0062,
                    parallaxY: headPitch * 0.0045,
                    nightAmbient: 0.0,
                    partAlpha: 1.0,
                    spineX: 0.0, spineY: 1.0,
                    perpX: 1.0, perpY: 0.0,
                    tipBend: 0.0,
                    scaleAlong: 1.0,
                    scaleAcross: 1.0
                )
                encoder.setFragmentTexture(gogglesTex, index: 0)
                encoder.setFragmentBytes(&gogU, length: MemoryLayout<DetachedPartUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }

        encoder.endEncoding()
        if let blit = cmdBuf.makeBlitCommandEncoder() {
            blit.synchronize(resource: targetTex)
            blit.endEncoding()
        }
        cmdBuf.commit()
        cmdBuf.waitUntilCompleted()

        var bgra = [UInt8](repeating: 0, count: size * size * 4)
        targetTex.getBytes(&bgra, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
        // Swizzle BGRA -> RGBA for CGImage
        var rgba = [UInt8](repeating: 0, count: size * size * 4)
        for i in stride(from: 0, to: size * size * 4, by: 4) {
            rgba[i]     = bgra[i + 2]
            rgba[i + 1] = bgra[i + 1]
            rgba[i + 2] = bgra[i]
            rgba[i + 3] = bgra[i + 3]
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &rgba,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        return ctx.makeImage()
    }

    func makePremultipliedTexture(from nsImage: NSImage, device: MTLDevice) -> MTLTexture? {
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

    var isPipelineValid: Bool { tailPipeline != nil && detachedPartPipeline != nil && charPipeline != nil }

    func buildPipelines(device: MTLDevice) {
        let sampDesc = MTLSamplerDescriptor()
        sampDesc.minFilter = .linear
        sampDesc.magFilter = .linear
        sampDesc.sAddressMode = .clampToZero
        sampDesc.tAddressMode = .clampToZero
        self.samplerState = device.makeSamplerState(descriptor: sampDesc)

        guard let library = try? device.makeLibrary(source: Live2DShaders.source, options: nil),
              let tailV = library.makeFunction(name: "tailRibbonVertex"),
              let tailF = library.makeFunction(name: "tailRibbonFragment"),
              let charV = library.makeFunction(name: "live2dVertex"),
              let partF = library.makeFunction(name: "detachedPartFragment"),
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
        self.detachedPartPipeline = makeBlendedPipeline(vfn: charV, ffn: partF)
        self.charPipeline = makeBlendedPipeline(vfn: charV, ffn: charF)
    }
}
