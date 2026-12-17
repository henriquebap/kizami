# Arquitetura

*[Read in English](ARCHITECTURE.md)*

O Kizami é um binário só. Aberto sem argumentos, é o app da barra de menus que desenha a ilha. Com argumentos (`Kizami enviar …`, `Kizami claude`), é a linha de comando que fala com o app aberto e sai.

## O fluxo

```
fontes ──► Mural ──► IlhaView (uma por monitor, dentro de uma Janela)
   │                    ▲
   └── estado próprio ──┘   (tocando agora, sessões, hoje, interesses, apps, Kanji)
```

- **Fontes** produzem atividades ou o próprio estado observável:
  - as atividades que outros apps e scripts mandam (`Correio`);
  - as sessões do Claude Code (`Claude`);
  - os lembretes da agenda (`Agenda`);
  - os lembretes dos interesses e o placar ao vivo (`Interesses`, `Placar`);
  - o aviso de chuva (`Tempo`) e o fim do timer (`Cronometro`);
  - a CI e as revisões do GitHub (`GitHub`) e os downloads em andamento (`Downloads`);
  - a bateria e os emblemas do Dock (`Mac`);
  - os avisos dos atalhos (`Atalhos`, `KanjiAba`).
- **`Mural`** guarda as atividades:
  - no máximo 8, ordenadas pela prioridade e depois pela chegada (`Mural.antes`);
  - o prazo de cada uma, e a pilha de até 3 avisos que fazem a ilha descer por alguns segundos;
  - as ações de clique das fontes do próprio Kizami, mais o clique fixo na transcrição pronta do Kanji (`deFora`: abre, mas nunca conta como fonte própria sobre a tela cheia).
- **`IlhaView`** desenha uma ilha com tudo isso. A **`Janela`** é o `NSPanel` de um monitor: consulta o cursor para abrir e fechar a ilha, deixa os cliques passarem enquanto ela está fechada e a esconde no monitor em tela cheia.
- **`Kizami`** (em `KizamiApp.swift`) é a raiz de composição: cria as fontes uma vez e uma `Janela` por monitor, recriadas quando os monitores mudam.

## O protocolo

Notificações distribuídas com o nome `io.github.henriquebap.kizami.<ação>`, o conteúdo em `object` e `deliverImmediately: true`:

| Ação | Objeto |
|---|---|
| `enviar` | JSON da atividade: `id`, `titulo`, `detalhe?`, `simbolo?`, `cor?`, `expira?`, `prioridade?`, `progresso?` |
| `remover` | o id |
| `limpar` | nada |
| `entrega` | `{app, texto, minutos?}`, vindo do `Kizami entrega`; o `Entregas` guarda o pedido e anda o anel até a previsão, uma vez por minuto e só enquanto há uma |
| `claude` | `{id, pasta, evento, app}`, vindo do `Kizami claude` (hooks do Claude Code, [CLAUDE-HOOKS.md](CLAUDE-HOOKS.md)) |

Qualquer processo do Mac pode postar, então tudo o que chega é dado:
- validado por `Atividade.validar`: tamanho limitado, sem caracteres invisíveis nem de direção, só cores e prioridades conhecidas, só SF Symbols que existem;
- mostrado com `Text(verbatim:)`;
- nunca aberto nem executado. Ação de clique só existe para as fontes do próprio Kizami, com uma exceção: a transcrição pronta do Kanji (id `kanji-transcricao`, sem `progresso`) ganha um clique fixo que pede ao Kanji para abri-la. Ele não lê nada do conteúdo, então uma imitação só consegue abrir o Kanji, e não aparece sobre a tela cheia.

No sentido inverso, o Kizami posta duas notificações para o Kanji, `io.github.henriquebap.kanji.<ação>`:

| Ação | Objeto |
|---|---|
| `transcreverLink` | o link copiado (http/https com host); só enviado quando o Info.plist do Kanji tem `KanjiRecebeLink` |
| `abrirTranscricao` | nada; abrir a transcrição mais recente |

## As formas da ilha

As escolhas da pessoa (`Personalizacao`: abas, seções do Início, a ordem das asas) são lidas onde cada decisão já mora (`Cabecalho`, `painelAtual`, `asaAtual`), nunca como `if` espalhado pelas views.

A `Geometria` é pura. Ela é testada com medidas de telas reais e decide todos os tamanhos:

| Estado | Forma |
|---|---|
| repouso | uma pílula um pouco maior que o notch |
| fechada (`compacta`) | asas em volta do notch: até 3 ícones, a contagem do timer ou o placar ao vivo (`asaAtual` escolhe um) |
| aviso (`aviso`) | até 3 linhas abaixo do notch |
| aberta (`aberta`) | o cabeçalho (abas e ⚙︎) e as seções que têm o que mostrar |

A área do hover e a forma desenhada vêm sempre das mesmas funções (`tamanhoFechado`, `tamanhoAberto`), então as duas não se desencontram.

## Tela cheia

O macOS desenha um painel no nível da ilha até num espaço de tela cheia, então o próprio Kizami esconde a ilha. O sinal é que um monitor em tela cheia perde as janelas do papel de parede e da mesa do Finder, que o `CGWindowListCopyWindowInfo` lista sem permissão nenhuma. A conferência roda a cada troca de espaço, troca de monitor e quando o Mac acorda.

## Permissões e rede

| O quê | Pede |
|---|---|
| Capa e botões da música | Automação (Music, Spotify) |
| Próximo evento | Calendários |
| Emblemas do Dock, aba Atalhos, aba Kanji | Acessibilidade |
| Tempo | rede: Open-Meteo |
| Interesses, placar ao vivo | rede: o JSON público da ESPN, os ICS fixos da F2 (`files-f2.motorsportcalendars.com`), do WEC e da IMSA (`calendar.google.com`) e os links ICS que a pessoa cola |
| Não Perturbe no foco (opt-in) | dois atalhos que a pessoa cria, rodados com `shortcuts run` |
| Play/pause do navegador, colar dos Copiados | Acessibilidade |
| Espelho da câmera | Câmera |
| Downloads | a pasta Downloads |
| Lembretes | Lembretes |
| Fones conectados | Bluetooth |
| GitHub | a CLI `gh` que a pessoa logou (o Kizami nunca vê o token) |

Cada uma é opcional, e sem ela o resto continua funcionando. As chamadas de rede usam:
- só HTTPS, com timeout e teto de tamanho;
- redirecionamento conferido antes de ser seguido;
- uma sessão efêmera.

Conteúdo nunca vai para o log: títulos, nomes de pasta, a cidade, times, nomes de app e números de emblema. Só contagens e tempos.

O texto copiado fica só na memória. Copiados, Downloads, GitHub, Lembretes, Fones e o urgente por cima da tela cheia ficam desligados até a pessoa ligar.

## Energia

O SwiftUI desenha a ilha na CPU, e cada quadro de animação redesenha a ilha inteira (texto, capa, contorno). Por isso:
- nada anima sem parar com a ilha fechada: um enfeite contínuo (o equalizador) é uma layer do Core Animation, que roda no servidor de janelas;
- o que muda todo segundo (o timer nas asas) muda sem animação;
- uma fonte só escreve numa propriedade observada quando algo na tela muda (`SessoesClaude.mesmasNaTela`).
- o conteúdo aberto é montado uma vez no tamanho final e a forma só o revela ao crescer; as transições de conteúdo esmaecem em vez de desfocar. Deixar a grade seguir a largura da mola refazia o layout a cada quadro, e o `.blurReplace` desfocava a ilha inteira: juntos, eram quase metade da CPU de abrir.

- o que vem de fora só é lido enquanto está na tela: a posição do player uma vez por segundo só com a música expandida (`Janela.acertarProgresso`), o mês visível só com a agenda expandida (`Agenda.mostrar`);
- um aviso importante só passa na frente nas asas nos primeiros 2 minutos, virado por uma única Task agendada (`Mural.importante`), sem consulta repetida.

O Início é uma grade decidida por uma regra pura só, o `Painel` (em `Geometria.swift`): o cartão de destaque, os avisos, os widgets aos pares e a bandeja, com a altura de cada fileira. Quando a grade passaria de `alturaMaximaEmPe` (280 pt), ela vai de 2 trilhos para 4: cada cartão largo fica ao lado de um par de widgets e o resto vai aos pares, e as duas metades de uma linha ficam com a altura da mais alta, então os cantos se alinham em vez de a ilha descer pela tela. O `painelAtual` monta a grade a partir das fontes, e tanto o `tamanhoAberto` quanto o `InicioEmGrade` leem dela, então o desenho e a área do hover continuam batendo. Os cartões são preenchimentos, não vidro: como pede o HIG, o Liquid Glass fica para os controles (a pílula da aba, os botões dos atalhos); sobre o preto puro o vidro não tinha o que refletir e virava cinza chapado, e sobre a ilha de vidro seria vidro sobre vidro. O vidro e as molas (`Visual.swift`: `Movimento`, `Tipo`, `.cartao`, `.vidroDeControle`) ficam num lugar só. Todo widget responde ao clique: a agenda, a música, o tempo (as próximas horas), o Claude (as sessões) e a box de esportes (os próximos de uma fonte) expandem no lugar pelo `Expandido`; Lembretes e Mac abrem o app ou os Ajustes do Sistema. Um item expandido (`EstadoIlha.expandido`, `expansaoAtual`) entra em `tamanhoAberto`, então o desenho e a área do hover continuam vindo da mesma função.

Para medir: `top -l 7 -s 10 -pid $(pgrep -x Kizami) -stats pid,cpu,idlew,power` e `sample`. Com música e timer ligados: ~0,7% de CPU.

## Testes

O `make teste` junta `Tests/*.swift` com as partes puras das fontes num executável que imprime `ok` ou `FALHA`. As partes puras são:
- geometria, prioridade, validação e linha de comando;
- janelas dos lembretes, leitura da ESPN e do ICS;
- a regra da tela cheia, as decisões da bateria e dos emblemas, a leitura dos atalhos e das skills do Kanji.

O que depende do Mac de verdade é conferido no app instalado, pelo log:
- microfone, câmera, Dock, EventKit;
- a lista de janelas.

```bash
/usr/bin/log show --last 5m --predicate 'subsystem == "io.github.henriquebap.kizami"' --style compact --info
```
