import Darwin
import Foundation

/// What this process computes. Unlike a stopwatch, it does not depend on how busy the Mac is.
///
/// These are C APIs of the kernel, so every `unsafe` call they need stays in this file.
@MainActor
enum Computing {
  /// How long the main thread has computed since it started, in seconds.
  static var mainThreadTime: TimeInterval {
    TimeInterval(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)) / 1e9
  }

  /// The memory that macOS counts for this process, in megabytes, as Activity Monitor shows it.
  static var megabytes: Int {
    var info = task_vm_info_data_t()
    let words = MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(words)
    let status = unsafe withUnsafeMutablePointer(to: &info) { info in
      unsafe info.withMemoryRebound(to: integer_t.self, capacity: words) {
        unsafe task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return status == KERN_SUCCESS ? Int(info.phys_footprint / 1_000_000) : 0
  }

  /// Whether a thread besides the main one has something to do, also while it waits for its turn.
  static var isBackgroundBusy: Bool {
    var list: thread_act_array_t?
    var count: mach_msg_type_number_t = 0
    guard unsafe task_threads(mach_task_self_, &list, &count) == KERN_SUCCESS,
      let list = unsafe list
    else { return true }
    let own = mach_thread_self()
    let threads = unsafe UnsafeBufferPointer(start: list, count: Int(count))
    let isBusy = unsafe threads.contains { $0 != own && isRunning($0) }
    unsafe threads.forEach { unsafe mach_port_deallocate(mach_task_self_, $0) }
    unsafe mach_port_deallocate(mach_task_self_, own)
    unsafe vm_deallocate(
      mach_task_self_, vm_address_t(UInt(bitPattern: list)),
      vm_size_t(Int(count) * MemoryLayout<thread_t>.stride))
    return isBusy
  }

  private static func isRunning(_ thread: thread_t) -> Bool {
    var info = thread_basic_info()
    let words = MemoryLayout<thread_basic_info>.size / MemoryLayout<integer_t>.size
    var count = mach_msg_type_number_t(words)
    let status = unsafe withUnsafeMutablePointer(to: &info) { info in
      unsafe info.withMemoryRebound(to: integer_t.self, capacity: words) {
        unsafe thread_info(thread, thread_flavor_t(THREAD_BASIC_INFO), $0, &count)
      }
    }
    // The second one waits for the disk.
    let busyStates = [TH_STATE_RUNNING, TH_STATE_UNINTERRUPTIBLE]
    return status == KERN_SUCCESS && busyStates.contains(info.run_state)
  }
}
