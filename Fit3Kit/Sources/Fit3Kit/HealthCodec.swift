// GPL-3.0-only. Experimental port of Fit3HealthCodec, Fit3VitalCodec,
// Fit3Sleep and Fit3HealthLargeDataReceiver from yuriyurin/Fit3-App.
import Foundation

public struct Fit3HealthSample: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case steps, distance, calories, heartRate, oxygen, sleepStage }
    public let kind: Kind
    public let start: Date
    public let end: Date
    public let value: Double
    public var key: String { "\(kind.rawValue):\(Int64(start.timeIntervalSince1970))" }
    public init(_ kind: Kind, _ start: Date, _ end: Date, _ value: Double) {
        self.kind = kind; self.start = start; self.end = end; self.value = value
    }
}

public enum HealthCodec {
    public static let probe: [UInt8] = [0x34]
    private static let epoch: Double = 631_152_000
    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32? {
        SAMessage.readLEInt32(b, i).map { UInt32(bitPattern: $0) }
    }
    private static func u16(_ b: [UInt8], _ i: Int) -> Int? {
        guard i >= 0, i + 2 <= b.count else { return nil }
        return Int(b[i]) | (Int(b[i+1]) << 8)
    }
    private static func date(_ b: [UInt8]) -> Date? { u32(b, 0).map { Date(timeIntervalSince1970: Double($0) + epoch) } }
    private static func param(_ id: UInt8, _ text: String) -> [UInt8] {
        let bytes = Array(text.utf8); precondition(bytes.count < 256)
        return [id, UInt8(bytes.count)] + bytes
    }
    public static func requestData(sequence: Int, now: Date = Date()) -> [UInt8] {
        let end = UInt32(max(0, min(Double(UInt32.max), now.timeIntervalSince1970 - epoch)))
        var b: [UInt8] = [3]
        b += SAMessage.shortParam(0xe0, sequence)
        b += [5,25,1,0,2,0,0,3,4,51]
        b += SAMessage.intParam(4,0); b += SAMessage.intParam(5,0)
        b += SAMessage.intParam(6,Int32(bitPattern:end)); b += [7,1]
        return b
    }
    public static func controlReply(_ b: [UInt8]) -> [UInt8]? {
        guard let h = SAMessage.parseHeader(b), h.type == SAMessage.typeRequest else { return nil }
        switch h.id {
        case 34:
            guard b.count >= 8, b[1] == 2, b[2] == 0xe0, b[5] == 0xe1,
                  let seq = u16(b,3), let ver = u16(b,6) else { return nil }
            var r: [UInt8] = [0xe2,6,0xd0,2,0xd1,0]
            r += SAMessage.intParam(0xd2,7_006_011); r += SAMessage.intParam(0xd3,6_040_000)
            r += SAMessage.shortParam(0xe0,seq); r += SAMessage.shortParam(0xe1,ver)
            return r
        case 32:
            guard b.count >= 5, b[2] == 0xe0, let seq = u16(b,3) else { return nil }
            var r: [UInt8] = [0xe0,13]; r += SAMessage.shortParam(0xe0,seq)
            r += [0xa1,4,0x51]; r += SAMessage.intParam(0xa2,7_006_011)
            r += param(0xc0,"com.samsung.android.app.shealth.RESPONSE_CAPABILITY")
            r += param(0xc1,"shealth"); r += param(0xc2,"wearable")
            r += param(0xae,#"{"pedometer":4}"#)
            r += param(0xaf,#"{"wearable_messaging":true,"compression":true,"wm_chunk_size":10000,"sync_duration":30,"blob_compression":true}"#)
            r += param(0xb1,#"{"common_sync":"com.samsung.android.app.shealth.wearable.syncmanager"}"#)
            r += param(0xb3,#"{"pedometer_sync":{"support_wearable_all_step":true},"goal_support":{"pedometer":1,"floor":1,"water":0},"daily_activity":{"support":false},"dashboard_config_sync":{"version":1000,"is_support":true}}"#)
            r += param(0xac,#"{"os":"android","os_version":"16","country_iso":"","one_ui_version":-1}"#)
            r += param(0xc3,#"{"message_version":5.18,"message_support":true,"message_compression":true,"message_compression_format":"gzip","message_size":10000}"#)
            r += param(0xad,#"{"support":false,"target_list":"settings.band.manage_exercises"}"#)
            return r
        case 1: return [0x41]
        case 4: return [0x44]
        case 3:
            guard b.count >= 4, b[1] == 0xe0 else { return nil }
            return [0x43,0xe0,b[2],b[3],4,2,1,1]
        default: return nil
        }
    }
    public static func syncAck(_ b: [UInt8]) -> [UInt8]? {
        guard b.count >= 6, b[0] == 0x82, b[2] == 0xe0 else { return nil }
        return [0x42,2,0xe0,b[3],b[4],4,2,1,1]
    }
    private static func valid(_ start: Date, _ end: Date, _ now: Date) -> Bool {
        start.timeIntervalSince1970 >= 946_684_800 && end >= start && end <= now.addingTimeInterval(300) && end.timeIntervalSince(start) <= 36*3600
    }
    public static func samples(_ b: [UInt8], now: Date = Date()) -> [Fit3HealthSample]? {
        guard b.count >= 7, b[0] == 0x82, b[2] == 0xe0 else { return nil }
        let type = Int(b[5]); var i = 6; var result: [Fit3HealthSample] = []
        guard [7,10,17,112].contains(type) else { return nil } // no invented stages or daily totals
        for _ in 0..<10000 {
            guard i < b.count, b[i] <= 1 else { return nil }
            let more = b[i]; i += 1
            var fields: [Int:[UInt8]] = [:]
            if type == 7 || type == 17 {
                let expected = type == 7 ? [5,1,2,3,16,17,18,19,20,21,22,23] : [1,2,3,5,82,85,151,153]
                for n in 0..<expected.count {
                    guard i < b.count else { return nil }
                    let id = Int(b[i]); i += 1
                    guard (type == 7 ? id == expected[n] : expected.contains(id)), fields[id] == nil else { return nil }
                    let width = type == 7 && id == 23 ? 1 : (id == 85 ? 16 : 4)
                    guard i + width <= b.count else { return nil }
                    fields[id] = Array(b[i..<i+width]); i += width
                }
            } else {
                guard let size = u32(b,i), size > 0, size <= 65_536 else { return nil }
                i += 4; let end = i + Int(size); guard end <= b.count else { return nil }
                while i < end {
                    let id = Int(b[i]); i += 1
                    let width: Int
                    if [1,2,3,5,151,153].contains(id) { width = 4 }
                    else if type == 10 {
                        switch id { case 32...35: width = 1; case 36: width = -1; case 37: width = 2; default: return nil }
                    } else {
                        switch id { case 117: width = 16; case 169...172: width = 1; case 173: width = 2; case 174: width = 4; case 175: width = -1; default: return nil }
                    }
                    if width < 0 {
                        guard i+4 <= end, let len = u32(b,i), len <= 65_536, i+4+Int(len) <= end else { return nil }; i += 4+Int(len)
                    } else {
                        guard i+width <= end, fields[id] == nil else { return nil }
                        fields[id] = Array(b[i..<i+width]); i += width
                    }
                }
            }
            func number(_ id: Int) -> UInt32? { fields[id].flatMap { u32($0,0) } }
            func timestamp(_ id: Int) -> Date? { fields[id].flatMap(date) }
            if type == 7 {
                guard let start = timestamp(1), let end = timestamp(2), valid(start,end,now), end > start,
                      let count = number(16), count <= 100_000, let d = number(17), let c = number(19),
                      let walk = number(21), let run = number(20), walk <= count, run <= count else { return nil }
                let distance = Double(Float(bitPattern:d)), calories = Double(Float(bitPattern:c))
                guard distance.isFinite, calories.isFinite, (0...100_000).contains(distance), (0...10_000).contains(calories) else { return nil }
                result += [.init(.steps,start,end,Double(count)), .init(.distance,start,end,distance), .init(.calories,start,end,calories)]
            } else if type == 17 {
                guard let start = timestamp(1), let end = timestamp(2), valid(start,end,now), end > start,
                      let kind = number(82), (40001...40004).contains(kind) else { return nil }
                result.append(.init(.sleepStage,start,end,Double(kind)))
            } else {
                guard let at = timestamp(2) ?? timestamp(1), valid(at,at,now), let v = fields[type == 10 ? 32 : 169]?.first else { return nil }
                let value = Double(v)
                guard (type == 10 ? (25...250).contains(Int(v)) : (50...100).contains(Int(v))) else { return nil }
                result.append(.init(type == 10 ? .heartRate : .oxygen,at,at,value))
            }
            if more == 0 { return result }
        }
        return nil
    }
}

public final class HealthChunks {
    public struct Result { public let payload: [UInt8]?; public let reply: [UInt8]? }
    private var bytes: [UInt8] = []; private var next = 0
    public init() {}
    public func reset() { bytes.removeAll(); next = 0 }
    public func accept(_ b: [UInt8]) -> Result? {
        guard let h = b.first, h & 63 == 63 else { return nil }
        func ack(_ n: Int, _ ok: Bool) -> [UInt8] { [62,ok ? 9 : 8] + SAMessage.le(UInt32(clamping:n)) }
        guard b.count >= 6, let raw = SAMessage.readLEInt32(b,2) else { reset(); return Result(payload:nil,reply:ack(0,false)) }
        let n = Int(UInt32(bitPattern:raw)), flag = Int(b[1] & 3)
        if flag == 0 && n == 0 { reset() }
        guard flag <= 2, (flag == 0) == (n == 0), n == next, next < 256, bytes.count+b.count-6 <= 1_048_576 else {
            reset(); return Result(payload:nil,reply:ack(n,false))
        }
        bytes += b.dropFirst(6); next += 1
        if flag != 2 { return Result(payload:nil,reply:nil) }
        let result = Result(payload:bytes,reply:ack(next,true)); reset(); return result
    }
}
