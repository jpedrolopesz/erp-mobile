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
            
            RomaneioAPIView()
                .tabItem { Label("Romaneio", systemImage: "truck.box.fill")}
        }
        .tint(brandColor)
    }
}

struct RomaneioAPIView: View {
    @State private var state: LoadState<[RomaneioAPI]> = .loading
    @State private var filtroStatus = "Todos"
    
    let statusOpcoes = ["Todos", "Aberto", "Em transito", "Bloqueado", "Cancelado"]
    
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
                    LabeledContent("Motoristas", value: rom.motoristas)
                    LabeledContent("Placa", value: rom.placa)

                    HStack { Text("Status"); Spacer(); StatusBadge(label: rom.status, color: rom.statusColor)}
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
    
    
    var body: some  View{
        NavigationStack {
            ZStack(alignment: .bottom,) {
                Map(position: $camera) {
                    Annotation(romaneio.origemNome, coordinate: romaneio.origemCoordinate) {
                        //CDMapPin(nome: romaneio.origemNome, tipo: .origem)
                        
                    }
                    Annotation(romaneio.origemNome, coordinate: romaneio.origemCoordinate) {
                        //CDMapPin(nome: romaneio.destinoNome, tipo: .origem)
                        
                    }
                    if let route {
                        //MapPolygon(route.polyline)
                        //    .stroke(brandColor, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                                    
                    }
                }
                .mapStyle(.hybrid(elevation: .realistic))
                .ignoresSafeArea()
            }
        }
    }
}


// TODO: PROXIMO VIDEO PARTE 2 ---------------------
    
    
        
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
                    Text(romaneio.motoristas).font(.caption2)
                    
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
    
    let statusOpcoes: [String] = ["Todos", "Disponivel", "Reservado", "Em transito", "Bloqueado", "Vencido"]
    
    var lotesFiltrados: [LoteAPI] {
        guard case .success(let lotes) = state else {return []}
        return lotes.filter {
            (searchText.isEmpty ||
             $0.numero.localizedCaseInsensitiveContains(searchText) ||
             $0.produtoName.localizedCaseInsensitiveContains(searchText) ||
             $0.depositoName.localizedCaseInsensitiveContains(searchText)) &&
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
                    } else {
                        Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                    }
                }
                Text(lote.produtoName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "building.2.fill").font(.system(size: 9))
                    Text(lote.depositoName).font(.caption2)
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
                    LabeledContent("Produto", value: lote.produtoName)
                    LabeledContent("Deposito", value: lote.depositoName)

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
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.gray.opacity(0.15)))
            .padding(.horizontal).padding(.top,8))
    }
}
    
    struct FiltroChip: View {
        let label: String; let isSelected: Bool; let color: Color; let action: () -> Void
        
        var body: some View {
            Button(action: action) {
                Text(label).font(.caption).fontWeight(.medium)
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

#Preview {
    ContentView()
}
