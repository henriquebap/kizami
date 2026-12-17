import AppKit
import Observation

/// A previsão de hoje, como a ilha mostra. Só sai de `OpenMeteo.previsao(de:obtida:)`, que descarta número estranho.
struct Previsao: Equatable, Sendable {
    let temperatura: Double
    let maxima: Double
    let minima: Double
    /// Chance de chuva no dia, 0 a 100. Nil quando o Open-Meteo não tem o dado para o lugar.
    let chuva: Int?
    /// Código WMO do tempo agora.
    let codigo: Int
    let dia: Bool
    let obtida: Date
    /// Quando a chuva começa, se começa na próxima hora e ainda não está chovendo (`chuvaChegando`).
    var chuvaAs: Date? = nil
    /// As horas de hoje no lugar, para a linha do tempo do cartão do dia. Vazia se a série veio torta.
    var horas: [HoraPrevista] = []

    var simbolo: String { Previsao.simbolo(codigo: codigo, dia: dia) }
    var descricao: String? { Previsao.descricao(codigo: codigo) }

    /// Símbolos com versão multicolor. Noite só muda onde o sol aparece no desenho.
    static func simbolo(codigo: Int, dia: Bool) -> String {
        switch codigo {
        case 0: dia ? "sun.max.fill" : "moon.stars.fill"
        case 1, 2: dia ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51, 53, 55, 56, 57: "cloud.drizzle.fill"
        case 61, 63, 66: "cloud.rain.fill"
        case 65, 67: "cloud.heavyrain.fill"
        case 80, 81, 82: dia ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 71, 73, 75, 77, 85, 86: "cloud.snow.fill"
        case 95, 96, 99: "cloud.bolt.rain.fill"
        default: "thermometer.medium"
        }
    }

    /// Nil para um código que a tabela WMO não tem: a dica mostra só a cidade.
    static func descricao(codigo: Int) -> String? {
        switch codigo {
        case 0: String(localized: "Céu limpo")
        case 1, 2: String(localized: "Parcialmente nublado")
        case 3: String(localized: "Nublado")
        case 45, 48: String(localized: "Neblina")
        case 51, 53, 55, 56, 57: String(localized: "Garoa")
        case 61, 63, 65, 66, 67: String(localized: "Chuva")
        case 80, 81, 82: String(localized: "Pancadas de chuva")
        case 71, 73, 75, 77, 85, 86: String(localized: "Neve")
        case 95, 96, 99: String(localized: "Trovoada")
        default: nil
        }
    }

    /// Um quarto de hora, o passo da série `minutely_15`.
    static let passo: TimeInterval = 15 * 60
    /// Até onde olhar: com atualização a cada 15 min, o aviso sai entre 45 e 60 min antes, a tempo de fechar a janela
    /// ou sair antes; mais longe, a previsão de hora em hora (no Brasil a série de 15 min é interpolada dela) erra demais.
    static let janelaChuva: TimeInterval = 60 * 60
    /// 0,2 mm em 15 min (~0,8 mm/h): chuva que molha quem está na rua. Abaixo disso é garoa, ou o resto que a
    /// interpolação espalha em volta de uma chuva prevista para a hora vizinha; avisaria à toa.
    static let limiarChuva = 0.2

    /// O início da primeira chuva da próxima hora, ou nil se não vem chuva ou se já está chovendo
    /// (aí o aviso chega tarde: a pessoa já sabe). Quarto de hora passado ou abaixo do limiar não conta.
    /// Não supõe a série ordenada.
    static func chuvaChegando(_ serie: [(inicio: Date, mm: Double)], agora: Date) -> Date? {
        let molhados = serie.filter { $0.mm >= limiarChuva }.map(\.inicio)
        if molhados.contains(where: { $0 <= agora && agora < $0 + passo }) { return nil }
        return molhados.filter { $0 > agora && $0 <= agora + janelaChuva }.min()
    }

    /// Chance a partir da qual a hora ganha a faixa listrada: metade ou mais, "deve chover".
    static let limiarFaixa = 50

    /// As faixas de chuva da linha do tempo de `dia`, das 8 h às 20 h no `calendario`: horas seguidas com chance
    /// de pelo menos `limiarFaixa`, cortadas na janela, com a maior chance de cada uma. A chance de uma hora vale
    /// para a hora *anterior* ao horário (documentação do Open-Meteo), como a chuva de 15 min.
    static func faixasDeChuva(_ horas: [HoraPrevista], dia: Date, calendario: Calendar) -> [FaixaDeChuva] {
        guard let abre = calendario.date(bySettingHour: 8, minute: 0, second: 0, of: dia),
              let fecha = calendario.date(bySettingHour: 20, minute: 0, second: 0, of: dia) else { return [] }
        var faixas: [FaixaDeChuva] = []
        for hora in horas.sorted(by: { $0.hora < $1.hora }) {
            guard let chance = hora.chuva, chance >= limiarFaixa else { continue }
            let inicio = max(hora.hora - 3600, abre), fim = min(hora.hora, fecha)
            guard inicio < fim else { continue }
            if let ultima = faixas.last, ultima.fim == inicio {
                faixas[faixas.count - 1] = FaixaDeChuva(inicio: ultima.inicio, fim: fim, maxima: max(ultima.maxima, chance))
            } else {
                faixas.append(FaixaDeChuva(inicio: inicio, fim: fim, maxima: chance))
            }
        }
        return faixas
    }

    /// "23°", arredondado. Sem unidade: a pessoa sabe se mora em lugar de Celsius, e o espaço do chip é pouco.
    static func graus(_ valor: Double) -> String { "\(Int(valor.rounded()))°" }
}

/// Uma hora da série `hourly`: a temperatura no horário e a chance de chuva da hora que termina nele.
struct HoraPrevista: Equatable, Sendable {
    let hora: Date
    let temperatura: Double
    /// 0 a 100. Nil quando o Open-Meteo não tem o dado para o lugar.
    let chuva: Int?
    /// Código WMO da hora, para o símbolo da previsão expandida. Nil sem o dado.
    var codigo: Int? = nil

    /// Sem `is_day` por hora: das 6 h às 18 h conta como dia. Errar o sol por uma hora só troca a lua pelo sol.
    func simbolo(calendario: Calendar = .current) -> String? {
        codigo.map { Previsao.simbolo(codigo: $0, dia: (6..<18).contains(calendario.component(.hour, from: hora))) }
    }
}

/// Um trecho listrado da linha do tempo: chuva provável de `inicio` a `fim`, com a maior chance dele.
struct FaixaDeChuva: Equatable, Sendable {
    let inicio: Date
    let fim: Date
    let maxima: Int
}

/// O lugar escolhido nos Ajustes, como fica guardado no `UserDefaults`.
struct Lugar: Codable, Equatable, Sendable {
    let nome: String
    let latitude: Double
    let longitude: Double
    /// O fuso IANA da busca ("Europe/Warsaw"), para a hora das outras cidades. Nil no lugar guardado antes da v0.19.
    var fuso: String? = nil

    var fusoHorario: TimeZone? { fuso.flatMap(TimeZone.init(identifier:)) }

    var valido: Bool {
        !nome.isEmpty && nome.count <= 100 && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

/// O Open-Meteo: previsão e busca de cidade, sem chave. Tudo que chega dele é dado de fora: passa pelas
/// regras daqui antes de virar `Previsao` ou `Lugar`.
enum OpenMeteo {
    static let hostPrevisao = "api.open-meteo.com"
    static let hostBusca = "geocoding-api.open-meteo.com"
    /// A resposta de verdade tem uns 2 KB; o teto só existe para um servidor errado não encher a memória.
    static let tamanhoMaximo = 200_000
    static let temperaturas = -90.0...60.0

    // Só os campos usados. `results` falta quando a busca não acha nada (visto na resposta real).
    struct RespostaPrevisao: Decodable {
        struct Atual: Decodable {
            let temperature_2m: Double
            let weather_code: Int
            let is_day: Int
        }
        struct Diaria: Decodable {
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let precipitation_probability_max: [Int?]?
        }
        /// De 15 em 15 min. Opcional: a resposta sem ele continua valendo, só sem o aviso de chuva.
        struct Quinze: Decodable {
            /// Segundos desde 1970 (`timeformat=unixtime`): o horário local do JSON viria sem fuso.
            let time: [Double]
            /// Soma dos 15 min *anteriores* ao horário (documentação do Open-Meteo).
            let precipitation: [Double?]
        }
        /// De hora em hora, só o dia de hoje (`forecast_days=1`). Opcional como a de 15 min.
        struct Horaria: Decodable {
            let time: [Double]
            let temperature_2m: [Double?]
            let precipitation_probability: [Int?]?
            let weather_code: [Int?]?
        }
        let current: Atual
        let daily: Diaria
        let minutely_15: Quinze?
        let hourly: Horaria?
    }

    struct RespostaBusca: Decodable {
        struct Resultado: Decodable {
            let name: String
            let latitude: Double
            let longitude: Double
            let admin1: String?
            let timezone: String?
        }
        let results: [Resultado]?
    }

    /// Coordenadas com ponto: um Mac em português formataria "-23,5475", e a API recusaria.
    static func urlPrevisao(_ lugar: Lugar) -> URL? {
        let posix = Locale(identifier: "en_US_POSIX")
        var c = URLComponents()
        c.scheme = "https"
        c.host = hostPrevisao
        c.path = "/v1/forecast"
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.4f", locale: posix, lugar.latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.4f", locale: posix, lugar.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "daily", value: "temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            // O "hoje" da máxima e da mínima é o dia do lugar, não o do fuso do Mac.
            URLQueryItem(name: "timezone", value: "auto"),
            // Dois dias: a máxima e a mínima são as do primeiro (hoje); as horas de amanhã deixam a previsão expandida
            // ter as próximas horas mesmo à noite. A linha do tempo do cartão do dia corta no dia dela.
            URLQueryItem(name: "forecast_days", value: "2"),
            URLQueryItem(name: "hourly", value: "temperature_2m,precipitation_probability,weather_code"),
            // 8 quartos de hora a partir do atual: cobre a janela de 1 h do aviso de chuva com folga.
            URLQueryItem(name: "minutely_15", value: "precipitation"),
            URLQueryItem(name: "forecast_minutely_15", value: "8"),
            URLQueryItem(name: "timeformat", value: "unixtime"),
        ]
        return c.url
    }

    static func urlBusca(_ nome: String) -> URL? {
        var c = URLComponents()
        c.scheme = "https"
        c.host = hostBusca
        c.path = "/v1/search"
        c.queryItems = [
            URLQueryItem(name: "name", value: nome),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "pt"),
            URLQueryItem(name: "format", value: "json"),
        ]
        return c.url
    }

    /// Nil se faltar campo ou algum número for implausível: melhor não mostrar nada que mostrar 900°.
    static func previsao(de dados: Data, obtida: Date) -> Previsao? {
        guard let r = try? JSONDecoder().decode(RespostaPrevisao.self, from: dados),
              let maxima = r.daily.temperature_2m_max.first ?? nil,
              let minima = r.daily.temperature_2m_min.first ?? nil,
              [r.current.temperature_2m, maxima, minima].allSatisfy({ $0.isFinite && temperaturas.contains($0) }),
              (0...99).contains(r.current.weather_code) else { return nil }
        let chuva = r.daily.precipitation_probability_max?.first ?? nil
        guard chuva.map({ (0...100).contains($0) }) ?? true else { return nil }
        return Previsao(temperatura: r.current.temperature_2m, maxima: maxima, minima: minima, chuva: chuva,
                        codigo: r.current.weather_code, dia: r.current.is_day == 1, obtida: obtida,
                        chuvaAs: Previsao.chuvaChegando(serie(r.minutely_15), agora: obtida), horas: horas(r.hourly))
    }

    /// As horas da série. Vazia se vier torta (tamanhos diferentes, número impossível): sem linha do tempo, mas a
    /// temperatura continua. Hora sem temperatura fica de fora; chance nula vira "sem dado".
    static func horas(_ horaria: RespostaPrevisao.Horaria?) -> [HoraPrevista] {
        guard let horaria else { return [] }
        let chances = horaria.precipitation_probability ?? Array(repeating: nil, count: horaria.time.count)
        let codigos = horaria.weather_code ?? Array(repeating: nil, count: horaria.time.count)
        guard horaria.time.count == horaria.temperature_2m.count, horaria.time.count == chances.count,
              horaria.time.count == codigos.count,
              horaria.time.allSatisfy(\.isFinite),
              horaria.temperature_2m.allSatisfy({ $0.map { $0.isFinite && temperaturas.contains($0) } ?? true }),
              chances.allSatisfy({ $0.map { (0...100).contains($0) } ?? true }),
              codigos.allSatisfy({ $0.map { (0...99).contains($0) } ?? true }) else { return [] }
        return horaria.time.indices.compactMap { i in
            horaria.temperature_2m[i].map {
                HoraPrevista(hora: Date(timeIntervalSince1970: horaria.time[i]), temperatura: $0, chuva: chances[i], codigo: codigos[i])
            }
        }
    }

    /// As próximas `n` horas a partir da hora em curso, para a previsão expandida.
    static func proximas(_ horas: [HoraPrevista], agora: Date, n: Int = 6) -> [HoraPrevista] {
        Array(horas.filter { $0.hora > agora - 3600 }.sorted { $0.hora < $1.hora }.prefix(n))
    }

    /// A série com o início de cada quarto de hora. Vazia se vier torta (tamanhos diferentes, número impossível):
    /// sem aviso de chuva, mas a temperatura continua. Null vira seco.
    static func serie(_ quinze: RespostaPrevisao.Quinze?) -> [(inicio: Date, mm: Double)] {
        guard let quinze, quinze.time.count == quinze.precipitation.count,
              quinze.time.allSatisfy(\.isFinite),
              quinze.precipitation.allSatisfy({ $0.map { $0.isFinite && (0...100).contains($0) } ?? true }) else { return [] }
        return zip(quinze.time, quinze.precipitation).map {
            (inicio: Date(timeIntervalSince1970: $0 - Previsao.passo), mm: $1 ?? 0)
        }
    }

    /// O primeiro resultado. "Campinas, São Paulo" ajuda a saber que achou a cidade certa; "São Paulo, São Paulo" não.
    static func lugar(de dados: Data) -> Lugar? {
        guard let r = try? JSONDecoder().decode(RespostaBusca.self, from: dados), let primeiro = r.results?.first,
              primeiro.latitude.isFinite, primeiro.longitude.isFinite else { return nil }
        let estado = primeiro.admin1.flatMap { $0.isEmpty || $0 == primeiro.name ? nil : $0 }
        // Fuso que o macOS não conhece fica de fora: a cidade vale para o tempo, só sem a hora.
        let fuso = primeiro.timezone.flatMap { TimeZone(identifier: $0) == nil ? nil : $0 }
        let lugar = Lugar(nome: [primeiro.name, estado].compactMap { $0 }.joined(separator: ", "),
                          latitude: primeiro.latitude, longitude: primeiro.longitude, fuso: fuso)
        return lugar.valido ? lugar : nil
    }

    /// A cidade com esse nome. Nil se não achou ou se a rede falhou.
    static func buscar(_ nome: String) async -> Lugar? {
        let nome = nome.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nome.isEmpty, nome.count <= 100, let url = urlBusca(nome) else { return nil }
        let inicio = ContinuousClock.now
        guard let dados = await baixar(url), let lugar = lugar(de: dados) else {
            registro.notice("tempo: cidade não encontrada ou sem rede (\(ContinuousClock.now - inicio, privacy: .public))")
            return nil
        }
        registro.info("tempo: cidade encontrada (\(ContinuousClock.now - inicio, privacy: .public))")
        return lugar
    }

    /// Só HTTPS para um dos dois hosts, também depois de redirecionamento; status 200; tamanho com teto.
    static func aceitar(_ dados: Data, _ resposta: URLResponse) -> Bool {
        guard let http = resposta as? HTTPURLResponse, http.statusCode == 200, let url = http.url else { return false }
        return doOpenMeteo(url) && dados.count <= tamanhoMaximo
    }

    static func doOpenMeteo(_ url: URL) -> Bool {
        url.scheme == "https" && [hostPrevisao, hostBusca].contains(url.host())
    }

    /// Efêmera: a cidade e as coordenadas vão na URL, e a sessão compartilhada as guardaria no cache em disco.
    // ponytail: o teto de tamanho é conferido depois de baixar; um delegate que corta no meio só se o Open-Meteo virar risco.
    private static let sessao = URLSession(configuration: .ephemeral)

    static func baixar(_ url: URL) async -> Data? {
        guard doOpenMeteo(url) else { return nil }
        var pedido = URLRequest(url: url)
        pedido.timeoutInterval = 10
        guard let (dados, resposta) = try? await sessao.data(for: pedido), aceitar(dados, resposta) else {
            return nil
        }
        return dados
    }
}

/// A temperatura do lugar que a pessoa digitou nos Ajustes. Sem lugar, `previsao` fica nil e o chip some.
@MainActor @Observable final class Tempo {
    static let chaveLocal = "tempo.local"
    static let idChuva = "kizami-chuva"
    /// A previsão não muda mais rápido que 30 min, mas a janela do aviso de chuva anda com o relógio: de 15 em 15,
    /// a chuva entra na janela com 45 a 60 min de antecedência, e não com só 30. São 96 pedidos por dia, longe do
    /// limite do Open-Meteo sem chave.
    private static let intervalo: Duration = .seconds(15 * 60)
    /// Sem rede por mais tempo que isso, a temperatura de antes já engana mais do que ajuda.
    static let validade: TimeInterval = 3 * 60 * 60

    private(set) var previsao: Previsao?
    /// O nome do lugar para mostrar (nos Ajustes e na dica do chip).
    private(set) var local: String?
    @ObservationIgnored private var lugar: Lugar?
    @ObservationIgnored private var ciclo: Task<Void, Never>?
    @ObservationIgnored private var despertar: (any NSObjectProtocol)?
    @ObservationIgnored private let mural: Mural
    /// O início da chuva já avisada: o episódio só avisa uma vez (`episodio`).
    // ponytail: só em memória; reabrir o app na mesma hora de chuva avisa de novo. Guardar nos UserDefaults se incomodar.
    @ObservationIgnored private var avisada: Date?

    init(mural: Mural) {
        self.mural = mural
    }

    /// O próximo estado do aviso: a chuva avisada que continua valendo e se publica um aviso novo.
    /// O episódio é esquecido quando a hora avisada passou e a série não prevê mais chuva (choveu, ou a previsão
    /// desistiu), ou uma hora depois da hora avisada de qualquer jeito: uma pancada curta entre duas atualizações
    /// não pode deixar a próxima chuva sem aviso. A previsão que só adia a chuva não avisa de novo.
    nonisolated static func episodio(chega: Date?, avisada: Date?, agora: Date)
        -> (avisada: Date?, publicar: Bool) {
        let vigente = avisada.flatMap { a in
            (chega != nil || agora < a) && agora < a + Previsao.janelaChuva ? a : nil
        }
        guard vigente == nil, let chega else { return (vigente, false) }
        return (chega, true)
    }

    func iniciar() {
        lugar = UserDefaults.standard.data(forKey: Self.chaveLocal)
            .flatMap { try? JSONDecoder().decode(Lugar.self, from: $0) }
            .flatMap { $0.valido ? $0 : nil }
        local = lugar?.nome
        // Depois de horas dormindo, a previsão está velha. Espera um pouco: logo ao acordar o Wi-Fi ainda não voltou.
        despertar = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.agendar(daqui: .seconds(10)) }
        }
        agendar(daqui: .zero)
    }

    /// Procura a cidade e passa a usá-la. Falso se não achou ou se a rede falhou; aí o lugar de antes continua.
    func trocarCidade(_ nome: String) async -> Bool {
        guard let novo = await OpenMeteo.buscar(nome) else { return false }
        if let json = try? JSONEncoder().encode(novo) { UserDefaults.standard.set(json, forKey: Self.chaveLocal) }
        lugar = novo
        local = novo.nome
        previsao = nil  // a temperatura de outra cidade não pode ficar à vista com o nome da nova
        esquecerChuva()
        agendar(daqui: .zero)
        return true
    }

    func esquecerCidade() {
        UserDefaults.standard.removeObject(forKey: Self.chaveLocal)
        ciclo?.cancel()
        lugar = nil
        local = nil
        previsao = nil
        esquecerChuva()
    }

    /// A chuva avisada era de outra cidade.
    private func esquecerChuva() {
        avisada = nil
        mural.remover(id: Self.idChuva)
    }

    private func avisarChuva(_ chega: Date?) {
        let (vigente, publicar) = Self.episodio(chega: chega, avisada: avisada, agora: .now)
        avisada = vigente
        guard publicar, let chega else { return }
        registro.info("tempo: aviso de chuva publicado")
        mural.receber(Atividade(id: Self.idChuva, titulo: Self.tituloChuva(chega), detalhe: local,
                                simbolo: "cloud.rain.fill", cor: "azul", expira: 20 * 60, prioridade: "normal"))
    }

    /// "Chuva às 14:30" no fuso e no formato do Mac. Hora, e não "em 20 min": o aviso fica na ilha um tempo,
    /// e a contagem envelheceria parada.
    static func tituloChuva(_ chega: Date) -> String {
        String(localized: "Chuva às \(chega.formatted(date: .omitted, time: .shortened))")
    }

    private func agendar(daqui espera: Duration) {
        ciclo?.cancel()
        guard lugar != nil else { return }
        ciclo = Task { [weak self] in
            var espera = espera
            while true {
                try? await Task.sleep(for: espera)
                guard !Task.isCancelled, let self else { return }
                await self.atualizar()
                espera = Tempo.intervalo
            }
        }
    }

    private func atualizar() async {
        guard let pedido = lugar, let url = OpenMeteo.urlPrevisao(pedido) else { return }
        let inicio = ContinuousClock.now
        let nova = await OpenMeteo.baixar(url).flatMap { OpenMeteo.previsao(de: $0, obtida: .now) }
        // A pessoa pode ter trocado de cidade enquanto a resposta vinha.
        guard lugar == pedido else { return }
        if let nova {
            registro.info("tempo: previsão obtida (\(ContinuousClock.now - inicio, privacy: .public))")
            previsao = nova
            avisarChuva(nova.chuvaAs)
        } else {
            registro.notice("tempo: previsão indisponível (\(ContinuousClock.now - inicio, privacy: .public))")
            if let velha = previsao, Date.now.timeIntervalSince(velha.obtida) > Self.validade { previsao = nil }
        }
    }
}

/// Uma cidade além da sua: a hora de lá e, quando já chegou, o tempo.
struct OutraCidade: Equatable, Sendable {
    let lugar: Lugar
    var previsao: Previsao?
}

enum Fuso {
    /// "−2 h", "+4 h", "+5h30" (Índia): quanto o relógio de lá está à frente do daqui em `data`. Na data, e não uma
    /// vez só, porque o horário de verão de cada lado muda a conta (Nova York é −2 h em novembro e −1 h em abril).
    static func diferenca(_ fuso: TimeZone, de local: TimeZone, em data: Date) -> String {
        let segundos = fuso.secondsFromGMT(for: data) - local.secondsFromGMT(for: data)
        guard segundos != 0 else { return String(localized: "mesmo fuso") }
        let sinal = segundos > 0 ? "+" : "−"
        let horas = abs(segundos) / 3600, minutos = abs(segundos) % 3600 / 60
        return minutos == 0 ? "\(sinal)\(horas) h" : "\(sinal)\(horas)h\(minutos)"
    }

    /// "Varsóvia" de "Varsóvia, Voivodia da Mazóvia": o rótulo do widget tem meia largura.
    static func curto(_ nome: String) -> String {
        nome.split(separator: ",").first.map(String.init) ?? nome
    }
}

/// As outras cidades dos Ajustes (até duas): a hora no fuso de lá e a temperatura. Sem aviso de chuva: a chuva
/// de outra cidade não muda o que a pessoa faz aqui.
@MainActor @Observable final class OutrasCidades {
    static let chave = "tempo.outras"
    // ponytail: duas, um par na grade. Mais pediria outra forma (uma lista), não mais quadrados.
    static let maximo = 2
    /// Só a temperatura: não precisa da pressa de 15 min do aviso de chuva.
    private static let intervalo: Duration = .seconds(30 * 60)

    private(set) var cidades: [OutraCidade] = []
    @ObservationIgnored private var ciclo: Task<Void, Never>?
    @ObservationIgnored private var despertar: (any NSObjectProtocol)?

    var cheia: Bool { cidades.count >= Self.maximo }

    func iniciar() {
        let guardados = UserDefaults.standard.data(forKey: Self.chave)
            .flatMap { try? JSONDecoder().decode([Lugar].self, from: $0) } ?? []
        cidades = guardados.filter(\.valido).prefix(Self.maximo).map { OutraCidade(lugar: $0) }
        despertar = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.agendar(daqui: .seconds(10)) }
        }
        agendar(daqui: .zero)
    }

    /// Procura e acrescenta. Falso se não achou, se a rede falhou ou se já tem duas; a mesma cidade de novo não duplica.
    func adicionar(_ nome: String) async -> Bool {
        guard !cheia, let nova = await OpenMeteo.buscar(nome) else { return false }
        if cidades.contains(where: { $0.lugar.nome == nova.nome }) { return true }
        guard !cheia else { return false }  // outra busca pode ter enchido enquanto esta vinha
        cidades.append(OutraCidade(lugar: nova))
        guardar()
        agendar(daqui: .zero)
        return true
    }

    func remover(_ lugar: Lugar) {
        cidades.removeAll { $0.lugar == lugar }
        guardar()
        if cidades.isEmpty { ciclo?.cancel() }
    }

    private func guardar() {
        if let json = try? JSONEncoder().encode(cidades.map(\.lugar)) { UserDefaults.standard.set(json, forKey: Self.chave) }
    }

    private func agendar(daqui espera: Duration) {
        ciclo?.cancel()
        guard !cidades.isEmpty else { return }
        ciclo = Task { [weak self] in
            var espera = espera
            while true {
                try? await Task.sleep(for: espera)
                guard !Task.isCancelled, let self else { return }
                await self.atualizar()
                espera = OutrasCidades.intervalo
            }
        }
    }

    // ponytail: reusa a URL da cidade principal, que pede também as horas e a chuva de 15 min (uns 2 KB a mais).
    private func atualizar() async {
        var obtidas = 0
        for lugar in cidades.map(\.lugar) {
            guard let url = OpenMeteo.urlPrevisao(lugar) else { continue }
            let nova = await OpenMeteo.baixar(url).flatMap { OpenMeteo.previsao(de: $0, obtida: .now) }
            // A pessoa pode ter removido a cidade enquanto a resposta vinha.
            guard let i = cidades.firstIndex(where: { $0.lugar == lugar }) else { continue }
            if let nova {
                cidades[i].previsao = nova
                obtidas += 1
            } else if let velha = cidades[i].previsao, Date.now.timeIntervalSince(velha.obtida) > Tempo.validade {
                cidades[i].previsao = nil
            }
        }
        registro.info("cidades: \(obtidas, privacy: .public) de \(self.cidades.count, privacy: .public) previsões obtidas")
    }
}
