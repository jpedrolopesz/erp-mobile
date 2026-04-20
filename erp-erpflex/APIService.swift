//
//  APIService.swift
//  erp-erpflex
//
//  Created by Joao Pedro Lopes Zamonelo on 18/04/26.
//

import Foundation

struct APIService {
    
    static let baseURL = "http://localhost:8005/api/v1"
    
    
    static func fetchData<T: Decodable>(_ endpoint: String) async throws -> T {
        guard let url = URL(string: "\(baseURL)/\(endpoint)") else {
            throw URLError(.badURL)
            
        }
        
        let (data, response) = try await URLSession.shared.data(from: url)
        
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw URLError(.badServerResponse)
        }
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }
    
}

struct ListaResponse<T: Decodable>: Decodable {
    let data: [T]
    let total: Int
}

struct DetalheResponse<T: Decodable>: Decodable {
    let data: T
}

struct DepositoAPI: Decodable, Identifiable{
    
    let id: String
    let nome: String
    let endereco: String
    let cidade: String
    let estado: String
    let latitude: Double
    let longitude: Double
    let capacidadeUnidades: Int
    let estoqueAtual: Int
    let totalVencidos: Int
    let totalCriticos: Int
    let ocupacaoPercentual: Double
    
    var corSaude: String {
        if totalVencidos > 0 {return "red"}
        if totalCriticos > 0 {return "orange"}
        
        return "green"
    }
    
}

struct DepositoDetalheAPI: Decodable {
    let data: DepositoAPI
    let lotes: [LoteAPI]
}

struct ProdutoAPI: Decodable, Identifiable {
    let id: String
    let codigo: String
    let nome: String
    let categoria: String
    let unidade: String
    let estoqueMinimo: Int
    let pontoPedido: Int
    let custoUnitario: Double
    let fornecedorPadrao: String
    let estoqueTotal: Int
    
    var abaixoPontoPedido: Bool { estoqueTotal < pontoPedido }
    var abaixoMinimo: Bool { estoqueTotal < estoqueMinimo}
}
    
struct LoteAPI: Decodable, Identifiable {
    
    let id: String
    let numero: String
    let numeroSerie: String
    let produtoId: String
    let produtoNome: String
    let depositoId: String
    let depositoNome: String
    let dataFabricacao: String
    let dataValidade: String?
    let quantidade: Int
    let quantidadeOriginal: Int
    let status: String
    
    
    var isVencido: Bool {
        guard let v = dataValidade else { return false }
        return v < isoHoje
    }
    
    var diasParaVencer: Int? {
        guard let v = dataValidade else { return nil }
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
        guard let d = fmt.date(from: v) else { return nil }
        return Calendar.current.dateComponents([.day], from: Date(), to: d).day
    }
    
    var alertaVencimento: Bool {
        guard let d = diasParaVencer else { return false }
        return d >= 0 && d < 30
    }
    
    var percentualConsumido: Double {
        quantidadeOriginal > 0 ? 1.0 - (Double(quantidade) / Double(quantidadeOriginal)) : 0
    }
    
    private var isoHoje: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}

struct PedidoCompraAPI: Decodable, Identifiable {
    let id: String
    let numero: String
    let data: String
    let prazoEntrega: String?
    let status: String
    let fornecedor: String
    let geradoAutomaticamente: Bool
    let observacao: String
    let valorTotal: Double
    let items: [ItemPedidoAPI]?
    
}

struct ItemPedidoAPI: Decodable, Identifiable {
    var id: String { produtoNome + "\(quantidade)"}
    let produtoNome: String
    let quantidade: Int
    let custoUnitario: Double
    var valorTotal: Double { Double(quantidade) * custoUnitario }
}


struct RomaneioAPI: Decodable, Identifiable {
    let id: String
    let numero: String
    let data: String
    let status: String
    let origemNome: String
    let origemId: String
    let origemLatitude: Double
    let origemLongitude: Double
    let destinoNome: String
    let destinoId: String
    let destinoLatitude: Double
    let destinoLongitude: Double
    let motorista: String
    let placa: String
    let observacao: String
    let quantidadeTotal: Int
    let itens: [ItemRomaneioAPI]?
}


struct ItemRomaneioAPI: Decodable, Identifiable {
    var id: String { loteNumero + produtoNome}
    let loteNumero: String
    let produtoNome: String
    let quantidade: Int
    let unidade: String
}



struct AlertasAPI: Decodable {
    let resumo: ResumoAlertasAPI
    let lotesVencidos: [LoteAPI]
    let lotesVencendo: [LoteAPI]
    let pontoPedido: [ProdutoAPI]
}

struct ResumoAlertasAPI: Decodable {
    let totalVencidos: Int
    let totalVencendo: Int
    let totalPontoPedido: Int
}

struct DepositoResponsitory {
    static func listar() async throws -> [DepositoAPI] {
        let r: ListaResponse<DepositoAPI> = try await APIService.fetchData("depositos")
        return r.data
    }
    
    static func detalhe(id: String) async throws -> DepositoDetalheAPI {
        return try await APIService.fetchData("depositos/\(id)")
    }
}

struct ProdutoResponsitory {
    static func listar() async throws -> [ProdutoAPI] {
        let r: ListaResponse<ProdutoAPI> = try await APIService.fetchData("produtos")
        return r.data
    }
}

struct LoteRepository {
    static func listar(status: String? = nil, depositoId: String? = nil) async throws -> [LoteAPI] {
        var query = ""
        var params: [String] = []
        if let s = status {params.append("status=\(s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s )")}
        if let d = depositoId {params.append("deposito_id=\(d)")}
        if !params.isEmpty {query = "?\(params.joined(separator: "&"))"}
        
        let r: ListaResponse<LoteAPI> = try await APIService.fetchData("lotes\(query)")
        return r.data
    }
    
    static func detalhe(id: String) async throws -> LoteAPI {
        let r: DetalheResponse<LoteAPI> = try await APIService.fetchData("lotes/\(id)")
        return r.data
    }
}

struct PedidoCompraRepository {
    static func listar(status: String? = nil) async throws -> [PedidoCompraAPI] {
        let query = status.map {"?status=\($0)"} ?? ""
        let r: ListaResponse<PedidoCompraAPI> = try await APIService.fetchData("pedidos_compra\(query)")
        return r.data
    }
    static func datalhe(id: String) async throws -> PedidoCompraAPI {
        let r: DetalheResponse<PedidoCompraAPI> = try await APIService.fetchData("pedidos_compra/\(id)")
        return r.data
    }
}

struct RomaneioRepository {
    static func listar(status: String? = nil) async throws -> [RomaneioAPI] {
        let query = status.map {"?status=\($0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0 )"} ?? ""
        let r: ListaResponse<RomaneioAPI> = try await APIService.fetchData("romaneios\(query)")
        return r.data
    }
    
    static func detalhe(id: String) async throws -> RomaneioAPI {
        let r: DetalheResponse<RomaneioAPI> = try await APIService.fetchData("romaneios/\(id)")
        return r.data
    }
}


struct AlertaRepository {
    static func listar() async throws -> AlertasAPI {
        guard let url = URL(string: "\(APIService.baseURL)/alertas") else {
            throw URLError(.badURL)
        }
        let (data, _) = try await URLSession.shared.data(from: url)
        
        // DEBUG: imprime o JSON bruto
        print(String(data: data, encoding: .utf8) ?? "nil")
        
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(AlertasAPI.self, from: data)
    }
}


// MARK: Modelos Financeiros


struct DashboardAPI: Decodable {
    let kpis: DashboardKpisAPI
    let giroMensal: [GiroMensalAPI]
    let curvaAbc: [AbcItemAPI]
    let mixEstoque: [MixCategoriaAPI]
    let depositosStatus: [DepositoStatusAPI]
    let acumulado: AcumuladoAPI
}


struct DashboardKpisAPI: Decodable {
    
    let valorEstoque: Double
    let totalLotesAtivos: Int
    let lotesVencidos: Int
    let lotesVencendoTrintaDias: Int
    let pedidosPendentes: Int
    let romaneiosTransito: Int
    let totalDepositos: Int
    let ocupacaoMediaPct: Double
    let saldoAtual: Double
    let variacaoMesPct: Double
    let roiAnualizadoPct: Double
    let margemBrutaMedia: Double
        

}

struct GiroMensalAPI: Decodable, Identifiable {
    
    var id: String { mesIso }
    let mes: String
    let mesIso: String
    let entradas: Int
    let saidas: Int
    let parcial: Bool?
}

struct AbcItemAPI: Decodable, Identifiable {
    
    var id: String { produto }
    let produto: String
    let classe: String
    let receitaSeisMeses: Double?
    let pctAcum: Int
}

struct MixCategoriaAPI: Decodable, Identifiable {
    var id: String { categoria }
    let categoria: String
    let pct: Int
}

struct DepositoStatusAPI: Decodable, Identifiable {
    var id: String { abrev }
    let abrev: String
    let nome: String
    let alertas: Int
    let ocupacaoPct: Double
}

struct AcumuladoAPI: Decodable {
    let periodo: String
    let receitaBruta: Double
    let lucroBruto: Double
    let margemBrutaPct: Double
    let lucroLiquido: Double
    let margemLiquidaPct: Double
    let ebitda: Double
    let ebitdaPct: Double
    let roiAnualizadoPct: Double
    let giroEstoque: Double
    let pontoEquilibrioMensal: Double
}

struct FinanceiroMesesResponse: Decodable {
    let data: [MesDisponivel]
}

struct MesDisponivel: Decodable, Identifiable {
    var id: String { mes }
    let mes: String
    let label: String
    let parcial: Bool?
}

struct FluxoResponse: Decodable {
    let mesFiltrado: String?
    let mesesDisponiveis: [String]
    let total: Int
    let data: [FluxoMesAPI]
}

struct FluxoMesAPI: Decodable, Identifiable {
    var id: String { mes }
    let mes: String
    let mesLabel: String
    let saldoInicial: Int
    let totalEntradas: Double
    let totalSaidas: Double
    let saldoPeriodo: Double
    let saldoFinal: Double
    let entradas: [NaturezaValor]
    let saidas: [NaturezaValor]
    let parcial: Bool?
    var saldoNegativo: Bool { saldoPeriodo < 0 }
}

struct NaturezaValor: Decodable, Identifiable {
    var id: String { natureza }
    let natureza: String
    let valor: Double
}

struct AcumuladoFinanceAPI: Decodable {
    let data: AcumuladoAPI
}

// MARK: Modelos PERFIL

struct PerfilAPI: Decodable {
    let usuario: UsuarioAPI
    let empresa: EmpresaAPI
    let modulos: [ModuloAPI]
}

struct UsuarioAPI: Decodable {
    let id: String
    let nome: String
    let cargo: String
    let email: String
    let perfilAcesso: String
    let ultimoAcesso: String
}

struct EmpresaAPI: Decodable {
    let razaoSocial: String
    let cnpj: String
    let segmento: String
    let cidade: String
    let estado: String
    let totalCds: Int
}

struct ModuloAPI: Decodable, Identifiable {
    var id: String { nome }
    let nome: String
    let icone: String
}

struct PerfilResponse: Decodable {
    let data: PerfilAPI
}

// MARK: Repositorios

struct DashboardRepository {
    static func carregar() async throws -> DashboardAPI {
        return try await APIService.fetchData("dashboard")
    }
}

struct FinanceiroRepository {
    static func meses() async throws -> [MesDisponivel] {
        let r: FinanceiroMesesResponse = try await APIService.fetchData("financeiro/meses")
        return r.data
    }
    static func fluxo(mes: String? = nil)async throws -> FluxoResponse {
        let query = mes.map { "?mes=\($0)"} ?? ""
        return try await APIService.fetchData("financeiro/fluxo\(query)")
    
    }
    static func acumulado() async throws -> AcumuladoAPI {
        let r: AcumuladoFinanceAPI = try await APIService.fetchData("financeiro/acumulado")
        return r.data
    }
}

struct PerfilRepository {
    static func carregar() async throws -> PerfilAPI {
        let r: PerfilResponse = try await APIService.fetchData("perfil")
        return r.data
    }
}

