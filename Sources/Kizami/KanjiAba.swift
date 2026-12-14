import AppKit
import Carbon.HIToolbox
import Observation
import SwiftUI

/// A aba do Kanji na ilha aberta: as ações numa linha, como a grade de atalhos, e as skills embaixo.
struct AbaKanji: View {
    let estado: EstadoIlha
    let kanji: PonteKanji
    let mural: Mural

    static let alturaSkills: CGFloat = 44
    static let espaco: CGFloat = 6

    /// Altura do conteúdo da aba, para a ilha se dimensionar.
    static func altura(skills: Int) -> CGFloat { Geometria.alturaKanji(skills: skills) }

    init(estado: EstadoIlha, kanji: PonteKanji, mural: Mural) {
        self.estado = estado
        self.kanji = kanji
        self.mural = mural
    }

    var body: some View {
        Group {
            if kanji.instalado {
                VStack(spacing: Self.espaco) {
                    acoes
                    if !kanji.skills.isEmpty { skills }
                }
            } else {
                Text("Kanji não está instalado")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).frame(height: Geometria.alturaAtalhos)
            }
        }
        .lineLimit(1)
        .padding(.horizontal, 10)
        .onAppear { kanji.recarregar() }
    }

    private var acoes: some View {
        HStack(spacing: 4) {
            ForEach(kanji.acoes) { acao in
                botao(acao.simbolo, acao.nome, legenda: Text(verbatim: acao.teclas.legenda), ajuda: acao.ajuda) {
                    recolherEntao { kanji.executar(acao) }
                }
                // Ao lado de transcrever o Mac. Sem atalho no Kanji: a legenda diz de onde o link vem.
                if acao.tipo == .transcrever, kanji.recebeLink {
                    botao("link", "Transcrever link", legenda: Text("o link copiado"),
                          ajuda: "Manda o link copiado para o Kanji transcrever, sem tocar o vídeo") {
                        // A ilha nunca recebe teclado (regra 3): sem campo para colar, o link é o que está copiado.
                        let copiado = NSPasteboard.general.string(forType: .string)
                        recolherEntao { kanji.transcrever(copiado: copiado) }
                    }
                }
            }
        }
        .frame(height: Geometria.alturaAtalhos)
    }

    private func botao(_ simbolo: String, _ nome: LocalizedStringKey, legenda: Text, ajuda: LocalizedStringKey,
                       acao: @escaping @MainActor () -> Void) -> some View {
        Button(action: acao) {
            VStack(spacing: 3) {
                Image(systemName: simbolo).font(.system(size: 17, weight: .medium)).frame(height: 22)
                Text(nome).font(.caption2.weight(.semibold))
                legenda.font(.system(size: 9)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .vidroDeControle(raio: 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(Text(ajuda))
    }

    private var skills: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(kanji.skills) { skill in
                    Button {
                        recolherEntao { kanji.executar(skill) }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(cor(skill.cor)).frame(width: 7, height: 7)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: skill.nome).font(.caption2.weight(.semibold))
                                Text(verbatim: skill.teclas?.legenda ?? "—").font(.system(size: 9)).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(minWidth: 72, maxHeight: .infinity, alignment: .leading)
                        .vidroDeControle(raio: 10)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .disabled(skill.teclas == nil)
                    .opacity(skill.teclas == nil ? 0.4 : 1)
                    .help(skill.teclas == nil ? Text("Sem atalho livre: escolha um para esta skill no Kanji")
                                              : Text("Começa um ditado com esta skill"))
                }
            }
        }
        .frame(height: Self.alturaSkills)
    }

    /// A ilha recolhe antes, como na grade de atalhos: o foco e o cursor voltam ao app da pessoa, onde o texto vai cair.
    private func recolherEntao(_ acao: @escaping @MainActor () -> Void) {
        estado.recolher = true
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            acao()
        }
    }

    private func cor(_ nome: String) -> Color {
        switch nome {
        case "verde": .green
        case "azul": .blue
        case "roxo": .purple
        case "rosa": .pink
        case "ciano": .cyan
        case "amarelo": .yellow
        default: .white
        }
    }
}
