// Fit3 Livre — experimental local health import. GPL-3.0-only.
import Foundation
import Combine
import HealthKit
import CryptoKit
import Fit3Kit

final class HealthBridge: ObservableObject {
    static let shared = HealthBridge()
    @Published private(set) var status = "Saúde ainda não ativado"
    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: "health.enabled")
    @Published private(set) var pendingCount = 0
    private let store = HKHealthStore()
    private var exporting = false
    private struct Entry: Codable { let sample: Fit3HealthSample; let version: Int; var saved: Bool }
    private var entries: [String:Entry] = [:]
    private var loaded = false

    private func directory() throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in:.userDomainMask, appropriateFor:nil, create:true).appendingPathComponent("Fit3Health",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication])
        var url = folder; var resource = URLResourceValues(); resource.isExcludedFromBackup = true
        try url.setResourceValues(resource)
        return url
    }
    private func load() throws {
        guard !loaded else { return }
        let file = try directory().appendingPathComponent("samples.json")
        if FileManager.default.fileExists(atPath:file.path) { entries = try JSONDecoder().decode([String:Entry].self,from:Data(contentsOf:file)) }
        loaded = true; updateCount()
    }
    private func write(_ updated: [String:Entry]) throws {
        let file = try directory().appendingPathComponent("samples.json")
        try JSONEncoder().encode(updated).write(to:file,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
        entries = updated; updateCount()
    }
    private func updateCount() { pendingCount = entries.values.filter { !$0.saved }.count }
    private func object(for key: String, entry: Entry) -> HKSample? {
        let s = entry.sample
        let metadata: [String:Any] = [HKMetadataKeySyncIdentifier:"br.fit3livre."+key,HKMetadataKeySyncVersion:entry.version]
        if s.kind == .sleepStage {
            guard let type = HKObjectType.categoryType(forIdentifier:.sleepAnalysis) else { return nil }
            let stage: HKCategoryValueSleepAnalysis
            switch Int(s.value) { case 40001: stage = .awake; case 40002: stage = .asleepCore; case 40003: stage = .asleepDeep; case 40004: stage = .asleepREM; default: return nil }
            return HKCategorySample(type:type,value:stage.rawValue,start:s.start,end:s.end,metadata:metadata)
        }
        let id: HKQuantityTypeIdentifier; let unit: HKUnit; let value: Double
        switch s.kind {
        case .steps: id = .stepCount; unit = .count(); value = s.value
        case .distance: id = .distanceWalkingRunning; unit = .meter(); value = s.value
        case .calories: id = .activeEnergyBurned; unit = .kilocalorie(); value = s.value
        case .heartRate: id = .heartRate; unit = HKUnit.count().unitDivided(by:.minute()); value = s.value
        case .oxygen: id = .oxygenSaturation; unit = .percent(); value = s.value / 100
        case .sleepStage: return nil
        }
        guard let type = HKObjectType.quantityType(forIdentifier:id) else { return nil }
        return HKQuantitySample(type:type,quantity:HKQuantity(unit:unit,doubleValue:value),start:s.start,end:s.end,metadata:metadata)
    }
    private var types: Set<HKSampleType> {
        var types = Set<HKSampleType>()
        let identifiers: [HKQuantityTypeIdentifier] = [.stepCount,.distanceWalkingRunning,.activeEnergyBurned,.heartRate,.oxygenSaturation]
        for id in identifiers {
            if let type = HKObjectType.quantityType(forIdentifier:id) { types.insert(type) }
        }
        if let type = HKObjectType.categoryType(forIdentifier:.sleepAnalysis) { types.insert(type) }
        return types
    }
    func authorize(completion: @escaping (Bool)->Void) {
        guard HKHealthStore.isHealthDataAvailable() else { status = "HealthKit indisponível"; completion(false); return }
        store.requestAuthorization(toShare:types,read:[]) { [weak self] ok,error in
            DispatchQueue.main.async {
                guard let self else { completion(false); return }
                guard ok else { self.status = error?.localizedDescription ?? "Autorização não concluída"; completion(false); return }
                let any = self.types.contains { self.store.authorizationStatus(for:$0) == .sharingAuthorized }
                guard any else { self.status = "Nenhuma permissão de gravação concedida"; completion(false); return }
                self.enabled = true; UserDefaults.standard.set(true,forKey:"health.enabled")
                self.status = "Permissões configuradas; aguardando medições"
                self.exportPending(); completion(true)
            }
        }
    }
    func disable() { enabled = false; UserDefaults.standard.set(false,forKey:"health.enabled"); status = "Sincronização pausada" }
    /// Acknowledge only after local persistence. Unknown formats are not exported, and are
    /// retained in a protected local archive for future decoder updates. No upload.
    func accept(_ packet: [UInt8], device: String) throws {
        guard enabled else { throw Fit3Error("Saúde desativado") }
        try load()
        let folder = try directory().appendingPathComponent("packets",isDirectory:true)
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication])
        let digest = SHA256.hash(data:Data(packet)).map { String(format:"%02x",$0) }.joined()
        let file = folder.appendingPathComponent("\(device)-\(digest).bin")
        if !FileManager.default.fileExists(atPath:file.path) {
            // Fail closed when storage reaches a bounded limit; do not acknowledge discarded data.
            let files = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:[.fileSizeKey])
            let used = files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0) }
            guard used + packet.count <= 32*1024*1024 else { throw Fit3Error("Arquivo de saúde atingiu o limite local") }
            try Data(packet).write(to:file,options:[.atomic,.completeFileProtectionUntilFirstUserAuthentication])
        }
        guard let records = HealthCodec.samples(packet) else { status = "Pacote armazenado; formato ainda não importado"; return }
        var updated = entries
        for record in records {
            let key = device+":"+record.key
            if let old = updated[key], old.sample == record { continue }
            if record.kind == .sleepStage && updated.contains(where: { item in
                item.key != key && item.key.hasPrefix(device+":") && item.value.sample.kind == .sleepStage && item.value.sample.start < record.end && item.value.sample.end > record.start
            }) { continue } // reject ambiguous overlapping stages rather than invent sleep
            updated[key] = Entry(sample:record,version:(updated[key]?.version ?? 0)+1,saved:false)
        }
        try write(updated); status = "Medições recebidas da pulseira"; exportPending()
    }
    func exportPending() {
        guard enabled, !exporting else { return }
        do { try load() } catch { status = "Não foi possível ler o arquivo local"; return }
        guard let item = entries.first(where: { !$0.value.saved && object(for:$0.key,entry:$0.value).map { store.authorizationStatus(for:$0.sampleType) == .sharingAuthorized } == true }),
              let sample = object(for:item.key,entry:item.value) else {
            status = pendingCount == 0 ? "Nenhuma medição pendente" : "Medições aguardando permissão no Saúde"; return
        }
        exporting = true
        store.save(sample) { [weak self] ok,error in DispatchQueue.main.async {
            guard let self else { return }; self.exporting = false
            if ok {
                var updated = self.entries
                if let latest = updated[item.key], latest.version == item.value.version { updated[item.key]?.saved = true }
                do { try self.write(updated); self.status = "Medição enviada ao Saúde"; self.exportPending() }
                catch { self.status = "Falha ao atualizar controle local" }
            } else { self.status = "Falha HealthKit: \(error?.localizedDescription ?? "verifique permissões")" }
        } }
    }
}
