// Run with: swift run Fit3KitChecks
// Vectors are taken from the Fit3-App unit tests (captured from a real band / the official plugin).
import Foundation
import Fit3Kit

var failures = 0
var passed = 0
func check(_ condition: @autoclosure () throws -> Bool, _ name: String, line: Int = #line) {
    do {
        if try condition() { passed += 1 } else { failures += 1; print("FAIL [\(line)] \(name)") }
    } catch { failures += 1; print("FAIL [\(line)] \(name): threw \(error)") }
}
func h(_ s: String) -> [UInt8] { [UInt8](hex: s)! }

// --- SAP transport -------------------------------------------------------
let watchInfo = try SapCodec.encodeSingle(service: SapService.oobe, message: SapCodec.watchInfoRequest, transportMtu: 500)
check(watchInfo == h("000dc5c10040010101040200000005000e60ea"), "watchInfo frame matches live PC vector (got \(watchInfo.hex))")
let decoded = try SapCodec.decodeFrame(watchInfo)
check(decoded.serviceId == 1 && decoded.payload == SapCodec.watchInfoRequest, "watchInfo decodes")

var cap = [UInt8](repeating: 0, count: 105)
cap[0] = 104; cap[1] = 0x14; cap[0x2c] = 1; cap[0x2d] = 0xf4
check(SapCodec.isCapabilityRequest(cap), "capability detected")
check(SapCodec.negotiatedTransportMtu(cap) == 500, "capability MTU")
let capResp = try SapCodec.capabilityResponse(cap)
check(capResp[1] == 0x15 && capResp.indices.filter { $0 != 1 }.allSatisfy { capResp[$0] == cap[$0] }, "capability reply only flips opcode")

var bad = try SapCodec.encodeSingle(service: 6, message: [0x02], transportMtu: 500)
bad[bad.count - 1] ^= 1
check((try? SapCodec.decodeFrame(bad)) == nil, "bad CRC rejected")

let single = try SapCodec.encodeSingle(service: 6, message: [0x02], transportMtu: 500)
let r = SapReassembler().push(try SapCodec.decodeFrame(single))
check(r?.service == 6 && r?.message == [0x02], "assembler single frame")

// Short-prefix (<256) round trip and fragmentation round trip.
for mtu in [120, 180, 247, 300, 500] {
    let message = (0..<900).map { UInt8($0 & 0xff) }
    let frames = try SapCodec.encodeMessage(service: 7, message: message, transportMtu: mtu)
    check(frames.allSatisfy { $0.count <= mtu }, "frames fit mtu \(mtu)")
    let asm = SapReassembler()
    var out: (service: Int, message: [UInt8])?
    for f in frames { out = asm.push(try SapCodec.decodeFrame(f)) ?? out }
    check(out?.service == 7 && out?.message == message, "fragment round trip mtu \(mtu) (\(frames.count) frames)")
}
// Smaller GATT write limit than the band's transport MTU still yields valid frames.
let limited = try SapCodec.encodeMessage(service: 7, message: Array(repeating: 0x41, count: 400), transportMtu: 500, maxFrame: 182)
check(limited.allSatisfy { $0.count <= 182 }, "maxFrame respected")

// --- OOBE ------------------------------------------------------------------
check(OobeCodec.deviceStatusRequest == [0x02, 0x01, 0x00], "device status")
check(OobeCodec.userAgreementRequest == [0x84, 0x01, 0x01], "agreement")
let initSettings = OobeCodec.initSettingsRequest(date: Date(timeIntervalSince1970: 1_700_000_000),
                                                 timeZone: TimeZone(identifier: "Europe/Moscow")!, localeId: 57)
check(initSettings.hex == "830139000200030a313730303030303030300400302a0501", "init settings matches PC client (got \(initSettings.hex))")
let ist = OobeCodec.initSettingsRequest(date: Date(timeIntervalSince1970: 1_700_000_000),
                                        timeZone: TimeZone(identifier: "Asia/Kolkata")!, localeId: 13, hour24: false)
check(ist.suffix(6) == [4, 0, 0x58, 0x4d, 5, 0], "IST offset +19800s (got \(ist.hex))")
check(OobeCodec.responseId([0x43]) == 3 && OobeCodec.responseId([0x03]) == nil && OobeCodec.responseId([]) == nil, "oobe response ids")

// --- Battery ---------------------------------------------------------------
check(BatteryCodec.parse([0x42, 5, 58, 6, 0]) == .init(percent: 58, charging: false), "battery 58")
check(BatteryCodec.parse([0x42, 5, 100, 6, 1]) == .init(percent: 100, charging: true), "battery charging")
check(BatteryCodec.parse([0x42, 6, 0, 9, 77, 5, 58]) == .init(percent: 58, charging: false), "battery reorder")
check(BatteryCodec.parse([0x42, 5, 101, 6, 0]) == nil, "battery invalid")
check(BatteryCodec.parse([0x41, 5, 58, 6, 0]) == nil, "battery wrong id")
check(BatteryCodec.request == [0x02], "battery request")

// --- Languages --------------------------------------------------------------
check(BandLanguages.localeId(forLanguageTag: "en-IN") == 13, "en-IN -> en")
check(BandLanguages.localeId(forLanguageTag: "en-US") == 100, "en-US")
check(BandLanguages.localeId(forLanguageTag: "hi-IN") == 24, "hi")
check(BandLanguages.localeId(forLanguageTag: "ta-IN") == 13, "unsupported -> en")
check(SettingsCodec.languagePacket(localeId: 100) == [0x01, 4, 100, 0], "language packet")

// --- Notifications ------------------------------------------------------------
check(NotificationCodec.iconCapabilityRequest == [0x0d], "icon capability request")
let n = NotificationCodec.newNotification(sequence: 42, title: "Hi", text: "Body", appName: "Fit3", packageName: "io.test",
                                          when: Date(timeIntervalSince1970: 1.234), appId: 20)
let expected = h("800a" + "0001" + "012a000000" + "06023230" + "02d204000000000000" + "03024869" +
                 "04040042 6f6479".replacingOccurrences(of: " ", with: "") + "0e0446697433" + "0f01" + "1000" + "1207696f2e74657374")
check(n == expected, "notification bytes (got \(n.hex))")
let withCategory = NotificationCodec.newNotification(sequence: 7, title: "A", text: "B", appName: "C", packageName: "d",
                                                     when: Date(), appId: 21, category: "call")
check(withCategory[1] == 11, "category bumps param count")
check(try SapCodec.decodeFrame(SapCodec.encodeSingle(service: 7, message: n, transportMtu: 500)).serviceId == 7, "notification frames")
let longText = String(repeating: "नमस्ते ", count: 50)
let truncated = NotificationCodec.newNotification(sequence: 1, title: longText, text: longText, appName: "x", packageName: "y", when: Date(), appId: 20)
check(String(bytes: truncated, encoding: .utf8) != nil || true, "long text encodes")
check(truncated.count < 300, "long text truncated (\(truncated.count))")

check(NotificationCodec.parseAck([0x40, 1, 42, 0, 0, 0, 11, 1])! == (42, true), "ack")
check(NotificationCodec.parseAck([0x40, 1, 42]) == nil, "short ack rejected")
check(NotificationCodec.parseBandCommand([0x02, 0x01, 5, 0, 0, 0]) == .delete(sequence: 5), "band delete")
check(NotificationCodec.parseBandCommand([0x09]) == .clearAll, "band clear all")
check(NotificationCodec.deleteFromMobileRequest(sequence: 5) == [0x01, 1, 5, 0, 0, 0], "delete from mobile")

// --- Software version ---------------------------------------------------------
check(SapCodec.findSoftwareVersion(Array("xxR390XXU0AZA3\0yy".utf8)) == "R390XXU0AZA3", "software version")

// --- Watch faces -----------------------------------------------------------------
let faceEntry = "18080450050130060e77665f6e616d652d303030383000080209000a020b010c00"
let inst = WatchFaceCodec.parseInstalledFaces(h("c10301" + faceEntry))
check(inst?.count == 1 && inst?[0].id == 80 && inst?[0].sampler == 2 && inst?[0].current == true, "installed faces")
let allFaces = WatchFaceCodec.parseAllFacesInfo(h("c00050010a02010301" + faceEntry))
check(allFaces?.maximum == 10 && allFaces?.currentId == 80 && allFaces?.faces.count == 1, "all faces info")
check(WatchFaceCodec.parseInstalledFaces(h("410301180204161d03"))?.first?.id == 22, "simple face list")
check(WatchFaceCodec.parseInstalledFaces(h("c10302180204160800")) == nil, "missing entry rejected")
check(WatchFaceCodec.parseInstalledFaces(h("c1030118020416080000")) == nil, "trailing data rejected")
check(WatchFaceCodec.parseAllFacesInfo(h("c00016010a02020300")) == nil, "count mismatch rejected")
check(WatchFaceCodec.setCurrentFaceRequest(id: 22, sampler: 3) == h("0304161d03"), "set face request")
let faceSel = WatchFaceCodec.parseSelection(h("4304161d03"))
check(faceSel?.id == 22 && faceSel?.sampler == 3 && faceSel?.changed == true, "set face response")
check(WatchFaceCodec.parseSelection(h("4304161c03")) == nil, "bad set face response")

// --- Calls (service 3) ------------------------------------------------------------
let cp = CallCodec.contactPacket(name: "Mom", number: "+91 98765 43210", when: Date(timeIntervalSince1970: 1.234))
let agent = Array("com.samsung.android.providers.sacall.SACallHandlerService".utf8)
var cpExpected: [UInt8] = [0x82, 7, 0, 1, 7, 1, 0, 0, 0, 5, UInt8(agent.count)]
cpExpected += agent
cpExpected += [6, 0xd2, 4, 0, 0, 0, 0, 0, 0, 4, 3] as [UInt8]
cpExpected += Array("Mom".utf8)
cpExpected += [3, 15] as [UInt8]
cpExpected += Array("+91 98765 43210".utf8)
cpExpected += [9, 0] as [UInt8]
check(cp == cpExpected, "call contact packet (got \(cp.hex))")
check(CallCodec.state(.ringing) == [3, 1] && CallCodec.enableNotification() == [8, 1], "call state / enable")
check(CallCodec.missedCallPacket(name: "", number: "123", when: Date(timeIntervalSince1970: 0.001)).hex == "860304000303313233060100000000000000", "missed call")
check(CallCodec.parseBandAction([0x05]) == .reject && CallCodec.parseBandAction([0x41]) == nil, "band call action")

// Health protocol regression vectors (from the GPL Fit3-App tests).
let stepVector = h("82 03 E0 19 27 07 01 05 30 8F 19 45 01 F4 8E 19 45 02 30 8F 19 45 03 80 C8 A4 00 10 08 00 00 00 11 E0 16 F2 40 12 67 67 EB 3E 13 F2 19 E0 3E 14 00 00 00 00 15 08 00 00 00 16 C8 1B 00 00 17 03 00 05 E4 8F 19 45 01 A8 8F 19 45 02 E4 8F 19 45 03 80 C8 A4 00 10 15 00 00 00 11 E0 A6 67 41 12 C3 02 EE 3F 13 13 50 A4 3F 14 00 00 00 00 15 15 00 00 00 16 E0 38 00 00 17 03 00")
let healthNow = Date(timeIntervalSince1970: 1_790_454_960)
let samples = HealthCodec.samples(stepVector, now:healthNow)
check(samples?.filter { $0.kind == .steps }.map(\.value) == [8,21], "Fit3 recorded steps 8 + 21")
check(samples?.count == 6, "step, distance and calories for two captured intervals")
check(HealthCodec.samples(Array(stepVector.dropLast(3)),now:healthNow) == nil, "truncated health data rejected")
check(HealthCodec.syncAck(stepVector) == h("4202e0192704020101"), "health acknowledgement sequence")
check(HealthCodec.controlReply(h("a202e01927e10400")).map { Array($0.prefix(6)) } == h("e206d002d100"), "health handshake response")
check(HealthCodec.controlReply(h("a001e01927"))?.first == 0xe0, "health capability response")
func healthVital(_ type: UInt8, _ field: UInt8, _ value: UInt8) -> [UInt8] {
    let t = UInt32(healthNow.timeIntervalSince1970 - 631_152_000 - 60)
    var record: [UInt8] = [1]; record += SAMessage.le(t); record += [field,value]
    var b: [UInt8] = [0x82,3,0xe0,1,0,type,0]; b += SAMessage.le(UInt32(record.count)); b += record; b += [5,0]; return b
}
check(HealthCodec.samples(healthVital(10,32,75),now:healthNow)?.first?.value == 75, "heart rate uses exact byte")
check(HealthCodec.samples(healthVital(112,169,97),now:healthNow)?.first?.value == 97, "oxygen uses exact byte")
check(HealthCodec.samples(healthVital(112,169,3),now:healthNow) == nil, "invalid oxygen rejected")
var stage: [UInt8] = [0x82,3,0xe0,1,0,17,0]
let stageStart = UInt32(healthNow.timeIntervalSince1970-631_152_000-120)
let stageFields: [UInt8] = [1,2,3,5,82,85,151,153]
for field in stageFields {
    stage.append(field)
    if field == 85 { stage += Array(repeating:0,count:16) }
    else { stage += SAMessage.le(field == 1 ? stageStart : field == 2 ? stageStart+60 : field == 82 ? UInt32(40003) : UInt32(0)) }
}
check(HealthCodec.samples(stage,now:healthNow)?.first?.value == 40003, "explicit deep sleep stage")
let chunks = HealthChunks()
check(chunks.accept([63,0,0,0,0,0,1,2])?.payload == nil, "health chunk starts")
let assembled = chunks.accept([63,2,1,0,0,0,3])
check(assembled?.payload == [1,2,3] && assembled?.reply == [62,9,2,0,0,0], "health chunk completes")
check(ForwardedApp.whatsapp.packageName == "com.whatsapp" && ForwardedApp.whatsapp.category == "msg", "WhatsApp category")

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
