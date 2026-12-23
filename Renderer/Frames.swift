import AVFoundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let asset = AVURLAsset(url:URL(fileURLWithPath:CommandLine.arguments[1]))
let extractor = AVAssetImageGenerator(asset:asset)
extractor.requestedTimeToleranceAfter = .zero
extractor.requestedTimeToleranceBefore = .zero
extractor.dynamicRangePolicy = .forceSDR
let seconds = Int(CMTimeGetSeconds(asset.duration).rounded())
let columns = 2, rows = 6, w = 576, h = 324
let ctx = CGContext(data:nil,width:w*columns,height:h*rows,bitsPerComponent:8,bytesPerRow:0,
                    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.interpolationQuality = .high
func png(_ image: CGImage, _ name: String) {
    let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath:name) as CFURL, UTType.png.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,image,nil)
    precondition(CGImageDestinationFinalize(dest))
}
precondition(seconds==1800)
let times = [0,175,300,415,540,692,840,971,1140,1315,1440,1570]
for (i,second) in times.enumerated() {
    let time = CMTime(value:Int64(60*second),timescale:60)
    let image = try extractor.copyCGImage(at:time,actualTime:nil)
    print(CMTimeGetSeconds(time),image.width,image.height)
    ctx.draw(image,in:CGRect(x:(i%2)*w,y:(rows-1-i/2)*h,width:w,height:h))
    if i == 0 { png(ctx.makeImage()!.cropping(to:CGRect(x:0,y:0,width:w,height:h))!,"Preview.png") }
}
let last = try extractor.copyCGImage(at:CMTime(value:Int64(60*seconds-1),timescale:60),actualTime:nil)
print("Last frame",last.width,last.height)
png(ctx.makeImage()!,"Sequence.png")
