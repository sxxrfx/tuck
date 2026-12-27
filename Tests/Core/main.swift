import Darwin
import Foundation

typealias Disk = MadeUpDisk

var wanted = Array(CommandLine.arguments.dropFirst()), failed = 0, passed = 0, said = 0, notes: [String] = []
func number(_ name: String) -> Int? { getenv(name).flatMap { Int(String(cString: $0)) } }
func note(_ line: String) { notes.append(line) }

func expect(_ fine: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    if fine { return }
    said += 1
    if said <= 5 { print("    line \(line): \(what())") }
}

func test(_ name: String, _ body: () throws -> Void) {
    guard wanted.isEmpty || wanted.contains(where: name.contains) else { return }
    let start = DispatchTime.now().uptimeNanoseconds
    (said, notes) = (0, [])
    do { try body() } catch { expect(false, "it threw \(error)") }
    let time = String(format: "%.0f ms", Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    if said == 0 { passed += 1 } else { failed += 1 }
    print("\(said == 0 ? "ok " : "NO ") \(name) (\(([time] + notes).joined(separator: ", ")))\(said > 5 ? " and \(said - 5) more" : "")")
}

words()
panels()
saving()
print("\(passed) of \(passed + failed) hold")
exit(failed == 0 ? 0 : 1)
