import Testing
import Foundation
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
@testable import PhotoVaultCore

@Suite("Image input")
struct ImageInputTests {
    /// The test pattern, as the Pillow fixtures build it in numpy.
    static func pattern(_ w: Int, _ h: Int) -> ImageInput.RGB8 {
        var px = [UInt8](repeating: 0, count: w * h * 3)
        for y in 0..<h {
            for x in 0..<w {
                let i = (y * w + x) * 3
                px[i] = UInt8((x * 7 + y * 13) & 255)
                px[i + 1] = UInt8((x * x + 3 * y) & 255)
                px[i + 2] = UInt8(((x ^ y) * 5) & 255)
            }
        }
        return ImageInput.RGB8(width: w, height: h, pixels: px)
    }

    static func sha256(_ bytes: [UInt8]) -> String {
        SHA256.hash(data: Data(bytes)).map { String(format: "%02x", $0) }.joined()
    }

    static func sha256(_ floats: [Float]) -> String {
        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }   // little-endian on Apple silicon and Intel
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// PNG is lossless, so decoding must give back exactly the pixels written,
    /// with no colour conversion on the way.
    @Test func decodesWithoutColourConversion() throws {
        let image = Self.pattern(64, 40)
        for space in [CGColorSpace.sRGB, CGColorSpace.displayP3, CGColorSpace.adobeRGB1998] {
            let data = try Self.png(image, space: space)
            #expect(ImageInput.decode(data) == image, "colour space \(space)")
        }
    }

    @Test func greyBecomesRGB() throws {
        let grey: [UInt8] = (0..<(16 * 8)).map { UInt8($0 * 2) }
        let provider = CGDataProvider(data: Data(grey) as CFData)!
        let cg = CGImage(width: 16, height: 8, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 16,
                         space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let decoded = try #require(ImageInput.pixels(of: cg))
        #expect(decoded.pixels == grey.flatMap { [$0, $0, $0] })
    }

    static func png(_ image: ImageInput.RGB8, space: CFString) throws -> Data {
        var rgba = [UInt8]()
        for i in 0..<(image.width * image.height) {
            rgba += [image.pixels[i * 3], image.pixels[i * 3 + 1], image.pixels[i * 3 + 2], 255]
        }
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        let cg = CGImage(width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
                         bytesPerRow: image.width * 4, space: CGColorSpace(name: space)!,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                         provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let out = NSMutableData()
        let dest = try #require(CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cg, nil)
        #expect(CGImageDestinationFinalize(dest))
        return out as Data
    }
}
