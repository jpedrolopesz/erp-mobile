import SwiftUI
import CoreLocation
import MapKit

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var n: UInt64 = 0
        Scanner(string: h).scanHexInt64(&n)
        
        self.init(
            red: Double((n >> 16) & 0xFF) / 255,
            green: Double((n >> 8) & 0xFF) / 255,
            blue: Double(n & 0xFF) / 255
        )
    }
}
private let brandColor = Color(hex: "#20c997")



extension DepositoAPI {
    var corUI: Color {
        if totalVencidos > 0  { return .red }
        if totalCriticos > 0 { return .orange }
        if ocupacaoPercentual > 85 { return Color( hex: "#f59f00")}
        return brandColor
    }
    var raioMetros: CLLocationDistance { max(1500, Double(estoqueAtual) * 2.5) }
    var badgeAlertas: Int { totalVencidos + totalCriticos}
    var hasLocation: Bool { latitude != 0 || longitude != 0}
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude ) }
    var nomeAbreviado: String { nome.components(separatedBy: "").prefix(2).joined(separator: "")}
    var ocupacaoFrac: Double { min(1.0, ocupacaoPercentual / 100.0)}
}
enum LoadState<T> {
    case loading
    case success(T)
    case failure(String)
}

extension LoteAPI {
    var statusColor: Color {
        switch status {
        case "Disponivel": return brandColor
        case "Reservado": return .blue
        case "Em Transito": return .indigo
        case "Vencido": return .orange
        case "Bloqueado": return .secondary
        default: return .secondary

        }
    }
    var statusIcon: String {
        switch status {
        case "Disponivel": return "checkmark.circle.fill"
            case "Reservado":  return "lock.fill"         
            case "Em Transito": return "shippingbox.fill"
            case "Vencido": return "exclamationmark.octagon.fill"
            case "Bloqueado":  return "hand.raised.fill"
            default: return "circle"
        }
    }
    
    var validadeFormatada: String {
        guard let v = dataValidade else { return "Sem validadee" }
        return reformatar(v)
    }
    var fabricacaoFormatada: String { reformatar(dataFabricacao)}
    private func reformatar(_ s: String) -> String {
        let fi = DateFormatter(); fi.dateFormat = "yyyy-MM-dd"
        let fo = DateFormatter(); fo.dateFormat = "dd-MM-yyyy"
        
        return fi.date(from: s).map {fo.string(from: $0)} ?? s
    }
}

extension RomaneioAPI {
    var statusColor: Color {
        switch status {
        case "Aberto": return .orange
        case "Em transito": return .blue
        case "Recebido": return .green
        case "Cancelado": return .red
        default: return .secondary
        }
    }
    var statusIcon: String {
        switch status {
        case "Aberto": return "doc.badge.clock"
        case "Em transito": return "truck.box.fill"
        case "Recebido": return "checkmark.seal.fill"
        case "Cancelado": return "xmark.circle.fill"
        default: return "doc"
        }
    }
    
    var dataFormatada: String {
        let fi = DateFormatter(); fi.dateFormat = "yyyy-MM-dd"
        let fo = DateFormatter(); fo.dateFormat = "dd-MM-yyyy"
        return fi.date(from: data).map {fo.string(from: $0)} ?? data
    }
    
    var origemCoordinate: CLLocationCoordinate2D { .init(latitude: origemLatitude, longitude: origemLongitude)}
    var destinoCoordinate: CLLocationCoordinate2D { .init(latitude: destinoLatitude, longitude: destinoLongitude)}
    var hasRota: Bool {origemLatitude != 0 && destinoLatitude != 0}
}

struct APIStateView<T, Content: View>: View {
    let state: LoadState<T>
    let retry: () async -> Void
    
    @ViewBuilder let content: (T) -> Content
    
    var body: some View {
        switch state {
        case .loading:
            VStack(spacing: 16) {
                ProgressView().tint(brandColor).scaleEffect(1.3)
                Text("Carregado...").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
        case .failure(let msg):
            VStack(spacing: 16) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 48)).foregroundStyle(.orange
                )
                Text("Sem Conexao API").font(.headline)
                Text(msg).font(.caption).foregroundColor(.secondary).multilineTextAlignment(.center)
                Button("Tentar Novamente") { Task { await retry() }}
                    .buttonStyle(.borderedProminent).tint(brandColor)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            
        case .success(let value):
            content(value)
        }
    }
}



struct ContentView: View {
    var body: some View {
        TabView{
            LotesAPIView()
                .tabItem { Label("Lotes", systemImage: "shippingbox.fill")}
            AlertasAPIView()
                .tabItem { Label("Alertas", systemImage: "bell.badge.fill")}
            RomaneioAPIView()
                .tabItem { Label("Romaneio", systemImage: "truck.box.fill")}
            
            MapaAPIView()
                .tabItem { Label("Mapa", systemImage: "map.fill")}
        }
        .tint(brandColor)
    }
}


struct AlertasAPIView: View {
    @State private var state: LoadState<AlertasAPI> = .loading
    
    var body: some View{
        NavigationStack() {
            APIStateView(state: state, retry: carregar) {alertas in
                List {
                    Section {
                        HStack(spacing: 0){
                            AlertaKpi(valor: "\(alertas.resumo.totalVencidos)", label: "Vencidos", cor: .red)
                            Divider().frame(height: 44)
                            AlertaKpi(valor: "\(alertas.resumo.totalVencendo)", label: "Vencendo", cor: .orange)
                            Divider().frame(height: 44)
                            AlertaKpi(valor: "\(alertas.resumo.totalPontoPedido)", label: "Ponto Pedido", cor: .red)
                            Divider().frame(height: 44)
                        }
                        .padding(.vertical, 4)
                    }
                    if !alertas.lotesVencidos.isEmpty {
                        Section {
                            ForEach(alertas.lotesVencidos) { AlertaLoteAPIRow(lote: $0, tipo: .vencido) }
                        } header: {
                            Label("Vencidos (\(alertas.lotesVencidos.count))", systemImage: "exclamationmark.octagon.fill").foregroundColor(.red)
                        }
                    }
                    
                    if !alertas.lotesVencendo.isEmpty {
                        Section {
                            ForEach(alertas.lotesVencendo) { AlertaLoteAPIRow(lote: $0, tipo: .vencendo) }
                        } header: {
                            Label("Vencendo (\(alertas.lotesVencendo.count))", systemImage: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        }
                    }
                    
                    if !alertas.pontoPedido.isEmpty {
                        Section {
                            ForEach(alertas.pontoPedido) {PontoPedidoAPIRow(produto: $0) }
                            } header: {
                                Label("Ponto de Pedido (\(alertas.pontoPedido.count))", systemImage: "cart.badge.fill").foregroundColor(brandColor)
                            }
                        }
                        
                        if alertas.lotesVencidos.isEmpty && alertas.lotesVencendo.isEmpty && alertas.pontoPedido.isEmpty {
                            ContentUnavailableView("Tudo certo!", systemImage: "checkmark.seal.fill", description: Text("Nenhum alerta no momento"))
                        }
                    
                }
            }
            .navigationTitle("Alertas")
            .task {
                await carregar()
            }
            .refreshable {
                await carregar()
            }
           
        }
    }
    func carregar() async {
        state = .loading
        do { state = .success(try await AlertaRepository.listar()) }
        catch { state = .failure(error.localizedDescription)}
    }
}

struct PontoPedidoAPIRow: View {
    let produto: ProdutoAPI
    var percentual: Double {
        produto.estoqueMinimo > 0 ? Double(produto.estoqueTotal) / Double(produto.estoqueMinimo) : 0
    }
    var body: some View {
        
        VStack(alignment: .leading, spacing: 6){
            HStack{
                VStack(alignment: .leading, spacing: 2) {
                    Text(produto.nome).font(.subheadline).fontWeight(.semibold)
                    Text(produto.codigo).font(.caption).foregroundColor(.secondary)
                    
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2){
                    Text("\(produto.estoqueTotal) /  \(produto.estoqueMinimo)")
                        .font(.subheadline).fontWeight(.bold)
                        .foregroundColor(produto.estoqueTotal == 0 ? .red : .orange)
                    Text("atual / mínimo").font(.caption2).foregroundColor(.secondary)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.12)).frame(height: 6)
                    Capsule().fill(produto.estoqueTotal == 0 ? Color.red : Color.orange)
                        .frame(width: geo.size.width * min(percentual, 1.0), height: 6)
                    Rectangle().fill(brandColor).frame(width: 2, height: 12)
                        .offset(x: geo.size.width * (Double(produto.pontoPedido) / Double(produto.estoqueTotal)) - 1)
                }
            }
            .frame(height: 6)
            Text("Fornecedor: \(produto.fornecedorPadrao)").font(.caption2).foregroundColor(.secondary)
        }
        .padding(.vertical, 4)
    }
}

struct AlertaKpi: View {
    let valor: String; let label: String; let cor: Color
    var body: some View {
        VStack(spacing: 4){
            Text(valor).font(.title2).fontWeight(.bold).foregroundColor(cor)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

enum TipoAlertaAPI { case vencido, vencendo}

struct AlertaLoteAPIRow: View {
    let lote: LoteAPI; let tipo: TipoAlertaAPI
    var body: some View {
        HStack(spacing: 12){
            Image(systemName: tipo == .vencido ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .foregroundColor(tipo == .vencido ? .red: .orange).font(.title3)
            
            VStack(alignment: .leading, spacing: 2){
                Text(lote.produtoNome).font(.subheadline).fontWeight(.semibold)
                Text(lote.numero).font(.caption).foregroundColor(.secondary)
                Text(lote.depositoNome).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2){
                Text("\(lote.quantidade) un").font(.subheadline).fontWeight(.bold)
                if let dias = lote.diasParaVencer {
                    Text(dias < 0 ? "\(abs(dias))d atrás" : "em \(dias)d")
                        .font(.caption2).foregroundColor(tipo == .vencido ? .red : .orange)
                }
            }
        }
        .padding(.vertical, 12)
        
    }
    
}

struct MapaAPIView: View {
    
    @State private var state: LoadState<[DepositoAPI]> = .loading
    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: -23.39, longitude: -47.01), latitudinalMeters: 180_000, longitudinalMeters: 180_000)
    )
    @State private var selecionado: DepositoAPI?
    @State private var satelite = true
    
    var depositos: [DepositoAPI] {
        guard case .success(let deps) = state else {return [] }
        return deps.filter { $0.hasLocation}
    }
    
    
    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $camera) {
                    ForEach(depositos) { dep in
                        MapCircle(center: dep.coordinate, radius: dep.raioMetros)
                            .foregroundStyle(dep.corUI.opacity(0.2))
                            .stroke(dep.corUI, lineWidth: 2)
                        Annotation("", coordinate: dep.coordinate) {
                            DepositoAPIPing(deposito: dep, selecionado: selecionado?.id == dep.id)
                                .onTapGesture {
                                    withAnimation { selecionado = (selecionado?.id == dep.id) ? nil : dep}
                                }
                        }
                    }
                
                }
                .mapStyle(satelite ? .hybrid(elevation: .realistic) : .standard)
                .ignoresSafeArea()
                
                if case .loading = state {
                    ProgressView("Carregando...")
                        .padding(16).background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12)).padding()
                }
                
                VStack(spacing: 8) {
                    if let dep = selecionado {
                        DepositoAPICard(deposito: dep) { withAnimation { selecionado = nil }}
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .padding(.horizontal, 16)
                    }
                    HStack {
                        Button { withAnimation {satelite.toggle() }} label: {
                            Image(systemName: satelite ? "map" : "globe.americas.fill")
                                .padding(8).background(.regularMaterial).clipShape(Circle())
                        }
                        Spacer()
                        HStack(spacing: 8){
                            LegendaItem(cor: .red, label: "Vencido")
                            LegendaItem(cor: .orange, label: "Crítico")
                            LegendaItem(cor: brandColor, label: "Normal")

                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(.regularMaterial).clipShape(Capsule())
                    }
                    .padding(.horizontal, 16).padding(.bottom,12)
                }
            }
            .navigationBarTitle("Mapa de Depósitos")
            .navigationBarTitleDisplayMode(.inline)
            .task { await carregar()}
            .toolbar {
                ToolbarItem(placement: .topBarTrailing){
                    Text("\(depositos.count) CDs").font(.caption).foregroundStyle(.secondary)
                }
            }
            
        }
    }
    
    func carregar() async {
        state = .loading
        do { state = .success(try await DepositoResponsitory.listar()) }
        catch { state = .failure(error.localizedDescription)}
    }
}

struct DepositoAPICard: View {
    let deposito: DepositoAPI; let onDismiss: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top){
                VStack(alignment: .leading, spacing: 3) {
                    Text(deposito.nome).font(.headline)
                    Text("\(deposito.cidade) - \(deposito.estado)").font(.caption).foregroundColor(.secondary)
                    Text(deposito.endereco).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onDismiss){
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary).font(.title)
                }
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text("Ocupaçao do CD").font(.caption2).foregroundColor(.secondary)
                    Spacer()
                    Text("\(Int(deposito.ocupacaoFrac * 100))% de \(deposito.capacidadeUnidades) un")
                        .font(.caption2).fontWeight(.semibold)
                        .foregroundColor(deposito.ocupacaoFrac > 0.85 ? .orange : .secondary)
                }
                HStack(spacing: 0 ){
                    CDKpiTite(valor: "\(deposito.estoqueAtual) un", label: "Estoque", icone: "shippingbox.fill", cor: brandColor)
                    Divider().frame(height: 40)
                    CDKpiTite(valor: "\(deposito.totalVencidos) un", label: "Estoque", icone: "exclamationmark.octagon.fill", cor: deposito.totalVencidos > 0 ? .red : .secondary)
                    Divider().frame(height: 40)
                    CDKpiTite(valor: "\(deposito.totalCriticos) un", label: "Estoque", icone: "exclamationmark.triangle.fill", cor: deposito.totalCriticos > 0 ? .orange : .secondary)
                    Divider().frame(height: 40)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.gray.opacity(0.15)).frame(height: 8)
                        Capsule().fill(deposito.ocupacaoFrac > 0.85 ? Color.orange : deposito.corUI)
                            .frame(width: geo.size.width * deposito.ocupacaoFrac, height: 8)
                    }
                }
                .frame(height: 8)
            }
        }
        .padding(16).background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 16 )).shadow(radius: 8, y: 2)
    }
}

struct DepositoAPIPing: View {
    
    let deposito: DepositoAPI; let selecionado: Bool
    var body: some View {
        ZStack(alignment: .topTrailing){
            VStack(spacing: 2){
                ZStack {
                    Circle().fill(.background)
                        .frame(width: selecionado ? 40 : 30, height: selecionado ? 40 : 30)
                        .overlay(Circle().stroke(deposito.corUI, lineWidth: selecionado ? 3 : 2))
                        .shadow(color: deposito.corUI.opacity(0.35), radius: selecionado ? 5 : 2)
                    Image(systemName: "building.2.fill")
                        .font(.system(size: selecionado ? 15 : 11, weight: .semibold))
                        .foregroundStyle(deposito.corUI)
                }
                if selecionado {
                    Text(deposito.nomeAbreviado)
                        .font(.system(size: 9, weight: .bold))
                        .padding(.horizontal, 4).padding(.vertical,2)
                        .background(.regularMaterial).cornerRadius(4)
                }
            }
            
        }
        
    }
    
}




struct RomaneioAPIView: View {
    @State private var state: LoadState<[RomaneioAPI]> = .loading
    @State private var filtroStatus = "Todos"
    
    let statusOpcoes = ["Todos", "Aberto", "Em Transito", "Bloqueado", "Cancelado"]
    
    var romaneiosFiltrados: [RomaneioAPI] {
        guard case .success(let roms) = state else {return [] }
        return roms.filter {filtroStatus == "Todos" || $0.status == filtroStatus}
    }
    
    var body: some View {
        NavigationStack {
            APIStateView(state: state, retry: carregar) { _ in
                VStack(spacing: 0 ) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(statusOpcoes, id: \.self) { op in
                                FiltroChip(label: op, isSelected: filtroStatus == op, color: brandColor) {filtroStatus = op }
                            }
                        }
                        .padding(.horizontal).padding(.vertical, 10)
                    }
                    List(romaneiosFiltrados) { rom in
                        NavigationLink { DetalheRomaneioAPIView(romaneioId: rom.id)} label: {
                            RomaneioAPIRow(romaneio: rom)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("Romaneios")
            .task {await carregar()}
            .refreshable {
                await carregar()
            }
            
        }
       
    }
    func carregar() async {
        state = .loading
        do { state = .success(try await RomaneioRepository.listar())}
        catch {state = .failure(error.localizedDescription)}
    }
}
    

struct DetalheRomaneioAPIView: View {
    let romaneioId: String
    @State private var state: LoadState<RomaneioAPI> = .loading
    @State private var mostrarMapa = false
    var body: some View {
        
        APIStateView(state: state, retry: carregar) { rom in
                
            List {
                Section("Transporte") {
                    LabeledContent("Número", value: rom.numero)
                    LabeledContent("Data", value: rom.dataFormatada)
                    LabeledContent("Motoristas", value: rom.motorista)
                    LabeledContent("Placa", value: rom.placa)

                    HStack { Text("Status"); Spacer();
                        StatusBadge(label: rom.status, color: rom.statusColor)
                    }
                }
                Section("Rota") {
                    Label(rom.origemNome, systemImage: "arrow.up.circle.fill").foregroundColor(.blue)
                    Label(rom.destinoNome, systemImage: "arrow.down.circle.fill").foregroundColor(brandColor)
                    
                    if rom.hasRota {
                        Button {mostrarMapa = true} label: {
                            Label("Ver rota no mapa", systemImage: "map.fill").foregroundColor(brandColor)
                        }
                    }
                }
                if let itens = rom.itens, !itens.isEmpty {
                    Section("Itens (\(itens.count) - \(rom.quantidadeTotal) un)") {
                        
                        ForEach(itens) { item in
                            
                            HStack{
                                VStack(alignment: .leading, spacing: 2){
                                    Text(item.produtoNome).font(.subheadline)

                                }
                            }
                        }
                    }
                    
                }
                if !rom.observacao.isEmpty {
                    Section("Observaçoes") {Text(rom.observacao).font(.subheadline).foregroundColor(.secondary)}
                }
            }
            .navigationTitle(rom.numero)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $mostrarMapa) { RomaneioMapaAPIView(romaneio: rom)}
        }
        .task {await carregar()}

       
    }
    func carregar() async {
        state = .loading
        do {state = .success(try await RomaneioRepository.detalhe(id: romaneioId)) } catch {state = .failure(error.localizedDescription)}
    }
    
}

struct RomaneioMapaAPIView: View {
    let romaneio: RomaneioAPI
    @State private var camera: MapCameraPosition = .automatic
    @State private var route: MKRoute?
    @State private var calculando = true
    @State private var erroRota: String?
    @State private var mostrarNavegacao = false
    
    @Environment(\.dismiss) private var dismiss
    
    
    var body: some  View{
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $camera) {
                    Annotation(romaneio.origemNome, coordinate: romaneio.origemCoordinate) {
                        CDMapPin(nome: romaneio.origemNome, tipo: .origem)
                        
                    }
                    Annotation(romaneio.origemNome, coordinate: romaneio.origemCoordinate) {
                        CDMapPin(nome: romaneio.destinoNome, tipo: .destino)
                        
                    }
                    if let route {
                        MapPolyline(route.polyline)
                            .stroke(brandColor, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                                    
                    }
                }
                .mapStyle(.hybrid(elevation: .realistic))
                .ignoresSafeArea()
                
                Group {
                    if calculando {
                        HStack(spacing: 10){
                            ProgressView().tint(brandColor)
                            Text("Calculando rota...").font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(16).background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 14)).padding()
                    } else if let erroRota {
                        HStack(spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                            Text(erroRota).font(.caption).foregroundColor(.secondary)
                        }
                        .padding(16).background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 14)).padding()
                    } else if let route {
                        RotaCardAPI(romaneio: romaneio, route: route)  { mostrarNavegacao = true }
                            .padding(.horizontal).padding(.bottom, 12)
                    }
                    
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .confirmationDialog("Abri navegaçao em...", isPresented: $mostrarNavegacao, titleVisibility: .visible){
                Button("Apple Maps") { abrirAppleMaps() }
                Button("Cancelar", role: .cancel) {}

            }
            .navigationTitle("Rota - \(romaneio.numero)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) {Button("Fechar") { dismiss() } } }
            
        }
        .task { await calcularRota() }
    }
    
    func calcularRota() async {
        let req = MKDirections.Request()
        req.source = MKMapItem(placemark: MKPlacemark(coordinate: romaneio.origemCoordinate))
        req.destination = MKMapItem(placemark: MKPlacemark(coordinate: romaneio.destinoCoordinate))
        req.transportType = .automobile
        
        do {
            let resp = try await MKDirections(request: req).calculate()
            await MainActor.run {
                route = resp.routes.first
                
                if let r = resp.routes.first {
                    let rect = r.polyline.boundingMapRect
                    camera = .rect(rect.insetBy(dx: -rect.width * 0.25, dy: -rect.height * 0.25))
                }
                calculando = false
            }
        } catch {
            await MainActor.run { erroRota = "Nao foi possível calcular a rota." ; calculando = false }
        }
    }
    
    func abrirAppleMaps() {
        let lat = romaneio.destinoLatitude, lon = romaneio.destinoLongitude
        if let url = URL(string: "maps://?daddr=\(lat), \(lon)&dirflg=d") {
            UIApplication.shared.open(url)
        }
    }
}

struct RotaCardAPI : View {
   
    let romaneio: RomaneioAPI; let route: MKRoute; let onNavegar: () -> Void
    var km: String { String(format: "%.0F km", route.distance / 1000)}
    var tempo: String { let m = Int(route.expectedTravelTime / 60); return m < 60 ? "\(m)" : "\(m/60)h \(m%60)min" }
    
    var body: some View {
        VStack(spacing: 12){
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(romaneio.numero).font(.headline)
                    HStack(spacing: 6) {
                        StatusBadge(label: romaneio.status, color: romaneio.statusColor)
                        Label(romaneio.placa, systemImage: "truck.box.fill").font(.caption2).foregroundColor(.secondary)
                    }
                    
                    HStack(spacing: 4) {
                        Text(romaneio.origemNome).font(.caption).foregroundColor(.blue)
                        Image(systemName: "arrow.right").font(.caption2).foregroundColor(.secondary)
                        Text(romaneio.destinoNome).font(.caption).foregroundColor(brandColor)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 4) { Image(systemName: "road.lanes").font(.caption).foregroundColor(brandColor); Text(km).font(.subheadline).fontWeight(.bold)
                    }
                    HStack(spacing: 4) { Image(systemName: "clock.fill").font(.caption).foregroundColor(.secondary); Text(tempo).font(.subheadline).fontWeight(.bold)
                    }
                }
                }
                    
                    HStack {
                        Label("\(romaneio.itens?.count ?? 0) tipo(s)", systemImage: "shippingbox.fill").font(.caption).foregroundColor(.secondary)
                        Spacer()
                        Label("\(romaneio.quantidadeTotal) un", systemImage: "number.circle.fill").font(.caption).foregroundColor(.secondary)
                    }
                    Button(action: onNavegar) {
                        Label("Navegar até o destino", systemImage: "arrow.triagle.turn.up.rigth.circle.fill")
                            .font(.subheadline).fontWeight(.semibold)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .foregroundColor(.white).background(brandColor)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            .padding(16).background(.regularMaterial).clipShape(RoundedRectangle(cornerRadius: 16)).shadow(radius: 8, y: 2)
    }
}


enum TipoCDPin { case origem, destino }

struct CDMapPin: View {
    let nome: String; let tipo: TipoCDPin
    var cor: Color {tipo == .origem ? Color.blue : brandColor}
    var body: some View {
        VStack(spacing: 2) {
            ZStack {
                Circle().fill(.background).frame(width: 40, height: 40)
                    .overlay(Circle().stroke(cor, lineWidth: 3)).shadow(color: cor.opacity(0.4), radius: 4)
                Image(systemName: "building.2.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(cor)
            }
            Text(nome.components(separatedBy: "").prefix(2).joined(separator: ""))
                .font(.system(size: 9, weight: .bold)).padding(.horizontal, 5).padding(.vertical, 2)
                .background(.regularMaterial).cornerRadius(4)
        }
    }
}
    
        
struct RomaneioAPIRow: View {
    let romaneio: RomaneioAPI
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
               RoundedRectangle(cornerRadius: 10).fill(romaneio.statusColor.opacity(0.12)).frame(width: 42, height: 42)
                 Image(systemName: romaneio.statusIcon).font(.system(size: 16)).foregroundColor(romaneio.statusColor)
                
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(romaneio.numero).font(.subheadline).fontWeight(.semibold)
                HStack(spacing: 4) {
                    Text(romaneio.origemNome).font(.caption)
                    Image(systemName: "arrow.right").font(.caption2)
                    Text(romaneio.destinoNome).font(.caption)
                }
                .foregroundColor(.secondary).lineLimit(1)
                
                HStack(spacing: 4){
                    Text(romaneio.dataFormatada).font(.caption2)
                    Text(".").font(.caption2)
                    Text("\(romaneio.quantidadeTotal) un").font(.caption2)
                    Text(".").font(.caption2)
                    Text(romaneio.motorista).font(.caption2)
                    
                }
                .foregroundColor(.secondary)
            }
            Spacer()
            StatusBadge(label: romaneio.status, color: romaneio.statusColor)
        }
        .padding(.vertical,4)
    }
}

struct LotesAPIView: View {
    
    @State private var state: LoadState<[LoteAPI]> = .loading
    @State private var filtroStatus = "Todos"
    @State private var searchText = ""
    
    let statusOpcoes: [String] = ["Todos", "Disponivel", "Reservado", "Em Transito", "Bloqueado", "Vencido"]
    
    var lotesFiltrados: [LoteAPI] {
        guard case .success(let lotes) = state else {return []}
        return lotes.filter {
            (searchText.isEmpty ||
             $0.numero.localizedCaseInsensitiveContains(searchText) ||
             $0.produtoNome.localizedCaseInsensitiveContains(searchText) ||
             $0.depositoNome.localizedCaseInsensitiveContains(searchText)) &&
            (filtroStatus == "Todos" || $0.status == filtroStatus)
        }
    }
    
    var totalAlertas: Int {
        guard case .success(let lotes) = state else {return 0 }
        return lotes.filter { $0.alertaVencimento || $0.isVencido}.count
    }
    
    func carregar() async {
        state = .loading
        do { state = .success(try await LoteRepository.listar())}
        catch { state = .failure(error.localizedDescription)}
    }
    
    var body: some View {
        NavigationStack{
            APIStateView(state: state, retry: carregar) {_ in
                VStack(spacing: 0){
                    SearchBar(text: $searchText, placeholder: "Lote, produto, depósito...")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8){
                            ForEach(statusOpcoes, id: \.self ) { op in
                                
                                FiltroChip(label: op, isSelected: filtroStatus == op, color: brandColor) {
                                    filtroStatus = op
                                }
                                
                            }
                        }
                        .padding(.horizontal).padding(.vertical, 10)
                    }
                    if lotesFiltrados.isEmpty {
                        ContentUnavailableView("Nenhum lote encontrado", systemImage: "shippingbox", description: Text("Tente outro filtro"))
                    } else {
                        List(lotesFiltrados) {lote in
                            NavigationLink {DetalheLoteAPIView(loteId: lote.id)} label: {
                                 LoteAPIRow(lote: lote)
                            }
                        }
                        .listStyle(.plain)
                    }
                }
            }
            .background(Color(.systemBackground))
            .navigationTitle("Controle de Lotes")
            .toolbar{
                if totalAlertas > 0 {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Label("\(totalAlertas)", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }
            }
            .task {await carregar ()}
            .refreshable {await carregar ()}
        }
    }
}

struct LoteAPIRow: View {
    let lote: LoteAPI

    var body: some View {
        HStack(spacing: 12) {
            // Ícone de status
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(lote.statusColor.opacity(0.12))
                    .frame(width: 42, height: 42)
                Image(systemName: lote.statusIcon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(lote.statusColor)
            }

            VStack(alignment: .leading) {
                HStack(spacing: 5){
                    Text(lote.numero).font(.subheadline).fontWeight(.semibold)
                    if lote.isVencido {
                        Image(systemName: "exclamationmark.octagon.fill").font(.caption).foregroundStyle(.red)
                    } else if lote.alertaVencimento {
                        Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                    }
                }
                Text(lote.produtoNome).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "building.2.fill").font(.system(size: 9))
                    Text(lote.depositoNome).font(.caption2)
                    Text(".").font(.caption2)
                    if let dias = lote.diasParaVencer {
                        Text(dias > 0 ? "Vence em \(dias)d" : "Venceu há \(abs(dias))d")
                            .font(.caption2)
                            .foregroundStyle(dias < 0 ? .red : dias < 30 ? .orange : .secondary)
                    } else {
                        Text("Sem validade").font(.caption2).foregroundStyle(.secondary)
                    }
                          
                }
                .foregroundStyle(.secondary)
            }
        }
        Spacer()
        VStack(alignment: .trailing, spacing: 4) {
            Text("\(lote.quantidade)").font(.headline).fontWeight(.bold)
            Text("un").font(.caption2).foregroundStyle(.secondary)
            
            GeometryReader { _ in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.gray.opacity(0.15)).frame(height: 4)
                    Capsule().fill(lote.statusColor)
                        .frame(width: max(4, 50 * (1 - lote.percentualConsumido)), height: 4)
                }
            }
            .frame(width: 50, height: 4)
        }
        .padding(.vertical, 4)

    }
}

struct DetalheLoteAPIView: View {
    let loteId: String
    @State private var state: LoadState<LoteAPI> = .loading
    
    var body: some View {
        APIStateView(state: state, retry: carregar) { lote in
            List {
                Section("Rastreabilidade") {
                    LabeledContent("Numero do lote", value: lote.numero)
                    LabeledContent("Numero do serie", value: lote.numeroSerie)

                    LabeledContent("Produto", value: lote.produtoNome)
                    LabeledContent("Deposito", value: lote.depositoNome)

                }
                
                Section("Datas") {
                    LabeledContent("Fabricaçao", value: lote.fabricacaoFormatada)
                    LabeledContent("Validade", value: lote.validadeFormatada)
                    
                    if let dias = lote.diasParaVencer {
                        LabeledContent("Situaçao") {
                            if dias < 0 {
                                Label("Vencido há \(abs(dias))d", systemImage: "exclamationmark.octagon.fill")
                                    .foregroundColor(.red).font(.caption)
                            } else if dias < 30{
                                Label("Vence em \(dias)d", systemImage: "exclamationmark.triangle.fill")
                                    .foregroundColor(.orange).font(.caption)
                            } else {
                                Label("\(dias) dias", systemImage: "checkmark.circle.fill")
                                    .foregroundColor(.green).font(.caption)
                            }
                        }
                    }
                }
                Section("Quantidade") {
                    LabeledContent("Disponivel", value: "\(lote.quantidade) un")
                    LabeledContent("Original", value: "\(lote.quantidadeOriginal) un")
                    LabeledContent("Consumido", value: "\(lote.percentualConsumido * 100) %")


                }
                Section("Status") {
                    Label(lote.status, systemImage: lote.statusIcon).foregroundStyle(lote.statusColor)
                }
                
           }
            .navigationTitle(lote.numero)
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {await carregar()}
    }
    
    func carregar() async {
            state = .loading
        do { state = .success(try await LoteRepository.detalhe(id: loteId))}
            catch { state = .failure(error.localizedDescription)}
        }
}


struct SearchBar: View {
    @Binding var text: String; let placeholder: String
    
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(placeholder, text: $text).font(.subheadline)
            if !text.isEmpty { Button { text = ""} label : { Image(systemName: "xmark.circle.fill")}}
        }
        .padding(12).background(Color(.systemBackground)).cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.gray.opacity(0.15)))
        .padding(.horizontal).padding(.top,8)
    }
}
    
    struct FiltroChip: View {
        let label: String; let isSelected: Bool; let color: Color; let action: () -> Void
        
        var body: some View {
            Button(action: action) {
                Text(label).font(.caption).fontWeight(.medium)
                    .foregroundColor(isSelected ? .white : .secondary)
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(isSelected ? color : Color(.systemBackground))
                    .cornerRadius(20)
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(isSelected ? color : Color.gray.opacity(0.8)))
            }
            .animation(.easeInOut(duration: 0.15), value: isSelected)
        }
    }
    
    struct StatusBadge: View {
        let label: String; let color: Color
        var body: some View {
            Text(label).font(.caption2).fontWeight(.semibold).foregroundStyle(color)
                .padding(.horizontal, 8).padding(.vertical,3)
                .background(color.opacity(0.12)).cornerRadius(6)
        }
    }


struct LegendaItem: View {
    let cor: Color; let label: String
    
    var body: some View {
        HStack(spacing: 4){
            Circle().fill(cor).frame(width: 8, height: 8)
            Text(label).font(.caption2).foregroundColor(.secondary)
        }
    }
}


struct CDKpiTite: View {
    let valor: String; let label: String; let icone: String; let cor: Color
    
    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: icone).font(.caption).foregroundColor(cor)
            Text(valor).font(.subheadline).fontWeight(.bold).foregroundColor( cor == .secondary ? .primary : cor)
            Text(label).font(.caption2).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    ContentView()
}
