import AppKit
import ObjectiveC

/// A method as it was before it was replaced.
///
/// `@safe`, because the address is private and always that of a method of AppKit.
@safe
struct OriginalMethod {
  fileprivate let implementation: IMP

  /// The method as a C function: its first parameters are the object and the selector. `type` has to
  /// match the declaration in AppKit.
  func function<Function>(_ type: Function.Type) -> Function {
    unsafe unsafeBitCast(implementation, to: type)
  }
}

/// Gives a method of AppKit another body, in this process only.
///
/// AppKit has no other way to keep a test from the screen, the keyboard and the pointer of the
/// person at this Mac. Every replacement lives in this target, so the shipped app has none.
@MainActor
enum MethodReplacement {
  /// Makes `body`, a closure that is `@convention(block)`, the method `name` of `type`. Its first
  /// parameter is the object.
  @discardableResult
  static func replace(_ name: String, of type: AnyClass, with body: Any) -> OriginalMethod {
    unsafe replace(class_getInstanceMethod(type, NSSelectorFromString(name)), name, with: body)
  }

  /// The same for a class method.
  @discardableResult
  static func replaceStatic(_ name: String, of type: AnyClass, with body: Any) -> OriginalMethod {
    unsafe replace(class_getClassMethod(type, NSSelectorFromString(name)), name, with: body)
  }

  private static func replace(
    _ method: Method?, _ name: String, with body: Any
  ) -> OriginalMethod {
    guard let method = unsafe method else {
      // Without it a test could take over the screen of the person at this Mac.
      fatalError("AppKit no longer has the method \(name)")
    }
    return unsafe OriginalMethod(
      implementation: method_setImplementation(method, imp_implementationWithBlock(body)))
  }
}
