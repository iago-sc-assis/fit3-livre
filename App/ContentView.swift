import SwiftUI

struct ContentView: View {
    @EnvironmentObject var band: BandManager
    @ObservedObject private var health = HealthBridge.shared
    @State private var showingScanner = false
    @State private var callsEnabled = CallMonitor.shared.enabled
    @State private var missedCalls = CallMonitor.shared.notifyMissed
    @State private var keepAlive = KeepAlive.shared.enabled

    var body: some View {
        NavigationStack {
            List {
                statusSection
                if band.hasSavedBand { actionsSection }
                Section("Apple Saúde · experimental") {
                    Text(health.status).font(.footnote).foregroundStyle(.secondary)
                    Button("Autorizar integração com Saúde") { health.authorize { ok in if ok { band.requestHealth() } } }
                    Button("Sincronizar dados da Fit3") { band.requestHealth(); health.exportPending() }
                        .disabled(!health.enabled || !band.isReady)
                    if health.pendingCount > 0 { Text("Medições pendentes: \(health.pendingCount)") }
                    if health.enabled { Button("Pausar sincronização") { health.disable() } }
                    Text("Dados ficam no iPhone. Somente registros decodificados são enviados ao Saúde. Esta integração precisa ser validada na pulseira física.").font(.caption)
                }
                alertsSection
                Section("Ajuda e diagnóstico") {
                    NavigationLink("Configurar WhatsApp e outros avisos") { ShortcutsHelpView() }
                    NavigationLink("Diagnóstico da conexão") { LogView() }
                }
            }
            .navigationTitle("Fit3 Livre")
            .sheet(isPresented: $showingScanner) { ScannerView() }
        }
    }

    private var statusSection: some View {
        Section {
            HStack(spacing: 14) {
                Image(systemName: "applewatch.side.right")
                    .font(.system(size: 36))
                    .foregroundStyle(band.isReady ? .green : .secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(band.bandName ?? "Nenhuma pulseira").font(.headline)
                    Text(band.phase.rawValue).font(.subheadline).foregroundStyle(.secondary)
                    if let v = band.softwareVersion {
                        Text("Firmware \(v)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let b = band.battery {
                    Label("\(b.percent)%", systemImage: b.charging ? "battery.100.bolt" : batteryIcon(b.percent))
                        .font(.subheadline.monospacedDigit())
                }
            }
            .padding(.vertical, 4)
            if !band.lastResult.isEmpty {
                Text(band.lastResult).font(.footnote).foregroundStyle(.secondary)
            }
            Button(band.hasSavedBand ? "Escolher outra pulseira" : "Conectar Galaxy Fit3") {
                showingScanner = true
            }
        }
    }

    private var actionsSection: some View {
        Section("Pulseira") {
            Button("Enviar notificação de teste") { band.sendTestNotification() }
                .disabled(!band.isReady)
            Button("Testar aviso de chamada (10 segundos)") { band.sendTestCall() }
                .disabled(!band.isReady)
            NavigationLink("Mostradores") { WatchFacesView() }
                .disabled(!band.isReady)
            Button("Sincronizar hora") { band.syncTime() }
                .disabled(!band.isReady)
            Button("Atualizar bateria") { band.requestBattery() }
                .disabled(!band.isReady)
            Button("Reconectar") { band.reconnect() }
            Button("Esquecer pulseira", role: .destructive) { band.forgetBand() }
        }
    }

    private var alertsSection: some View {
        Section {
            Toggle("Avisos de chamadas", isOn: $callsEnabled)
                .onChange(of: callsEnabled) { _, v in CallMonitor.shared.enabled = v }
            Toggle("Avisos de chamadas perdidas", isOn: $missedCalls)
                .onChange(of: missedCalls) { _, v in CallMonitor.shared.notifyMissed = v }
                .disabled(!callsEnabled)
            Toggle("Manter ativo em segundo plano", isOn: $keepAlive)
                .onChange(of: keepAlive) { _, v in KeepAlive.shared.enabled = v }
        } header: {
            Text("Chamadas")
        } footer: {
            Text("Manter ativo usa áudio silencioso e pode gastar mais bateria. O iOS não fornece o nome de quem está ligando.")
        }
    }

    private func batteryIcon(_ p: Int) -> String {
        switch p {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }
}

struct ScannerView: View {
    @EnvironmentObject var band: BandManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if band.discovered.isEmpty {
                        HStack {
                            ProgressView()
                            Text("Procurando pulseira…").foregroundStyle(.secondary)
                        }
                    }
                    ForEach(band.discovered) { device in
                        Button {
                            band.choose(device)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.name)
                                    Text(device.alreadyConnected ? "Conectada ao iPhone" : "Signal \(device.rssi) dBm")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                        }
                    }
                } footer: {
                    Text("Before connecting: in iPhone Settings → Bluetooth, tap ⓘ next to the band and "
                         + "choose \"Forget This Device\". Then reset the band (on the band: Settings → General → Reset) "
                         + "so it shows the pairing screen. If iOS asks to pair, accept.")
                }
                Section {
                    Toggle("Mostrar todos os dispositivos Bluetooth", isOn: $band.showAllDevices)
                        .onChange(of: band.showAllDevices) { _, _ in band.startScan() }
                }
            }
            .navigationTitle("Conectar pulseira")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Buscar novamente") { band.startScan() } }
            }
            .onAppear { band.startScan() }
            .onDisappear { band.stopScan() }
        }
    }
}

struct WatchFacesView: View {
    @EnvironmentObject var band: BandManager

    var body: some View {
        List {
            Section {
                if band.facesLoading && band.faces.isEmpty {
                    HStack { ProgressView(); Text("Carregando…").foregroundStyle(.secondary) }
                }
                ForEach(band.faces) { face in
                    Button {
                        band.selectWatchFace(face)
                    } label: {
                        HStack {
                            Image(systemName: face.current ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(face.current ? .green : .secondary)
                            Text(face.label)
                            Spacer()
                            Text("style \(face.sampler)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .disabled(!face.selectable)
                }
            } footer: {
                Text("Only faces already on the band can be selected. Installing new faces needs a Bluetooth mode iOS apps can't use.")
            }
            if !band.lastResult.isEmpty {
                Text(band.lastResult).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Mostradores")
        .refreshable { band.loadWatchFaces() }
        .onAppear { band.loadWatchFaces() }
    }
}

struct LogView: View {
    @EnvironmentObject var log: Logbook

    var body: some View {
        List(log.lines.reversed()) { line in
            VStack(alignment: .leading, spacing: 2) {
                Text(log.format(line)).font(.caption2).foregroundStyle(.secondary)
                Text(line.text).font(.caption.monospaced()).textSelection(.enabled)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Diagnóstico da conexão")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: log.fileURL) { Image(systemName: "square.and.arrow.up") }
                Button("Limpar") { log.clear() }
            }
        }
    }
}

struct ShortcutsHelpView: View {
    var body: some View {
        List {
            Section("WhatsApp e outros apps · iOS 27") {
                step(1, "Abra Atalhos → Automação → + → Notificação recebida.")
                step(2, "Escolha WhatsApp e Executar Imediatamente. Toque em Seguinte.")
                step(3, "Crie uma automação vazia e adicione a ação Enviar à Fit3 Livre.")
                step(4, "Defina App = WhatsApp. No título e na mensagem, selecione os campos correspondentes da Entrada do Atalho (notificação recebida).")
                step(5, "Salve. Peça a alguém para enviar uma mensagem e observe a pulseira.")
                Text("O nome dos campos do Atalhos pode variar conforme a versão. Se aparecer somente 'Mensagem', verifique as prévias de notificações no iPhone e no WhatsApp. Mostrar prévias sempre pode expor mensagens na tela bloqueada; habilite apenas se desejar.").font(.caption)
            }
            Section("Outras notificações") {
                Text("Repita a automação para Telegram, Instagram, Mensagens ou outros apps. A leitura acontece apenas com automações autorizadas pelo usuário.").font(.callout)
            }
            Section("Teste") {
                Text("Mantenha a Fit3 Livre em segundo plano. A ação mostra o resultado da tentativa de entrega. A resposta à mensagem pela pulseira não é suportada.").font(.callout)
            }
        }
        .navigationTitle("Configurar avisos")
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(.headline).frame(width: 22)
            Text(text).font(.callout)
        }
    }
}
