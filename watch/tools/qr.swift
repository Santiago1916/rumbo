// Dibuja el código QR de la política de privacidad y comprueba que se pueda leer.
//   swift watch/tools/qr.swift        (en macOS, desde la raíz del repositorio)
// Va como imagen porque el componente `qrcode` del reloj lo deforma en algunos tamaños.
import CoreImage
import Foundation

let url = "https://github.com/Santiago1916/rumbo/blob/main/docs/PRIVACY.md"
let file = URL(fileURLWithPath: "watch/entry/src/main/js/MainAbility/common/images/privacy.png")
let margin = 3.0, scale = 6.0 // módulos en blanco alrededor y píxeles por módulo

let filter = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data(url.utf8), "inputCorrectionLevel": "L"])!
let code = filter.outputImage!
let paper = CIImage(color: .white).cropped(to: code.extent.insetBy(dx: -margin, dy: -margin))
let image = code.composited(over: paper)
    .transformed(by: CGAffineTransform(translationX: margin, y: margin))
    .transformed(by: CGAffineTransform(scaleX: scale, y: scale))

let context = CIContext(options: [.useSoftwareRenderer: true])
try context.writePNGRepresentation(of: image, to: file, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)

let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: context)!
let read = detector.features(in: CIImage(contentsOf: file)!).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
guard read == [url] else { fatalError("el código no se puede leer: \(read)") }
print("\(Int(image.extent.width)) x \(Int(image.extent.height)) píxeles: \(url)")
