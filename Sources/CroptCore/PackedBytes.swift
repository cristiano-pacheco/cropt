/// Arithmetic on many small numbers at once.
///
/// Each `UInt64` holds 8 separate bytes, and the vector holds 8 of those. One operation on the vector
/// works on all 64 bytes together. Comparing whole frames byte by byte takes far longer, which is
/// too slow to follow a user who scrolls.
///
/// Swift can also compare `SIMD64<UInt8>` directly, but Swift 6.3 does that one byte at a time.
typealias PackedBytes = SIMD8<UInt64>

extension PackedBytes {
  static let byteCount = 64

  /// Marks every byte that differs by more than `limit`, which must be below 128.
  ///
  /// A marked byte is 1 and the others are 0.
  @inline(__always)
  func bytes(differingFrom other: PackedBytes, byMoreThan limit: UInt8) -> PackedBytes {
    let highBits = PackedBytes(repeating: 0x8080_8080_8080_8080)
    let lowBits = PackedBytes(repeating: 0x7F7F_7F7F_7F7F_7F7F)
    let everyByte: UInt64 = 0x0101_0101_0101_0101
    let limits = PackedBytes(repeating: everyByte &* UInt64(limit))
    let room = PackedBytes(repeating: everyByte &* (127 - UInt64(limit)))

    // Subtracts the low 7 bits of each byte. The extra high bit stops it from borrowing from the
    // next byte.
    let partial = (self | highBits) &- (other & lowBits)
    // Each answer below is in the high bit of its byte. The other bits mean nothing.
    let isLargerOrEqual = (self & ~other) | (~(self ^ other) & partial)
    // `self - other`, which wraps around: when `other` is larger by 1, it is 255.
    let difference = partial ^ ((self ^ ~other) & highBits)
    let isAboveLimit = ((difference & lowBits) &+ room) | difference
    let isBelowMinusLimit = ~(((difference & lowBits) &+ limits) & difference)
    let isMarked = (isLargerOrEqual & isAboveLimit) | (~isLargerOrEqual & isBelowMinusLimit)
    return (isMarked & highBits) &>> 7
  }

  /// Whether any byte differs by more than `limit`, which must be below 128.
  @inline(__always)
  func differs(from other: PackedBytes, byMoreThan limit: UInt8) -> Bool {
    // Each byte of the sum counts at most one mark per number, so it cannot overflow.
    bytes(differingFrom: other, byMoreThan: limit).wrappedSum() != 0
  }

  /// The sum of all the bytes.
  @inline(__always)
  var sumOfBytes: Int {
    let everySecondByte = PackedBytes(repeating: 0x00FF_00FF_00FF_00FF)
    // Two bytes side by side always fit in 16 bits, and so do the 8 numbers added together.
    let pairs = ((self & everySecondByte) &+ ((self &>> 8) & everySecondByte)).wrappedSum()
    // `pairs` holds four sums of 16 bits. The multiplication adds them up in the highest one.
    return Int((pairs &* 0x0001_0001_0001_0001) &>> 48)
  }
}
