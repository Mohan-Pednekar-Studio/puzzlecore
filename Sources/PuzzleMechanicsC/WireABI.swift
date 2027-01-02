import Foundation
import PuzzleMechanics

/// Public C ABI, separate from both the native Swift product and the puzzle rules.
/// The caller owns the request, response and count buffers for the entire call.
/// No Swift allocations or borrowed pointers cross the boundary.
private enum WireABIStatus: Int32 {
    case ok = 0, invalidArguments = 1, insufficientCapacity = 2, responseTooLarge = 3
}
private let maximumResponseBytes = 65_536

// Swift 6.0-compatible C export; the Android SDK's documentation still describes
// this form. The supported 6.3 @c spelling can be adopted separately once the
// compatibility toolchain moves forward. Link-test this symbol from actual C.
@_cdecl("puzzle_wire_v1_handle")
public func puzzleWireV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: PuzzleWire.maximumRequestBytes, handler: PuzzleWire.handle)
}

/// Separate ABI symbol: old board requests remain byte-for-byte compatible.
@_cdecl("practice_wire_v1_handle")
public func practiceWireV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: PracticeWire.maximumRequestBytes, handler: PracticeWire.handle)
}

/// Additional local-practice ABI: v1 symbols and request contracts stay intact.
@_cdecl("practice_wire_v2_handle")
public func practiceWireV2Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: PracticeWireV2.maximumRequestBytes, handler: PracticeWireV2.handle)
}

/// Separate explicit Check API with the existing bounded caller-owned ABI.
@_cdecl("practice_check_v1_handle")
public func practiceCheckV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: PracticeCheckV1.maximumRequestBytes, handler: PracticeCheckV1.handle)
}

/// Separate picture-piece local practice; existing wire and catalog bytes unchanged.
@_cdecl("picture_jigsaw_wire_v1_handle")
public func pictureJigsawWireV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: PictureJigsawWireV1.maximumRequestBytes, handler: PictureJigsawWireV1.handle)
}

/// Dedicated clue-loop local practice. This symbol permits its
/// independently bounded 32 KiB input history; old helpers and limits stay intact.
@_cdecl("clue_loop_fence_wire_v1_handle")
public func clueLoopFenceWireV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: ClueLoopFenceWireV1.maximumRequestBytes,
               handler: ClueLoopFenceWireV1.handle)
}

/// Dedicated bridge-network local practice. Existing request bounds remain independent.
@_cdecl("bridge_network_wire_v1_handle")
public func bridgeNetworkWireV1Handle(
    _ request: UnsafePointer<UInt8>?,
    _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    handleWire(request, requestBytes, response, responseCapacity, responseBytes,
               maximumRequestBytes: BridgeNetworkWireV1.maximumRequestBytes,
               handler: BridgeNetworkWireV1.handle)
}

/// Request-free, read-only versioned mechanical capability inventory.
/// The caller owns the count and buffer exactly as for the existing wires.
@_cdecl("practice_capabilities_v1_read")
public func practiceCapabilitiesV1Read(
    _ response: UnsafeMutablePointer<UInt8>?,
    _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?
) -> Int32 {
    guard let responseBytes else { return WireABIStatus.invalidArguments.rawValue }
    responseBytes.pointee = 0
    guard responseCapacity == 0 || response != nil else {
        return WireABIStatus.invalidArguments.rawValue
    }
    guard let payload = try? PracticeCapabilities.encodedJSON(), !payload.isEmpty,
          payload.count <= maximumResponseBytes else {
        return WireABIStatus.responseTooLarge.rawValue
    }
    let required = UInt32(payload.count)
    responseBytes.pointee = required
    guard responseCapacity >= required, let response else {
        return WireABIStatus.insufficientCapacity.rawValue
    }
    payload.copyBytes(to: response, count: Int(required))
    return WireABIStatus.ok.rawValue
}

private func handleWire(
    _ request: UnsafePointer<UInt8>?, _ requestBytes: UInt32,
    _ response: UnsafeMutablePointer<UInt8>?, _ responseCapacity: UInt32,
    _ responseBytes: UnsafeMutablePointer<UInt32>?,
    maximumRequestBytes: Int, handler: (Data) -> Data
) -> Int32 {
    guard let responseBytes else { return WireABIStatus.invalidArguments.rawValue }
    responseBytes.pointee = 0
    guard responseCapacity == 0 || response != nil else {
        return WireABIStatus.invalidArguments.rawValue
    }

    let data: Data
    if requestBytes > UInt32(maximumRequestBytes) {
        // The oversized request never dereferences the caller's pointer or
        // allocates according to its untrusted size; use the same wire error.
        data = Data(repeating: 0, count: maximumRequestBytes + 1)
    } else if requestBytes == 0 {
        data = Data()
    } else {
        guard let request else { return WireABIStatus.invalidArguments.rawValue }
        // Copy before writing any response; no borrowed input survives the call.
        data = Data(bytes: request, count: Int(requestBytes))
    }
    let payload = handler(data)
    guard payload.count <= maximumResponseBytes else {
        return WireABIStatus.responseTooLarge.rawValue
    }
    let required = UInt32(payload.count)
    responseBytes.pointee = required
    guard responseCapacity >= required, let response else {
        return WireABIStatus.insufficientCapacity.rawValue
    }
    // All-or-nothing: never write a partial response, a terminator or an
    // additional byte; no caller needs to free an engine-owned allocation.
    payload.copyBytes(to: response, count: Int(required))
    return WireABIStatus.ok.rawValue
}
