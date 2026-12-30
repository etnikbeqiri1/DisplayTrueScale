import CoreGraphics
import Foundation
import IOKit

@_silgen_name("CGSGetNumberOfDisplayModes")
func CGSGetNumberOfDisplayModes(_ display: CGDirectDisplayID, _ count: UnsafeMutablePointer<Int32>) -> Int32

@_silgen_name("CGSGetDisplayModeDescriptionOfLength")
func CGSGetDisplayModeDescriptionOfLength(_ display: CGDirectDisplayID, _ index: Int32, _ buffer: UnsafeMutableRawPointer, _ length: Int32) -> Int32

@_silgen_name("CGSGetCurrentDisplayMode")
func CGSGetCurrentDisplayMode(_ display: CGDirectDisplayID, _ mode: UnsafeMutablePointer<Int32>) -> Int32

@_silgen_name("CGSConfigureDisplayMode")
func CGSConfigureDisplayMode(_ config: CGDisplayConfigRef?, _ display: CGDirectDisplayID, _ mode: Int32) -> Int32

@_silgen_name("SLSGetDisplayOutputModeLinkDescriptions")
func SLSGetDisplayOutputModeLinkDescriptions(_ display: CGDirectDisplayID, _ mode: Int32, _ buffer: UnsafeMutableRawPointer, _ count: UnsafeMutablePointer<Int32>, _ currentIndex: UnsafeMutablePointer<Int32>) -> Int32

@_silgen_name("SLSSetDisplayOutputMode")
func SLSSetDisplayOutputMode(_ display: CGDirectDisplayID, _ depthAndRange: UInt64, _ transferAndEncoding: UInt64) -> Int32

@_silgen_name("CoreDisplay_DisplayCreateInfoDictionary")
func CoreDisplay_DisplayCreateInfoDictionary(_ display: CGDirectDisplayID) -> Unmanaged<CFDictionary>?

@_silgen_name("IOAVServiceCreateWithService")
func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> Unmanaged<CFTypeRef>?

@_silgen_name("IOAVServiceReadI2C")
func IOAVServiceReadI2C(_ service: CFTypeRef, _ chipAddress: UInt32, _ offset: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> Int32

@_silgen_name("IOAVServiceWriteI2C")
func IOAVServiceWriteI2C(_ service: CFTypeRef, _ chipAddress: UInt32, _ dataAddress: UInt32, _ buffer: UnsafeMutableRawPointer, _ size: UInt32) -> Int32

enum DisplayServices {
    private typealias CanChangeBrightness = @convention(c) (CGDirectDisplayID) -> Bool
    private typealias GetBrightness = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static func symbol<Signature>(_ name: String) -> Signature? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: Signature.self)
    }

    static func canChangeBrightness(_ display: CGDirectDisplayID) -> Bool {
        let function: CanChangeBrightness? = symbol("DisplayServicesCanChangeBrightness")
        return function?(display) ?? false
    }

    static func brightness(_ display: CGDirectDisplayID) -> Double? {
        let function: GetBrightness? = symbol("DisplayServicesGetBrightness")
        var value: Float = 0
        guard let function, function(display, &value) == 0 else { return nil }
        return Double(value)
    }

    static func setBrightness(_ display: CGDirectDisplayID, _ value: Double) {
        let function: SetBrightness? = symbol("DisplayServicesSetBrightness")
        _ = function?(display, Float(value))
    }
}
