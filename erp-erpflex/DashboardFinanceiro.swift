import SwiftUI
import Charts

private let brand = Color(hex: "#20c997")

struct DashboardState {
    var dashboard: DashboardAPI
    var meses: [MesDisponivel]
    var fluxo: [FluxoMesAPI]
}

struct DashboardFinanceiroView: View {
    @State private var state: LoadState<DashboardState> = .loading
    @State private var mesSelecionado: String?           = nil
    @State private var showProfile                       = false

    private var saudacao: String {
        let h = Calendar.current.component(.hour, from: Date())
        return h < 12 ? "Bom dia" : h < 18 ? "Boa tarde" : "Boa noite"
    }

    var body: some View {
        NavigationStack {
            APIStateView(state: state, retry: carregar) { ds in
                ScrollView {
                    VStack(spacing: 16) {
                        hero(ds.dashboard.kpis)
                        kpiRow(ds.dashboard.kpis)
                        fluxoCard(ds)
                        abcCard(ds.dashboard.curvaAbc)
                        HStack(alignment: .top, spacing: 14) {
                            mixCard(ds.dashboard.mixEstoque)
                            cdCard(ds.dashboard.depositosStatus)
                        }
                        acumuladoGrid(ds.dashboard.acumulado)
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
                .refreshable { await carregar() }
            }
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Image("logo-erp")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 24)
                      
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showProfile = true } label: {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title3).foregroundStyle(brand)
                    }
                }
            }
            .sheet(isPresented: $showProfile) { ProfileView() }
            .task { await carregar() }
        }
    }

    // MARK: - Carregar (padrão EstoqueAtacado)

    func carregar() async {
        state = .loading
        do {
            async let dashTask  = DashboardRepository.carregar()
            async let mesesTask = FinanceiroRepository.meses()
            async let fluxoTask = FinanceiroRepository.fluxo()
            let (dash, ms, fl)  = try await (dashTask, mesesTask, fluxoTask)
            state = .success(DashboardState(dashboard: dash, meses: ms, fluxo: fl.data))
        } catch {
            state = .failure(error.localizedDescription)
        }
    }

    func carregarFluxo() async {
        guard case .success(var ds) = state else { return }
        if let fl = try? await FinanceiroRepository.fluxo(mes: mesSelecionado) {
            ds.fluxo = fl.data
            state = .success(ds)
        }
    }

    // MARK: - Hero

    func hero(_ k: DashboardKpisAPI) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(saudacao), Rafael 👋").font(.title2).fontWeight(.bold)
            Text("Resumo do dia").font(.subheadline).foregroundStyle(.secondary)

            Divider().padding(.vertical, 6)

            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Saldo atual", systemImage: "brazilianrealsign.circle.fill")
                        .font(.caption).foregroundStyle(brand)
                    Text("R$ \(formatarMilhares(k.saldoAtual))")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Label("vs mês ant.", systemImage: "arrow.up.right")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("+\(String(format: "%.1f", k.variacaoMesPct))%")
                        .font(.title3).fontWeight(.bold).foregroundStyle(brand)
                }
            }

            HStack(spacing: 8) {
                Label("\(k.lotesVencidos) lotes vencidos",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.caption).fontWeight(.medium).foregroundStyle(.orange)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.orange.opacity(0.1), in: Capsule())

                Label("\(k.pedidosPendentes) pendentes",
                      systemImage: "doc.text.fill")
                    .font(.caption).fontWeight(.medium).foregroundStyle(.blue)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(.blue.opacity(0.1), in: Capsule())
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: - KPI Row

    struct KpiItem {
        let icon: String
        let label: String
        let value: String
        let cor: Color
    }

    func kpiRow(_ k: DashboardKpisAPI) -> some View {
        let items: [KpiItem] = [
            KpiItem(icon: "banknote.fill",                label: "Estoque",   value: "R$ \(formatarK(k.valorEstoque))",               cor: brand),
            KpiItem(icon: "doc.text.fill",                label: "Pedidos",   value: "\(k.pedidosPendentes) pend.",                    cor: .blue),
            KpiItem(icon: "truck.box.fill",               label: "Trânsito",  value: "\(k.romaneiosTransito) rom.",                    cor: .indigo),
            KpiItem(icon: "exclamationmark.octagon.fill", label: "Vencidos",  value: "\(k.lotesVencidos) lotes",                       cor: .red),
            KpiItem(icon: "chart.line.uptrend.xyaxis",    label: "ROI anual", value: "\(String(format: "%.1f", k.roiAnualizadoPct))%", cor: .orange),
        ]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(items, id: \.icon) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: item.icon)
                            .font(.system(size: 14)).foregroundColor(item.cor)
                            .frame(width: 32, height: 32)
                            .background(item.cor.opacity(0.12)).cornerRadius(8)
                        Text(item.value).font(.system(size: 17, weight: .bold))
                        Text(item.label).font(.caption2).foregroundColor(.secondary)
                    }
                    .padding(12).frame(width: 118)
                    .background(Color(.systemBackground)).cornerRadius(14)
                    .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
                }
            }
        }
    }

    // MARK: - Fluxo de Caixa

    func fluxoCard(_ ds: DashboardState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fluxo de Caixa").font(.subheadline).fontWeight(.bold)
                    Text("R$ mil · entradas e saídas").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Menu {
                    Button("Todos os meses") {
                        mesSelecionado = nil
                        Task { await carregarFluxo() }
                    }
                    ForEach(ds.meses) { m in
                        Button(m.label + (m.parcial == true ? " ●" : "")) {
                            mesSelecionado = m.mes
                            Task { await carregarFluxo() }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(mesSelecionado.flatMap { iso in ds.meses.first { $0.mes == iso }?.label } ?? "Todos")
                            .font(.caption).fontWeight(.medium)
                        Image(systemName: "chevron.down").font(.caption2)
                    }
                    .foregroundStyle(brand)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(brand.opacity(0.1), in: Capsule())
                }
            }

            Chart {
                ForEach(ds.fluxo) { m in
                    BarMark(x: .value("Mês", m.mesLabel),
                            y: .value("E",   m.totalEntradas / 1000))
                        .foregroundStyle(brand.opacity(m.parcial == true ? 0.5 : 0.85))
                        .cornerRadius(3)
                    BarMark(x: .value("Mês", m.mesLabel),
                            y: .value("S",  -m.totalSaidas / 1000))
                        .foregroundStyle(Color.secondary.opacity(0.35))
                        .cornerRadius(3)
                }
                ForEach(ds.fluxo) { m in
                    LineMark(x: .value("Mês", m.mesLabel),
                             y: .value("Saldo", m.saldoPeriodo / 1000))
                        .foregroundStyle(m.saldoNegativo ? Color.red : Color.orange)
                        .lineStyle(.init(lineWidth: 2.5))
                        .symbol {
                            Circle()
                                .fill(m.saldoNegativo ? Color.red : Color.orange)
                                .frame(width: 7, height: 7)
                        }
                }
            }
            .chartXAxis {
                AxisMarks { AxisValueLabel().font(.system(size: 9)).foregroundStyle(Color.secondary) }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine(stroke: .init(lineWidth: 0.5))
                        .foregroundStyle(Color.secondary.opacity(0.2))
                    AxisValueLabel().font(.system(size: 9)).foregroundStyle(Color.secondary)
                }
            }
            .frame(height: ds.fluxo.count == 1 ? 110 : 165)

            HStack(spacing: 12) {
                LegDot(cor: brand,      label: "Entradas")
                LegDot(cor: .secondary, label: "Saídas")
                LegDot(cor: .orange,    label: "Saldo")
                if ds.fluxo.contains(where: { $0.saldoNegativo }) {
                    LegDot(cor: .red, label: "Negativo")
                }
            }
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: - Curva ABC

    func abcCard(_ abc: [AbcItemAPI]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Curva ABC").font(.subheadline).fontWeight(.bold)
                    Text("Receita 6 meses · R$ mil").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(["A","B","C"], id: \.self) { c in
                        let cor: Color = c == "A" ? brand : c == "B" ? .blue : .orange
                        Text(c).font(.caption2).fontWeight(.bold).foregroundColor(cor)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(cor.opacity(0.12)).cornerRadius(4)
                    }
                }
            }
          
        }
        .padding(16)
        .background(Color(.systemBackground))
        .cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: - Mix Estoque

    func mixCard(_ mix: [MixCategoriaAPI]) -> some View {
        let cores: [String: Color] = [
            "Alimentício": brand, "Bebidas": .blue, "Limpeza": .indigo,
            "Higiene Pessoal": Color(hex: "#8b5cf6"), "Outros": .orange,
        ]
        return VStack(alignment: .leading, spacing: 8) {
            Text("Mix Estoque").font(.subheadline).fontWeight(.bold)
            Chart(mix) { c in
                SectorMark(angle: .value("Pct", c.pct),
                           innerRadius: .ratio(0.55), angularInset: 2)
                    .foregroundStyle(cores[c.categoria] ?? .gray).cornerRadius(4)
            }
            .frame(height: 120)
            VStack(spacing: 4) {
                ForEach(mix) { c in
                    let cor = cores[c.categoria] ?? .gray
                    HStack(spacing: 5) {
                        Circle().fill(cor).frame(width: 6, height: 6)
                        Text(c.categoria).font(.caption2).lineLimit(1)
                        Spacer()
                        Text("\(c.pct)%").font(.caption2).fontWeight(.semibold).foregroundColor(cor)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity)
        .background(Color(.systemBackground)).cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: - CDs

    func cdCard(_ deps: [DepositoStatusAPI]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("CDs · Ocupação").font(.subheadline).fontWeight(.bold)
            ForEach(deps) { dep in
                let cor: Color = dep.ocupacaoPct > 85 ? .red : dep.ocupacaoPct > 60 ? .orange : brand
                VStack(spacing: 3) {
                    HStack {
                        Text(dep.abrev).font(.system(size: 10, weight: .bold)).foregroundColor(cor)
                        Spacer()
                        if dep.alertas > 0 {
                            Text("\(dep.alertas)⚠")
                                .font(.system(size: 9, weight: .bold)).foregroundColor(.orange)
                        }
                        Text("\(Int(dep.ocupacaoPct))%")
                            .font(.system(size: 10, weight: .semibold)).foregroundColor(cor)
                    }
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.secondary.opacity(0.12)).frame(height: 4)
                            Capsule().fill(cor)
                                .frame(width: g.size.width * dep.ocupacaoPct / 100, height: 4)
                        }
                    }
                    .frame(height: 4)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity)
        .background(Color(.systemBackground)).cornerRadius(16)
        .shadow(color: .black.opacity(0.04), radius: 8, y: 2)
    }

    // MARK: - Acumulado

    func acumuladoGrid(_ a: AcumuladoAPI) -> some View {
        let items: [(String, String, Color)] = [
            ("Receita Bruta 6m",  "R$ \(formatarK(a.receitaBruta))",                        brand),
            ("Lucro Bruto 6m",    "R$ \(formatarK(a.lucroBruto))",                          brand),
            ("Margem Bruta",      "\(String(format: "%.1f", a.margemBrutaPct))%",           brand),
            ("Lucro Líquido 6m",  "R$ \(formatarK(a.lucroLiquido))",                        .blue),
            ("Margem Líquida",    "\(String(format: "%.1f", a.margemLiquidaPct))%",         .blue),
            ("EBITDA Médio",      "\(String(format: "%.1f", a.ebitdaPct))%",                Color(hex: "#8b5cf6")),
            ("ROI Anualizado",    "\(String(format: "%.1f", a.roiAnualizadoPct))%",         .orange),
            ("Giro de Estoque",   "\(String(format: "%.2f", a.giroEstoque))x",              .orange),
            ("Ponto Equilíbrio",  "R$ \(formatarK(a.pontoEquilibrioMensal))/mês",           .secondary),
            ("Período",           a.periodo,                                                 .secondary),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            Text("Acumulado · \(a.periodo)").font(.subheadline).fontWeight(.bold)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(items, id: \.0) { label, value, cor in
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 3).fill(cor.opacity(0.2)).frame(width: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label).font(.caption2).foregroundColor(.secondary)
                            Text(value).font(.subheadline).fontWeight(.bold)
                                .foregroundColor(cor == .secondary ? .secondary : cor)
                        }
                        Spacer()
                    }
                    .padding(12).background(Color(.systemBackground)).cornerRadius(10)
                }
            }
        }
        .padding(16).background(Color(.systemGroupedBackground))
    }

    // MARK: - Helpers

    func formatarK(_ v: Double) -> String {
        if v >= 1_000_000 { return String(format: "%.2fM", v / 1_000_000) }
        if v >= 1_000     { return String(format: "%.0fK", v / 1_000) }
        return String(format: "%.0f", v)
    }
    func formatarMilhares(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal; f.groupingSeparator = "."; f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
    }
}

// MARK: - Componente LegDot

struct LegDot: View {
    let cor: Color; let label: String
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(cor).frame(width: 6, height: 6)
            Text(label).font(.caption2).foregroundColor(.secondary)
        }
    }
}

#Preview { DashboardFinanceiroView() }
