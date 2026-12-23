import AVFoundation
import CoreGraphics
import ImageIO
import Metal
import VideoToolbox
import Darwin

func fail(_ message: String) -> Never {
    fputs(message+"\n",stderr)
    exit(1)
}
func requireOK(_ n: OSStatus, _ operation: String) {
    if n != 0 { fail("\(operation) failed with OSStatus \(n)") }
}
let fps = 60, w = 3840, h = 2160
let duration = Int(CommandLine.arguments[1])!
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let count = duration * fps
let device = MTLCreateSystemDefaultDevice()!
let queue = device.makeCommandQueue()!
let library = try device.makeLibrary(source: String(contentsOfFile: "Flight.metal", encoding: .utf8), options: nil)
let kernel = try device.makeComputePipelineState(function: library.makeFunction(name:"flight")!)
let side = 16000
let left = (21721-side)/2, top = (25870-side)/2

func loadMosaic() -> MTLTexture {
    let url = URL(fileURLWithPath:"source/Roman-25.jpeg")
    guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
          let image = CGImageSourceCreateImageAtIndex(src,0,nil),
          image.width == 21721, image.height == 25870,
          let crop = image.cropping(to:CGRect(x:left,y:top,width:side,height:side)) else {
        fail("Expected NASA's 21721 x 25870 cropped composite")
    }
    let context = CGContext(data:nil,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,
        space:CGColorSpace(name:CGColorSpace.sRGB)!,
        bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.draw(crop,in:CGRect(x:0,y:0,width:side,height:side))
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:side,height:side,mipmapped:true)
    desc.storageMode = .shared
    desc.usage = .shaderRead
    let t = device.makeTexture(descriptor:desc)!
    t.replace(region:MTLRegionMake2D(0,0,side,side),mipmapLevel:0,withBytes:context.data!,bytesPerRow:side*4)
    let cmd = queue.makeCommandBuffer()!, blit = cmd.makeBlitCommandEncoder()!
    blit.generateMipmaps(for:t)
    blit.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    if let error = cmd.error { fail(error.localizedDescription) }
    return t
}
// Full-resolution coordinates, connected by a periodic C2 cubic spline.
let controls = try String(contentsOfFile:"route.csv",encoding:.utf8).split(separator:"\n").map { line -> SIMD3<Double> in
    let fields = line.split(separator:",").map { Double($0)! }
    return SIMD3(fields[0],fields[1],fields[2])
}
struct Area {
    let x,y,width,height,scale:Int
    func relative(_ point: SIMD3<Double>) -> SIMD4<Float> {
        let px = point.x/Double(scale)-Double(x)
        let py = point.y/Double(scale)-Double(y)
        let step = point.z/Double(scale*w)
        let dx = step*1920, dy = step*1080
        guard step >= 1, px-dx>4, py-dy>4, px+dx<Double(width-4), py+dy<Double(height-4)
        else { fail("Outside \(self) at \(point) \(px),\(py) step \(step)") }
        return SIMD4(Float(px),Float(py),Float(step),Float(max(0,log2(step)-0.08)))
    }
}
var areas = [
    Area(x:left+1302,y:top+518,width:side,height:side,scale:4),
    Area(x:55*256,y:117*256,width:10240,height:7168,scale:2),
    Area(x:95*256,y:64*256,width:10240,height:7168,scale:2),
    Area(x:131*256,y:249*256,width:10240,height:7168,scale:1),
    Area(x:209*256,y:143*256,width:10240,height:7168,scale:1)
]
for (x,y) in [(37376,74240),(31360,54784),(44288,54400),(67328,32512)] {
    for scale in [2,1] {
        let col = Int((Double(x)/Double(256*scale)).rounded(.toNearestOrEven))
        let row = Int((Double(y)/Double(256*scale)).rounded(.toNearestOrEven))
        areas.append(Area(x:(col-20)*256,y:(row-14)*256,width:10240,height:7168,scale:scale))
    }
}
struct Camera {
    let a,b:Int
    let u,v:SIMD4<Float>
    let blend:Float
}
func camera(_ frame:Int) -> Camera {
    let pos = Double(frame)*Double(controls.count)/Double(count)
    let i = Int(pos), t = pos - Double(i), s = 1-t
    let b = [s*s*s, 4-6*t*t+3*t*t*t, 4-6*s*s+3*s*s*s, t*t*t]
    var point = SIMD3<Double>(repeating:0)
    for j in 0..<4 {
        point += controls[(i+j+controls.count-1)%controls.count] * (b[j]/6)
    }
    let pair: (Int,Int)
    switch i {
    case 0...13: pair = (1,3)
    case 14...26: pair = (5,6)
    case 27...41: pair = (7,8)
    case 42...55: pair = (9,10)
    case 56...71: pair = (11,12)
    default: pair = (2,4)
    }
    let (mid,detail) = pair
    let lower, upper:Int
    let f:Double
    switch point.z {
    case 16700...: (lower,upper,f) = (0,0,0)
    case 15400...: (lower,upper,f) = (0,mid,(16700-point.z)/1300)
    case 8200...: (lower,upper,f) = (mid,mid,0)
    case 7700...: (lower,upper,f) = (mid,detail,(8200-point.z)/500)
    default: (lower,upper,f) = (detail,detail,0)
    }
    return Camera(a:lower,b:upper,u:areas[lower].relative(point),v:areas[upper].relative(point),blend:Float(f*f*(3-2*f)))
}
let cameras = (0..<count).map(camera)
print("Minimum source width:",cameras.map{Double($0.u.z)*3840*Double(areas[$0.a].scale)}.min()!)
if CommandLine.arguments.contains("--route") { exit(0) }
func patch(_ r:Area) -> MTLTexture {
    let level = r.scale == 1 ? 17:16
    let ctx = CGContext(data:nil,width:r.width,height:r.height,bitsPerComponent:8,bytesPerRow:r.width*4,
        space:CGColorSpace(name:CGColorSpace.sRGB)!,
        bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.noneSkipLast.rawValue)!
    for j in 0..<28 {
        for i in 0..<40 {
            autoreleasepool {
                let url = URL(fileURLWithPath:"tiles/\(level)/\(r.x/256+i)_\(r.y/256+j).jpg")
                guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
                    let image = CGImageSourceCreateImageAtIndex(src,0,nil), image.width==258, image.height==258,
                    let tile = image.cropping(to:CGRect(x:1,y:1,width:256,height:256)) else { fail("Missing tile \(url)") }
                ctx.draw(tile,in:CGRect(x:i*256,y:r.height-256-j*256,width:256,height:256))
            }
        }
    }
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:r.width,height:r.height,mipmapped:true)
    d.storageMode = .shared
    d.usage = .shaderRead
    let t = device.makeTexture(descriptor:d)!
    t.replace(region:MTLRegionMake2D(0,0,r.width,r.height),mipmapLevel:0,withBytes:ctx.data!,bytesPerRow:r.width*4)
    let cmd = queue.makeCommandBuffer()!, blit = cmd.makeBlitCommandEncoder()!
    blit.generateMipmaps(for:t)
    blit.endEncoding()
    cmd.commit()
    cmd.waitUntilCompleted()
    if let error = cmd.error { fail(error.localizedDescription) }
    return t
}
var loaded = [0:autoreleasepool {loadMosaic()}]
func texture(_ index:Int) -> MTLTexture {
    if let found = loaded[index] { return found }
    let r = areas[index]
    fputs("Loading region \(index)\n",stderr)
    let t = autoreleasepool { patch(r) }
    loaded[index] = t
    return t
}
let writer = try AVAssetWriter(url:output,fileType:.mov)
let track = AVAssetWriterInput(mediaType:.video,outputSettings:nil)
track.mediaTimeScale = 600
writer.add(track)
guard writer.startWriting() else { fail("Cannot start writer: \(String(describing:writer.error))") }
writer.startSession(atSourceTime:.zero)
let attrs:[String:Any] = [
    kCVPixelBufferWidthKey as String:w,kCVPixelBufferHeightKey as String:h,
    kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange,
    kCVPixelBufferIOSurfacePropertiesKey as String:[String:Any](),kCVPixelBufferMetalCompatibilityKey as String:true
]
var pool: CVPixelBufferPool?
requireOK(CVPixelBufferPoolCreate(nil,nil,attrs as CFDictionary,&pool),"pool")
var cache: CVMetalTextureCache?
requireOK(CVMetalTextureCacheCreate(nil,nil,device,nil,&cache),"cache")
var session: VTCompressionSession?
let callback: VTCompressionOutputCallback = { _,_,status,flags,sample in
    requireOK(status,"encoder")
    guard let sample = sample, !flags.contains(.frameDropped) else { fail("Frame dropped") }
    while !track.isReadyForMoreMediaData {
        if writer.status != .writing { fail("Writer: \(String(describing:writer.error))") }
        usleep(1000)
    }
    if !track.append(sample) { fail("Append: \(String(describing:writer.error))") }
}
let spec = [kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String:true]
requireOK(VTCompressionSessionCreate(allocator:nil,width:Int32(w),height:Int32(h),codecType:kCMVideoCodecType_HEVC,
    encoderSpecification:spec as CFDictionary,imageBufferAttributes:attrs as CFDictionary,compressedDataAllocator:nil,
    outputCallback:callback,refcon:nil,compressionSessionOut:&session),"create encoder")
let vt = session!
let props:[String:Any] = [
    kVTCompressionPropertyKey_ProfileLevel as String:kVTProfileLevel_HEVC_Main10_AutoLevel,
    kVTCompressionPropertyKey_RealTime as String:false,
    kVTCompressionPropertyKey_ExpectedFrameRate as String:fps,
    kVTCompressionPropertyKey_BaseLayerFrameRate as String:15,
    kVTCompressionPropertyKey_MaxKeyFrameInterval as String:120,
    kVTCompressionPropertyKey_AverageBitRate as String:52_000_000,
    kVTCompressionPropertyKey_AllowFrameReordering as String:true,
    kVTCompressionPropertyKey_ColorPrimaries as String:kCVImageBufferColorPrimaries_ITU_R_2020,
    kVTCompressionPropertyKey_TransferFunction as String:kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,
    kVTCompressionPropertyKey_YCbCrMatrix as String:kCVImageBufferYCbCrMatrix_ITU_R_2020
]
for (key,value) in props { requireOK(VTSessionSetProperty(vt,key:key as CFString,value:value as CFTypeRef),key) }
requireOK(VTCompressionSessionPrepareToEncodeFrames(vt),"prepare")
func plane(_ pb:CVPixelBuffer,_ index:Int,_ format:MTLPixelFormat) -> CVMetalTexture {
    var ref:CVMetalTexture?
    requireOK(CVMetalTextureCacheCreateTextureFromImage(nil,cache!,pb,nil,format,w>>index,h>>index,index,&ref),"plane")
    return ref!
}
let tick = CMTime(value:1,timescale:CMTimeScale(fps))
let start = Date()
for f in 0..<count {
    autoreleasepool {
        var buffer:CVPixelBuffer?
        requireOK(CVPixelBufferPoolCreatePixelBuffer(nil,pool!,&buffer),"buffer")
        let pb = buffer!
        CVBufferSetAttachment(pb,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_2020,.shouldPropagate)
        CVBufferSetAttachment(pb,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ,.shouldPropagate)
        CVBufferSetAttachment(pb,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_2020,.shouldPropagate)
        let luma = plane(pb,0,.r16Unorm), chroma = plane(pb,1,.rg16Unorm)
        let cmd = queue.makeCommandBuffer()!, enc = cmd.makeComputeCommandEncoder()!
        enc.setComputePipelineState(kernel)
        let shot = cameras[f]
        var view = shot.u, next = shot.v, mix = shot.blend
        enc.setBytes(&view,length:16,index:0)
        enc.setBytes(&next,length:16,index:1)
        enc.setBytes(&mix,length:4,index:2)
        enc.setTexture(texture(shot.a),index:0)
        enc.setTexture(texture(shot.b),index:3)
        enc.setTexture(CVMetalTextureGetTexture(luma),index:1)
        enc.setTexture(CVMetalTextureGetTexture(chroma),index:2)
        enc.dispatchThreads(MTLSize(width:w/2,height:h/2,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:8,depth:1))
        enc.endEncoding()
        cmd.commit()
        withExtendedLifetime((luma,chroma)) { cmd.waitUntilCompleted() }
        if let error = cmd.error { fail(error.localizedDescription) }
        requireOK(VTCompressionSessionEncodeFrame(vt,imageBuffer:pb,presentationTimeStamp:CMTime(value:Int64(f),timescale:60),duration:tick,frameProperties:nil,sourceFrameRefcon:nil,infoFlagsOut:nil),"frame")
        if f%1200 == 0 { fputs("\(f) / \(count) frames, \(Int(Date().timeIntervalSince(start)))s elapsed\n",stderr) }
    }
}
requireOK(VTCompressionSessionCompleteFrames(vt,untilPresentationTimeStamp:.invalid),"flush")
VTCompressionSessionInvalidate(vt)
track.markAsFinished()
writer.endSession(atSourceTime:CMTime(value:Int64(duration),timescale:1))
let done = DispatchSemaphore(value:0)
writer.finishWriting { done.signal() }
done.wait()
if writer.status != .completed { fail("Finish: \(String(describing:writer.error))") }
print(output.path)
