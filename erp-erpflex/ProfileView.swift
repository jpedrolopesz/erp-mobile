import SwiftUI

private let brand = Color(hex: "#20c997")

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var perfil: PerfilAPI?
    @State private var carregando = true

    var body: some View {
        NavigationStack {
            Group {
                if carregando {
                    ProgressView()
                        .tint(brand)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let p = perfil {
                    conteudo(p)
                } else {
                    Text("Erro ao carregar perfil")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Perfil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .foregroundStyle(brand)
                }
            }
            .task {
                await carregar()
            }
        }
    }

    func conteudo(_ p: PerfilAPI) -> some View {
        List {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(brand)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.usuario.nome)
                            .font(.headline)

                        Text(p.usuario.cargo)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Text(p.usuario.email)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 8)
            }

            Section("Empresa") {
                LabeledContent("Razão Social", value: p.empresa.razaoSocial)
                LabeledContent("CNPJ", value: p.empresa.cnpj)
                LabeledContent("Segmento", value: p.empresa.segmento)
                LabeledContent("CDs Ativos", value: "\(p.empresa.totalCds) depósitos")
            }

            Section("Acesso") {
                LabeledContent("Perfil", value: p.usuario.perfilAcesso)
            }

            Section("Módulos ativos") {
                ForEach(p.modulos) { m in
                    Label(m.nome, systemImage: m.icone)
                        .foregroundStyle(brand)
                }
            }

            Section {
                Button(role: .destructive) {
                    dismiss()
                } label: {
                    Label("Sair da conta",
                          systemImage: "rectangle.portrait.and.arrow.right")
                }
            }
        }
    }

    func carregar() async {
        do {
            perfil = try await PerfilRepository.carregar()
            carregando = false
        } catch {
            print("Erro ao carregar perfil:", error)
            carregando = false
        }
    }
}

#Preview {
    ProfileView()
}
