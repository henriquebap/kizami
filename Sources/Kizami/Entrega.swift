import Foundation

/// A etapa de um pedido (iFood, Rappi…), lida do texto da notificação que um atalho do app Atalhos passa para
/// `Kizami entrega`. O Kizami não lê notificações nem fala com esses serviços.
/// A ordem dos casos é a da procura: "atrasado, mas já saiu" é atraso, "confirmado e em preparo" é preparo.
enum Entrega: CaseIterable {
    case cancelado, entregue, atrasado, chegando, aCaminho, preparo, confirmado

    /// Sem acentos e em minúsculas, como o texto chega em `ler`. Frases de pedido, não palavras soltas: o mesmo app
    /// manda "a Black Friday está chegando".
    // ponytail: frases prováveis, não as de um pedido real; acertar aqui (e no teste) com as notificações de verdade.
    private var frases: String {
        switch self {
        case .cancelado: #"pedido (foi )?cancelado|cancelou (o )?(seu )?pedido"#
        case .entregue: #"pedido (foi )?(entregue|concluido)|entrega (foi )?(concluida|realizada)"#
        case .atrasado: #"(pedido|entrega)\b.{0,20}\batras"#
        case .chegando: #"(pedido|entrega|entregador|entregadora) (ja )?(esta chegando|esta quase|chegou)|chegando com (o )?(seu )?pedido"#
        case .aCaminho: #"saiu (para|pra) (a )?entrega|(pedido|entregador|entregadora) (ja )?(esta )?a caminho"#
        case .preparo: #"em preparo|preparando (o )?(seu )?pedido|pedido (ja )?esta sendo preparado"#
        case .confirmado: #"pedido (foi )?(confirmado|aceito|recebido)|(confirmou|aceitou|recebeu|recebemos) (o )?(seu )?pedido"#
        }
    }

    /// nil quando o texto não fala de uma etapa: promoção, cupom ou uma frase que o Kizami ainda não conhece.
    static func ler(_ texto: String) -> Entrega? {
        let simples = simples(texto)
        return allCases.first { simples.range(of: $0.frases, options: .regularExpression) != nil }
    }

    /// O horário previsto no texto: "20:15", "20h15", "entre 20:05 e 20:25" (vale o fim) ou "em 10 min". Nil sem ele.
    /// Só vale o que cai entre agora e 3 h: "confirmado às 19:30" é a hora que passou, não a previsão.
    static func previsao(_ texto: String, agora: Date, calendario: Calendar = .current) -> Date? {
        let texto = simples(texto)
        // "em 1h30" é quanto falta, não a 1h30 da manhã.
        if let m = texto.firstMatch(of: #/\bem (?:ate |cerca de )?([1-3]) ?h(?:oras?)?([0-5]\d)?(?!\d)/#.wordBoundaryKind(.simple)), let h = Double(m.1) {
            return agora + h * 3600 + (m.2.flatMap { Double($0) } ?? 0) * 60
        }
        let horas = texto.matches(of: #/\b([01]?\d|2[0-3])(?:[:h]([0-5]\d)|h)(?!\d)/#.wordBoundaryKind(.simple)).compactMap { m -> Date? in
            guard let hora = Int(m.1), let data = calendario.date(bySettingHour: hora, minute: m.2.flatMap { Int($0) } ?? 0, second: 0, of: agora)
            else { return nil }
            // Pedido perto da meia-noite: 00:10 é amanhã.
            return data > agora ? data : calendario.date(byAdding: .day, value: 1, to: data)
        }.filter { $0 <= agora + 3 * 3600 }
        if let fim = horas.max() { return fim }
        // "vai atrasar 10 min" diz o atraso, não quanto falta.
        guard ler(texto) != .atrasado else { return nil }
        return texto.matches(of: #/\b(\d{1,3}) ?min(?:uto)?s?\b/#.wordBoundaryKind(.simple))
            .compactMap { Int($0.1) }.filter(MensagemEntrega.minutosAceitos.contains).max().map { agora + Double($0) * 60 }
    }

    /// O texto fala de quando o pedido chega, mesmo sem dizer a etapa: "será entregue às 20:15".
    static func falaDaPrevisao(_ texto: String) -> Bool {
        simples(texto).range(of: #"previs|pedido.{0,20}(chega|entregue)"#, options: .regularExpression) != nil
    }

    private static func simples(_ texto: String) -> String {
        texto.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
    }

    /// Onde o anel começa em cada etapa. Nil: sem previsão, a etapa fica sem anel.
    var base: Double? {
        switch self {
        case .confirmado: 0.25
        case .preparo: 0.5
        case .aCaminho: 0.75
        case .chegando, .atrasado, .entregue, .cancelado: nil
        }
    }

    /// A ordem do caminho. Nil para o que pode vir a qualquer momento (atraso, entrega, cancelamento).
    var passo: Int? { [Entrega.confirmado, .preparo, .aCaminho, .chegando].firstIndex(of: self) }

    var acabou: Bool { self == .entregue || self == .cancelado }

    var aparencia: (titulo: String, simbolo: String, cor: String, prioridade: String) {
        switch self {
        case .cancelado: (String(localized: "Pedido cancelado"), "xmark.circle.fill", "vermelho", "alta")
        case .entregue: (String(localized: "Pedido entregue"), "checkmark.circle.fill", "verde", "normal")
        case .atrasado: (String(localized: "Pedido atrasado"), "clock.badge.exclamationmark", "laranja", "alta")
        case .chegando: (String(localized: "Pedido chegando"), "figure.wave", "verde", "urgente")
        case .aCaminho: (String(localized: "Saiu para entrega"), "bicycle", "azul", "normal")
        case .preparo: (String(localized: "Pedido em preparo"), "frying.pan.fill", "amarelo", "normal")
        case .confirmado: (String(localized: "Pedido confirmado"), "bag.fill", "amarelo", "normal")
        }
    }
}

/// O que `Kizami entrega` manda ao app. Qualquer processo pode postar: passa por `validar` dos dois lados.
struct MensagemEntrega: Codable, Equatable, Sendable {
    static let minutosAceitos = 1...180
    let app: String
    let texto: String
    /// Quanto um pedido costuma levar, para o anel andar quando a notificação não traz o horário. Escolha da pessoa.
    var minutos: Int? = nil

    /// Nil sem app ou sem texto. As quebras de linha (título e mensagem) viram " · ": na limpeza sumiriam, colando as palavras.
    func validar() -> MensagemEntrega? {
        let app = Atividade.limpo(app, ate: 30)
        let linhas = texto.prefix(1000).split(whereSeparator: \.isNewline).map { Atividade.limpo(String($0), ate: 200) }.filter { !$0.isEmpty }
        guard !app.isEmpty, !linhas.isEmpty, minutos.map(Self.minutosAceitos.contains) ?? true else { return nil }
        return MensagemEntrega(app: app, texto: Atividade.limpo(linhas.joined(separator: " · "), ate: 400), minutos: minutos)
    }

    /// Cortado como `Atividade.validar` corta: um id maior que o da ilha nunca seria achado nela (`Entregas.naIlha`).
    var id: String { String(("entrega-" + app.lowercased()).unicodeScalars.prefix(64)) }
    /// Com outro começo, para o cupom de um app nunca ter o id do pedido de outro.
    var idOutro: String { "outro-" + id }
}

/// Um pedido em andamento. Pura: o anel e os textos saem daqui a partir da hora.
struct PedidoEmCurso: Equatable {
    /// O anel só fecha com "entregue": perto da previsão ele para aqui.
    static let teto = 0.95
    /// Um minuto de folga antes de dizer que passou da previsão.
    static let folga: TimeInterval = 60
    /// Até quanto tempo depois uma etapa anterior ainda é atraso da notificação, e não um pedido novo.
    static let foraDeOrdem: TimeInterval = 10 * 60

    let app: String
    var etapa: Entrega
    var texto: String
    var previsao: Date?
    /// A previsão veio de `--minutos`, não do app: move o anel, mas não vira horário na tela nem aviso de atraso.
    var estimada = false
    /// Onde o anel estava em `desde`, quando a etapa ou a previsão mudou pela última vez: ele segue dali, sem voltar.
    var piso: Double
    var desde: Date

    /// Nil quando o texto não é deste pedido: nem etapa, nem previsão de um pedido que já existe.
    static func depois(de atual: PedidoEmCurso?, _ m: MensagemEntrega, agora: Date, calendario: Calendar = .current) -> PedidoEmCurso? {
        let lida = Entrega.previsao(m.texto, agora: agora, calendario: calendario)
        guard let etapa = Entrega.ler(m.texto) ?? (lida != nil && Entrega.falaDaPrevisao(m.texto) ? atual?.etapa : nil) else { return nil }
        var atual = atual
        if let velho = atual, let antes = velho.etapa.passo, let novo = etapa.passo, novo < antes {
            // Uma notificação que chegou fora de ordem não faz o pedido voltar. Mas se o "entregue" do anterior se
            // perdeu, um "confirmado" muito depois é outro pedido, e começa do zero.
            if velho.correndo(agora) || agora < velho.desde + Self.foraDeOrdem { return velho }
            atual = nil
        }
        // Sem horário novo, o de antes continua valendo enquanto não passou.
        let antiga = atual?.previsao.flatMap { $0 > agora ? $0 : nil }
        let estimativa = atual == nil ? m.minutos.map { agora + Double($0) * 60 } : nil
        return PedidoEmCurso(app: m.app, etapa: etapa, texto: m.texto, previsao: lida ?? antiga ?? estimativa,
                             estimada: lida == nil && (antiga != nil ? atual?.estimada == true : estimativa != nil),
                             piso: max(etapa.base ?? 0, atual?.progresso(agora) ?? atual?.piso ?? 0), desde: agora)
    }

    func passou(_ agora: Date) -> Bool { !etapa.acabou && !estimada && previsao.map { agora >= $0 + Self.folga } ?? false }

    /// O tempo ainda muda alguma coisa na tela.
    func correndo(_ agora: Date) -> Bool {
        guard let previsao, !etapa.acabou else { return false }
        return agora < previsao + Self.folga
    }

    func progresso(_ agora: Date) -> Double? {
        guard !etapa.acabou else { return nil }
        guard let previsao else { return etapa.base.map { max($0, piso) } }
        let total = previsao.timeIntervalSince(desde)
        let fracao = total > 0 ? min(max(agora.timeIntervalSince(desde) / total, 0), 1) : 1
        // Em centésimos: o anel só se redesenha quando o percentual muda.
        return ((piso + max(Self.teto - piso, 0) * fracao) * 100).rounded() / 100
    }

    func atividade(id: String, agora: Date) -> Atividade {
        let a = etapa.aparencia
        if passou(agora), let previsao {
            let hora = previsao.formatted(date: .omitted, time: .shortened)
            return Atividade(id: id, titulo: String(localized: "Passou da previsão"), detalhe: String(localized: "\(app) · era para \(hora)"),
                             simbolo: "clock.badge.exclamationmark", cor: "laranja", expira: 3600, prioridade: "alta")
        }
        // Em andamento, o máximo (1 h) e não "até remover": se a notificação da entrega se perder, o pedido sai sozinho.
        return Atividade(id: id, titulo: a.titulo, detalhe: Atividade.limpo("\(app) · \(detalhe(agora))", ate: 120), simbolo: a.simbolo,
                         cor: a.cor, expira: etapa.acabou ? 600 : 3600, prioridade: a.prioridade, progresso: progresso(agora))
    }

    /// "em 12 min · 20:15" com a previsão do app; sem ela, o texto da notificação.
    private func detalhe(_ agora: Date) -> String {
        guard let previsao, !estimada, !etapa.acabou else { return texto }
        let faltam = max(1, Int((previsao.timeIntervalSince(agora) / 60).rounded(.up)))
        return String(localized: "em \(faltam) min") + " · " + previsao.formatted(date: .omitted, time: .shortened)
    }
}

/// Os pedidos na ilha, um por app. O texto vem de fora, então as atividades também contam como de fora (`deFora`).
// ponytail: um pedido por app, só em memória: dois ao mesmo tempo se misturam, e reabrir o app esquece a previsão.
// Separar pelo número do pedido, se ele vier no texto.
@MainActor final class Entregas {
    private var pedidos: [String: PedidoEmCurso] = [:]
    private var ciclo: Task<Void, Never>?
    private let mural: Mural

    init(mural: Mural) { self.mural = mural }

    func receber(_ mensagem: MensagemEntrega, agora: Date = .now) {
        let id = mensagem.id
        let atual = naIlha(id) ? pedidos[id] : nil
        guard let pedido = PedidoEmCurso.depois(de: atual, mensagem, agora: agora) else {
            // Não é etapa: entra sem descer, e com outro id, para um cupom não apagar o pedido em andamento.
            mural.receber(Atividade(id: mensagem.idOutro, titulo: mensagem.app, detalhe: Atividade.limpo(mensagem.texto, ate: 120),
                                    simbolo: "bag.fill", expira: 600, prioridade: "baixa"), deFora: true)
            return
        }
        if pedido == atual { return }  // etapa fora de ordem: nada muda
        pedidos[id] = pedido.etapa.acabou ? nil : pedido
        let atividade = pedido.atividade(id: id, agora: agora)
        // Chegando e atrasado descem sempre. Com o anel, um segundo "está chegando" só o moveria (`Mural.receber`):
        // por isso vai antes sem ele.
        if pedido.etapa.base == nil, atividade.progresso != nil {
            var semAnel = atividade
            semAnel.progresso = nil
            mural.receber(semAnel, deFora: true)
        }
        mural.receber(atividade, deFora: true)
        contar()
    }

    /// Anda o anel de cada pedido. Quem saiu da ilha (a pessoa tirou, ou expirou) é esquecido, não volta.
    func avancar(agora: Date = .now) {
        pedidos = pedidos.filter { naIlha($0.key) }
        for (id, pedido) in pedidos where pedido.previsao != nil {
            mural.receber(pedido.atividade(id: id, agora: agora), deFora: true)
        }
        // Avisou que passou da previsão: o relógio não tem mais o que contar.
        // O anel guarda onde estava, para a próxima etapa não o fazer voltar.
        for (id, pedido) in pedidos where !pedido.correndo(agora) {
            pedidos[id]?.piso = pedido.progresso(agora) ?? pedido.piso
            pedidos[id]?.previsao = nil
        }
    }

    private func naIlha(_ id: String) -> Bool { mural.atividades.contains { $0.id == id } }

    /// Uma vez por minuto, e só enquanto há uma previsão correndo. Um relógio só para todos: recomeçar a cada
    /// mensagem deixaria um app que manda muitas parar o pedido do outro.
    private func contar() {
        guard ciclo == nil else { return }
        ciclo = Task { [weak self] in
            while self?.pedidos.values.contains(where: { $0.previsao != nil }) == true {
                try? await Task.sleep(for: .seconds(60))
                self?.avancar()
            }
            self?.ciclo = nil
        }
    }
}
