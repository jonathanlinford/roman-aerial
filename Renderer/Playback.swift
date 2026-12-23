// Decode through AVPlayer, without opening a window or changing the lock state.
import AVFoundation
import CoreVideo
import Foundation
let url = URL(fileURLWithPath: CommandLine.arguments[1])
let item = AVPlayerItem(url:url)
let output = AVPlayerItemVideoOutput(pixelBufferAttributes:[
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
])
item.add(output)
let player = AVPlayer(playerItem:item)
player.isMuted = true
let clock = Date()
var first = -1.0, last = -1.0
var frames = 0
var levels = (1023,0)
player.play()
while Date().timeIntervalSince(clock)<12 && last<2.5 {
    RunLoop.main.run(until: Date(timeIntervalSinceNow:0.006))
    if item.status == .failed { print(item.error as Any); exit(1) }
    let at = player.currentTime()
    var stamp = CMTime.invalid
    if output.hasNewPixelBuffer(forItemTime:at), let buf = output.copyPixelBuffer(forItemTime:at,itemTimeForDisplay:&stamp) {
        let now = CMTimeGetSeconds(stamp)
        if first<0 { first=now }
        if frames==0 {
            print("Dimensions",CVPixelBufferGetWidth(buf),CVPixelBufferGetHeight(buf))
            print("Transfer",CVBufferCopyAttachment(buf,kCVImageBufferTransferFunctionKey,nil) as Any)
        }
        if frames%15==0 {
            CVPixelBufferLockBaseAddress(buf,.readOnly)
            let addr = CVPixelBufferGetBaseAddressOfPlane(buf,0)!.assumingMemoryBound(to:UInt16.self)
            let pitch = CVPixelBufferGetBytesPerRowOfPlane(buf,0)/2
            for y in stride(from:0,to:CVPixelBufferGetHeight(buf),by:9) {
                for x in stride(from:0,to:CVPixelBufferGetWidth(buf),by:9) {
                    let code = Int(addr[y*pitch+x]>>6)
                    levels = (min(levels.0,code),max(levels.1,code))
                }
            }
            CVPixelBufferUnlockBaseAddress(buf,.readOnly)
        }
        frames += 1
        last = now
    }
}
player.pause()
print("AVPlayer distinct samples",frames,"from",first,"to",last,"10-bit Y range",levels)
if frames < 10 || last-first < 1.5 || levels.1-levels.0 < 100 { exit(1) }
