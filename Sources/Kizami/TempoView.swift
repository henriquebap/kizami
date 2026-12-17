import SwiftUI

/// O widget do tempo: a cidade, a temperatura grande com o símbolo e, embaixo, uma informação só. Com chuva provável,
/// a chance de chuva, que é o que muda o que a pessoa faz (levar guarda-chuva); sem, a máxima e a mínima. Com chuva
/// chegando na próxima hora, a hora dela vence as duas: é a única coisa que pede ação agora. O resto fica na dica.
struct WidgetTempo: View {
    let tempo: Tempo
    let estado: EstadoIlha
    let espaco: Namespace.ID
    /// Clique: a previsão hora a hora expande no lugar.
    let aoClicar: () -> Void
    /// A partir daqui a chuva toma o lugar da máxima e da mínima.
    private static let chuvaProvavel = 50

    var body: some View {
        if let previsao = tempo.previsao {
            Quadro(id: "tempo", estado: estado, acao: aoClicar, espaco: espaco) {
                // verbatim: a cidade é a que a pessoa digitou.
                Cabeca(rotulo: tempo.local.map { Text(verbatim: $0) } ?? Text("Agora"))
                Valor {
                    Text(verbatim: Previsao.graus(previsao.temperatura))
                    Spacer(minLength: 0)
                    Image(systemName: previsao.simbolo).symbolRenderingMode(.multicolor).font(.system(size: 20))
                }
                // Por minuto: o guarda-chuva com a hora sai quando ela passa, sem esperar a próxima previsão.
                TimelineView(.everyMinute) { _ in Detalhe { detalhe(previsao) } }
            }
            .help(dica(previsao))
        }
    }

    /// A hora da chuva só enquanto ela ainda não chegou: depois a previsão seguinte já diz que está chovendo.
    private func chuvaChegando(_ previsao: Previsao) -> Date? {
        previsao.chuvaAs.flatMap { $0 > .now ? $0 : nil }
    }

    @ViewBuilder private func detalhe(_ previsao: Previsao) -> some View {
        if let chega = chuvaChegando(previsao) {
            Image(systemName: "umbrella.fill")
            Text(chega, format: .dateTime.hour().minute())
        } else if let chuva = previsao.chuva, chuva >= Self.chuvaProvavel {
            Image(systemName: "drop.fill")
            Text(verbatim: "\(chuva)%")
        } else {
            Text(verbatim: "↑\(Previsao.graus(previsao.maxima)) ↓\(Previsao.graus(previsao.minima))")
        }
    }

    private func dica(_ previsao: Previsao) -> String {
        [
            chuvaChegando(previsao).map(Tempo.tituloChuva),
            previsao.descricao,
            String(localized: "máx \(Previsao.graus(previsao.maxima)) · mín \(Previsao.graus(previsao.minima))"),
            previsao.chuva.map { chuva in
                let porcento = "\(chuva)%"  // como String: um % solto na chave da tradução viraria formato
                return String(localized: "Chance de chuva: \(porcento)")
            },
            tempo.local,
        ].compactMap { $0 }.joined(separator: "\n")
    }
}

/// O tempo que cresceu do quadro: as próximas horas, cada uma com o símbolo, a temperatura e a chance de chuva.
/// Sem a série de horas (o Open-Meteo não mandou), a descrição e a máxima e a mínima.
struct TempoExpandido: View {
    let tempo: Tempo
    let espaco: Namespace.ID
    let aoRecolher: () -> Void

    var body: some View {
        if let previsao = tempo.previsao {
            // verbatim: a cidade é a que a pessoa digitou.
            Expandido(id: "tempo", titulo: tempo.local.map { Text(verbatim: $0) } ?? Text("Agora"),
                      simbolo: previsao.simbolo, cor: .yellow, altura: Geometria.alturaExpandida(Geometria.alturaDasHoras),
                      espaco: espaco, aoRecolher: aoRecolher) {
                Text(verbatim: "↑\(Previsao.graus(previsao.maxima)) ↓\(Previsao.graus(previsao.minima))")
                    .font(Tipo.legenda).monospacedDigit().foregroundStyle(.secondary)
            } conteudo: {
                TimelineView(.everyMinute) { contexto in
                    let horas = OpenMeteo.proximas(previsao.horas, agora: contexto.date)
                    if horas.isEmpty {
                        Text(verbatim: previsao.descricao ?? Previsao.graus(previsao.temperatura))
                            .font(Tipo.corpo).foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 0) {
                            ForEach(horas, id: \.hora) { hora in coluna(hora, agora: contexto.date).frame(maxWidth: .infinity) }
                        }
                    }
                }
                .frame(height: Geometria.alturaDasHoras)
            }
        }
    }

    private func coluna(_ hora: HoraPrevista, agora: Date) -> some View {
        VStack(spacing: 4) {
            (hora.hora <= agora ? Text("Agora") : Text(hora.hora, format: .dateTime.hour()))
                .font(Tipo.legenda).foregroundStyle(.secondary)
            Image(systemName: hora.simbolo() ?? "thermometer.medium")
                .symbolRenderingMode(.multicolor).font(.system(size: 16)).frame(height: 20)
            Text(verbatim: Previsao.graus(hora.temperatura)).font(Tipo.titulo).monospacedDigit()
            // A chance só quando há: 0% em seis colunas seria ruído.
            Text(verbatim: hora.chuva.map { $0 >= 10 ? "\($0)%" : " " } ?? " ")
                .font(Tipo.legenda).monospacedDigit().foregroundStyle(.cyan)
        }
    }
}

/// Outra cidade: a hora de lá em grande, que é o que se esquece; embaixo a temperatura e a diferença de fuso.
struct WidgetCidade: View {
    let cidade: OutraCidade
    let estado: EstadoIlha

    var body: some View {
        Quadro(id: "cidade-\(cidade.lugar.nome)", estado: estado) {
            // verbatim: o nome vem da API.
            Cabeca(rotulo: Text(verbatim: Fuso.curto(cidade.lugar.nome)))
            // Por minuto: o relógio de lá anda. Só existe com a ilha aberta.
            TimelineView(.everyMinute) { contexto in
                VStack(alignment: .leading, spacing: 0) {
                    Valor {
                        if let fuso = cidade.lugar.fusoHorario {
                            Text(verbatim: contexto.date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: fuso)))
                        } else if let previsao = cidade.previsao {
                            Text(verbatim: Previsao.graus(previsao.temperatura))  // cidade guardada sem fuso: só o tempo
                        }
                        Spacer(minLength: 0)
                        if let previsao = cidade.previsao {
                            Image(systemName: previsao.simbolo).symbolRenderingMode(.multicolor).font(.system(size: 20))
                        }
                    }
                    Detalhe { Text(verbatim: detalhe(contexto.date)) }
                }
            }
        }
        .help(Text(verbatim: [cidade.lugar.nome, cidade.previsao?.descricao].compactMap { $0 }.joined(separator: "\n")))
    }

    /// "8° · −2 h". Sem previsão ainda, só o fuso; sem fuso, a temperatura já está no valor.
    private func detalhe(_ agora: Date) -> String {
        guard let fuso = cidade.lugar.fusoHorario else {
            return cidade.previsao.map { "↑\(Previsao.graus($0.maxima)) ↓\(Previsao.graus($0.minima))" } ?? ""
        }
        return [cidade.previsao.map { Previsao.graus($0.temperatura) }, Fuso.diferenca(fuso, de: .current, em: agora)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

/// A seção dos Ajustes: as cidades guardadas, cada uma com o botão de tirar, e o campo para pôr outra.
struct AjustesOutrasCidades: View {
    let cidades: OutrasCidades
    @Bindable var formulario: FormularioAjustes

    var body: some View {
        Section("Outras cidades") {
            ForEach(cidades.cidades, id: \.lugar.nome) { cidade in
                HStack {
                    Text(verbatim: cidade.lugar.nome).lineLimit(1).truncationMode(.middle)  // verbatim: o nome vem da API
                    Spacer()
                    Button("Remover", systemImage: "minus.circle.fill") { cidades.remover(cidade.lugar) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            if !cidades.cheia {
                HStack {
                    TextField("Adicionar cidade", text: $formulario.outraCidade).onSubmit(adicionar)
                    Button("Adicionar", action: adicionar)
                        .disabled(formulario.buscandoOutra || formulario.outraCidade.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            if formulario.naoAchouOutra {
                Text("Não encontrei essa cidade, ou a rede falhou.").font(.caption).foregroundStyle(.secondary)
            }
            Text("Até duas: a hora de lá e a temperatura aparecem no Início, com a diferença para o seu fuso.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func adicionar() {
        let nome = formulario.outraCidade.trimmingCharacters(in: .whitespaces)
        guard !nome.isEmpty, !formulario.buscandoOutra else { return }
        formulario.buscandoOutra = true
        formulario.naoAchouOutra = false
        Task {
            let achou = await cidades.adicionar(nome)
            formulario.buscandoOutra = false
            formulario.naoAchouOutra = !achou
            if achou { formulario.outraCidade = "" }
        }
    }
}
