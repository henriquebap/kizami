import Foundation

// A etapa de um pedido a partir do texto da notificação. As frases são prováveis, não copiadas do iFood:
// trocar pelas de um pedido real assim que houver um.
@MainActor func testarEntrega() {
    let casos: [(String, Entrega?)] = [
        ("Pedido confirmado\nO restaurante já recebeu", .confirmado),
        ("O restaurante aceitou seu pedido", .confirmado),
        ("Pedido confirmado e em preparo", .preparo),
        ("Estão preparando o seu pedido", .preparo),
        ("SEU PEDIDO SAIU PARA ENTREGA", .aCaminho),
        ("Seu pedido está a caminho", .aCaminho),
        ("Seu pedido está chegando!", .chegando),
        ("O entregador chegou", .chegando),
        ("João está chegando com seu pedido", .chegando),
        ("Seu pedido vai atrasar um pouco", .atrasado),
        ("Pedido atrasado, mas já saiu para entrega", .atrasado),
        ("Pedido entregue. Bom apetite!", .entregue),
        ("Seu pedido foi cancelado", .cancelado),
        // O que não é etapa de pedido.
        ("Seu pedido será entregue às 20:15", nil),
        ("A Black Friday está chegando: entrega grátis", nil),
        ("O fim de semana está chegando, faça seu pedido", nil),
        ("Seu cupom chegou", nil),
        ("Estamos preparando ofertas para você", nil),
    ]
    for (texto, esperado) in casos { conferir("entrega: \(texto)", Entrega.ler(texto), esperado) }

    var sp = Calendar(identifier: .gregorian)
    sp.timeZone = .current
    let agora = sp.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 19, minute: 30))!
    func as_(_ h: Int, _ m: Int, dia: Int = 17) -> Date { sp.date(from: DateComponents(year: 2026, month: 12, day: dia, hour: h, minute: m))! }
    let horarios: [(String, Date?)] = [
        ("Previsão: 20:15", as_(20, 15)), ("Chega às 20h15.", as_(20, 15)), ("chega até 20h", as_(20, 0)),
        ("Entre 20:05 e 20:25", as_(20, 25)), ("chega em 10 minutos", agora + 600), ("chega em 8-12 min", agora + 720),
        ("Confirmado às 19:10", nil), ("Pedido vai atrasar 10 min", nil), ("Pedido atrasado, chega às 20:40", as_(20, 40)),
        ("Código 2015", nil), ("Saiu para entrega", nil), ("chega em 500 min", nil),
        ("Chega em 1h", agora + 3600), ("chega em 1h30", agora + 5400), ("chega em até 2 horas", agora + 7200),
    ]
    for (texto, esperado) in horarios { conferir("previsão: \(texto)", Entrega.previsao(texto, agora: agora, calendario: sp), esperado) }
    conferir("previsão: depois da meia-noite é amanhã", Entrega.previsao("chega às 00:10", agora: as_(23, 50), calendario: sp), as_(0, 10, dia: 18))

    // Um pedido inteiro, como o mural o mostra.
    func msg(_ texto: String, minutos: Int? = nil) -> MensagemEntrega { MensagemEntrega(app: "iFood", texto: texto, minutos: minutos).validar()! }
    let mural = Mural(), entregas = Entregas(mural: mural)
    func pedido() -> Atividade? { mural.atividades.first { $0.id == "entrega-ifood" } }
    entregas.receber(msg("Pedido confirmado\nPrevisão: 20:15"), agora: agora)
    conferir("pedido: começa em 25%", pedido()?.progresso, 0.25)
    conferir("pedido: quanto falta e a hora", pedido()?.detalhe, "iFood · em 45 min · \(as_(20, 15).formatted(date: .omitted, time: .shortened))")
    mural.encerrarAviso()
    entregas.avancar(agora: as_(19, 50))
    conferir("pedido: o anel anda com o tempo", pedido()?.progresso, 0.56)  // 25% + 70% de 20/45
    conferir("pedido: andar não faz a ilha descer", mural.avisos.isEmpty, true)
    entregas.receber(msg("Saiu para entrega"), agora: as_(20, 0))
    conferir("pedido: saiu pula para 75% e guarda a previsão", [pedido()?.progresso, pedido()?.detalhe?.contains("em 15 min") == true ? 1 : 0], [0.75, 1])
    entregas.receber(msg("Cupom de R$ 20 para hoje"), agora: as_(20, 1))
    conferir("pedido: cupom entra em silêncio e não apaga o pedido", [mural.atividades.count, mural.atividades.last?.peso], [2, 0])
    entregas.receber(msg("Seu pedido será entregue às 20:30"), agora: as_(20, 5))
    conferir("pedido: previsão nova sem etapa mantém a etapa", pedido()?.titulo, Entrega.aCaminho.aparencia.titulo)
    conferir("pedido: com a previsão adiada o anel não volta", pedido()?.progresso, 0.82)  // 75% + 20% de 5/15
    mural.encerrarAviso()
    entregas.receber(msg("Seu pedido está chegando"), agora: as_(20, 20))
    conferir("pedido: chegando desce, com o anel", [mural.avisos.count, pedido()?.progresso == nil ? 0 : 1], [1, 1])
    mural.encerrarAviso()
    entregas.receber(msg("O entregador chegou"), agora: as_(20, 22))
    conferir("pedido: chegando de novo desce de novo", mural.avisos.map(\.id), ["entrega-ifood"])
    entregas.avancar(agora: as_(20, 30))
    conferir("pedido: na hora, para em 95%", pedido()?.progresso, 0.95)
    entregas.avancar(agora: as_(20, 31))
    conferir("pedido: passou da previsão avisa", [pedido()?.prioridade, pedido()?.progresso.map { "\($0)" }], ["alta", nil])
    entregas.receber(msg("Pedido entregue"), agora: as_(20, 35))
    conferir("pedido: entregue sem anel", [pedido()?.titulo, pedido()?.progresso.map { "\($0)" }], [Entrega.entregue.aparencia.titulo, nil])

    entregas.receber(msg("Pedido confirmado, chega às 21:30"), agora: as_(20, 40))
    mural.remover(id: "entrega-ifood")
    entregas.avancar(agora: as_(20, 41))
    conferir("pedido: tirado da ilha não volta sozinho", pedido(), nil)
    entregas.receber(msg("Pedido confirmado", minutos: 40), agora: as_(20, 45))
    entregas.avancar(agora: as_(21, 5))
    conferir("pedido: --minutos move o anel sem prometer horário", [pedido()?.progresso == 0.6 ? "0.6" : nil, pedido()?.detalhe], ["0.6", "iFood · Pedido confirmado"])
    entregas.avancar(agora: as_(21, 40))
    conferir("pedido: --minutos não vira atraso", pedido()?.titulo, Entrega.confirmado.aparencia.titulo)

    // Sequências que a revisão pegou.
    mural.limpar()
    entregas.receber(msg("Saiu para entrega, previsão 21:30"), agora: as_(21, 0))
    mural.encerrarAviso()
    entregas.receber(msg("Pedido confirmado"), agora: as_(21, 15))
    conferir("pedido: confirmado fora de ordem não volta nem desce", [pedido()?.titulo, mural.avisos.first?.id], [Entrega.aCaminho.aparencia.titulo, nil])
    mural.limpar()
    entregas.receber(msg("Saiu para entrega"), agora: as_(21, 0))
    entregas.receber(msg("Pedido confirmado"), agora: as_(21, 40))
    conferir("pedido: confirmado bem depois é outro pedido", pedido()?.progresso, 0.25)
    mural.limpar()
    entregas.receber(msg("Pedido confirmado", minutos: 20), agora: as_(19, 0))
    entregas.avancar(agora: as_(19, 22))
    entregas.receber(msg("Saiu para entrega"), agora: as_(19, 40))
    conferir("pedido: acabada a estimativa, o anel não volta", pedido()?.progresso, 0.95)
    mural.limpar()
    entregas.receber(MensagemEntrega(app: "x-outro", texto: "Pedido confirmado"), agora: agora)
    entregas.receber(MensagemEntrega(app: "x", texto: "Cupom 20%"), agora: agora)
    conferir("entrega: o cupom de um app não tem o id do pedido de outro", mural.atividades.count, 2)
    mural.limpar()
    let bandeiras = MensagemEntrega(app: String(repeating: "🇧🇷", count: 30), texto: "Pedido confirmado, chega às 20:30")
    entregas.receber(bandeiras, agora: agora)
    entregas.avancar(agora: as_(20, 0))
    conferir("entrega: nome comprido não perde o pedido", mural.atividades.first?.progresso, 0.6)

    conferir("entrega: todo símbolo e cor existe", Entrega.allCases.filter {
        let a = $0.aparencia, v = Atividade.validar(Atividade(id: "x", titulo: "x", simbolo: a.simbolo, cor: a.cor, prioridade: a.prioridade))
        return v?.simbolo != a.simbolo || v?.cor != a.cor || v?.prioridade != a.prioridade
    }, [])
    conferir("entrega: linhas viram uma só", msg("Saiu para entrega\nPrevisão: 20:15").texto, "Saiu para entrega · Previsão: 20:15")
    func ler(_ a: String...) -> Pedido? { Comando.ler(["entrega"] + a) }
    conferir("entrega pela linha de comando", ler("--app", "iFood", "--texto", "oi", "--minutos", "40"), .entrega(MensagemEntrega(app: "iFood", texto: "oi", minutos: 40)))
    conferir("entrega sem texto", ler("--app", "iFood", "--texto", " \n"), nil)
    conferir("entrega sem app", ler("--texto", "Pedido confirmado"), nil)
    conferir("entrega: minutos fora da faixa", [ler("--app", "x", "--texto", "y", "--minutos", "0"), ler("--app", "x", "--texto", "y", "--minutos", "já")], [nil, nil])
}
