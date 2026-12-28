# Forever Tiers

No ar em **https://forevertiers.github.io**.

Tier list de specs e pré-BiS do **World of Warcraft: Forever**, em português e inglês.
Site estático (HTML, CSS e JS puros), pronto para o GitHub Pages.

## Estrutura

```
index.html            página única (rotas por hash: #/ e #/spec/<id>)
assets/css/style.css  design system
assets/js/specs.js    classes, specs, tiers e textos "por que esse tier" (PT/EN)
assets/js/i18n.js     textos da interface (PT/EN)
assets/js/app.js      renderização, filtros, efeitos 3D, tooltips
data/bis.json         pré-BiS por spec (slot → itens com rank e fonte)
data/items.json       nome (EN/PT), qualidade e ícone de cada item
```

## Fontes dos dados

- **Tier lists:** calculadas dos números. Cada spec tem uma nota de 0 a 100, a média entre os logs de raide (Warcraft Logs)
  e a simulação (WoWSims), cada um em % do primeiro da mesma função; S ≥ 95, A ≥ 85, B ≥ 75, C ≥ 65, D abaixo
  (`rateSpecs` em `assets/js/app.js`). O tier das tier lists PvE do Wowhead aparece só como opinião na página da spec.
- **Pré-BiS:** guias de BiS da Fase 1 do Wowhead, um por spec.
- **Itens e tooltips:** banco de dados do Forever no Wowhead (`dataEnv=classicplus`), extraído do cliente oficial.
  Os links apontam para `wowhead.com/forever/item=ID`; o script `tooltips.js` do Wowhead mostra o tooltip.

A Blizzard não publica tier list nem BiS. Ela tem uma API oficial de itens (Battle.net Game Data API),
mas exige chave OAuth secreta, então não dá para usar direto num site estático.

## Idioma

O idioma é detectado pelo navegador (`pt*` → português, qualquer outro → inglês).
O botão PT/EN troca o idioma e guarda a escolha no `localStorage`.

## Rodar localmente

```
python -m http.server 5173
```

Depois abra http://localhost:5173. Abrir o `index.html` direto pelo arquivo não funciona,
porque o navegador bloqueia o `fetch` dos JSON.

## Publicar no GitHub Pages

1. Crie um repositório no GitHub e envie o conteúdo desta pasta para a branch `main`.
2. No repositório: **Settings → Pages → Source: GitHub Actions**. O workflow `Deploy site` publica a cada push e depois de cada atualização dos números.
3. O site sai em `https://<seu-usuário>.github.io/<repositório>/`. Este repositório se chama `forevertiers.github.io` dentro da organização `forevertiers`, então o site fica na raiz: https://forevertiers.github.io.

O arquivo `.nojekyll` faz o GitHub servir os arquivos como estão.

## Atualizar tiers e BiS

- Tier de uma spec: sai sozinho dos logs e do sim. O campo `tier` em `assets/js/specs.js` guarda o tier do Wowhead,
  mostrado como opinião e usado só para uma spec sem logs nem sim.
- Pré-BiS: `python tools/bis/build_bis.py SPEC [SPEC ...]` lê de novo o guia de BiS do Wowhead de cada spec e atualiza
  `data/bis.json` (os 5 primeiros itens de cada slot, com rank e fonte), os itens novos em `data/items.json` e a data em
  `tools/guides/synced.json`. Use `--check` antes para ver o que muda. Um item que já estava mantém a fonte salva.
  Nomes de facção não vêm do Wowhead por script: se o script pedir, adicione em `tools/bis/names.json`.
- Talentos: `python tools/talents/refresh.py [classe/spec ...]` lê os guias "Talent Builds" do Wowhead para
  `tools/talents/wowhead_raw.txt`; depois rode `tools/talents/build_guides.py AAAA-MM-DD`. O push dispara a Action
  de sims de novo, porque os sims usam esses talentos (confira os índices `wh` em `tools/sims/builds.py`).
- Logs de raide: `python tools/logs/refresh.py` lê a API oficial do Warcraft Logs (forever.warcraftlogs.com) e grava
  `data/logs.json`: para cada chefe das raides do site e cada spec, a mediana dos 100 melhores logs (DPS; HPS para
  healers). A página da spec mostra a média dos chefes com pelo menos 10 logs. O robô `update-logs.yml` roda a cada 2 horas (a API limita quantos rankings cada rodada lê, então ele lê os chefes mais antigos primeiro) e
  precisa de uma chave grátis da API: crie em https://www.warcraftlogs.com/api/clients ("Create Client", redirect
  `https://forevertiers.github.io`, sem marcar "public client") e salve o id e o segredo como secrets do repositório
  `WCL_CLIENT_ID` e `WCL_CLIENT_SECRET`. Sem a chave, o robô não faz nada e o site não mostra o bloco de logs.
- Loot de raide: `python tools/raids/build_raids.py [--check]` lê os guias de loot das raides do Wowhead (lista `RAIDS` no
  script) e gera `data/raids.json`, com os itens que cada spec pode usar: tipo de armadura e arma da classe, e ao menos um
  atributo que a spec aproveita (`PROFILES`/`SPECS` no script). Não é ranking: é o que a aba "Loot de raide" mostra
  enquanto o Wowhead não publica BiS de raide. O robô diário relê esses guias quando eles mudam.

## Prioridade de atributos

Vem dos guias "Stat Priority" do Wowhead Forever
(`/forever/guide/classes/<classe>/<spec>/stat-priority-pve-<dps|tank|healer>`).

1. `python tools/stats/refresh.py [SPEC ...]` lê as listas do guia, em inglês como o Wowhead escreve, para
   `tools/stats/wowhead_stats.json` (`speculative: true` quando o guia diz que a lista ainda é especulativa).
2. Rode `python tools/stats/build_stats.py AAAA-MM-DD`. Ele traduz para português e gera `data/stats.json`.
   Se aparecer uma frase nova que ele não sabe traduzir, o script para e mostra qual é: adicione-a à lista `PT` do script.

A prioridade aparece embaixo da árvore de talentos, em uma linha, e acompanha a build escolhida.
Nos tanques com listas defensiva/equilibrada/ofensiva, `BY_BUILD` no script diz qual lista vai com cada build do guia de talentos.

## Encantamentos e consumíveis

Vêm dos guias "Enchants & Consumables" do Wowhead Forever
(`/forever/guide/classes/<classe>/<spec>/enchants-consumables-pve-<dps|tank|healer>`), só as tabelas de nível 60.

1. `python tools/enchants/refresh.py [SPEC ...]` lê as tabelas do guia ([tools/enchants/parse.py](tools/enchants/parse.py))
   para `tools/enchants/wowhead_enchants.json`: para cada spec, linhas `[grupo, rótulo, melhores, alternativas]`,
   com os itens/feitiços como `["i"|"s", id]`.
2. Rode `python tools/enchants/build_enchants.py AAAA-MM-DD`. Ele traduz os rótulos, busca nomes (EN e PT) e ícones nos
   tooltips do Wowhead (salvos em `data/spells.json`) e gera `data/enchants.json`. Se aparecer um rótulo novo sem tradução,
   o script para e mostra qual é: adicione-o ao dicionário `PT`.

Nos tanques, os encantamentos "Defensivo"/"Ofensivo" seguem a build escolhida nos talentos, igual à prioridade de atributos.

## Aviso de guias atualizados

Uma vez por dia, a Action [check-guides.yml](.github/workflows/check-guides.yml) roda
[tools/guides/check.py](tools/guides/check.py). Ele compara a data de edição (`dateModified`) de cada guia do Wowhead
que o site usa com a data em que copiamos os dados:

- prioridade de atributos, encantamentos e talentos: o campo `updated` de cada spec em `data/*.json`;
- pré-BiS: [tools/guides/synced.json](tools/guides/synced.json), gravado por `tools/bis/build_bis.py`;
- tier lists: `tier` no mesmo arquivo (atualize à mão depois de revisar as tier lists).

Se algum guia mudou, [tools/guides/update.py](tools/guides/update.py) relê os guias editados com os scripts de cada
seção (atributos, encantamentos, talentos, pré-BiS) e a Action publica os dados novos direto no `main`, sem ninguém
precisar aprovar. Ela dispara a publicação do site e, se os talentos mudaram, os sims de novo. O commit
"Guides: re-read the Wowhead guides…" lista o que mudou.

Antes de publicar, o script confere que nenhuma spec perdeu mais da metade dos dados (um guia que mudou de formato pode
render quase nada). Se perdeu, ou se o script falhou, aquela seção volta ao que era e vai para a issue
"Guias do Wowhead atualizados", junto com as tier lists (mudar uma spec de tier é decisão sua). A issue só existe quando
há algo para você fazer, e fecha sozinha quando tudo volta a ficar em dia.

Todos os scripts que leem o Wowhead usam [tools/guides/wowhead.py](tools/guides/wowhead.py). Para testar sem rede, aponte
`WOWHEAD_CACHE` para uma pasta com as páginas salvas (veja o próprio arquivo).

## Números (DPS, HPS, dano recebido)

Os números vêm do [WoWSims Forever](https://github.com/wowsims/forever) (licença MIT), o simulador open source da comunidade.
O script [tools/sims/run.py](tools/sims/run.py) roda cada build de [tools/sims/builds.py](tools/sims/builds.py) no mesmo
cenário de raide (buffs de raide completos, os mesmos para todas as specs; 1 alvo nível 63; 3 min; 25.000 lutas) e grava
`data/sims.json`. Os nomes e ícones das habilidades vêm dos tooltips do Wowhead e ficam em `data/spells.json`.

- DPS: dano por segundo.
- Healers: cura por segundo somando escudos (absorção). Hoje o simulador só tem rotação de cura para o Priest (em teste).
- Tanques: dano recebido por segundo (menos é melhor), mais ameaça, autocura e chance de morrer.
- Builds experimentais (`exp`) aparecem na linha EXP da tier list.

Todas as builds são comparadas com equipamento pré-raide. Quando o preset do WoWSims passa a usar equipamento de raide, o
campo `pre` em `tools/sims/builds.py` aponta para o conjunto pré-raide da spec; `run.py` recusa uma build com mais de 2 itens
de raide (ela mantém os últimos números e o robô avisa). Uma build que o WoWSims remove falha sozinha, sem derrubar as outras.

### PvP (consenso)

Ninguém mede PvP com números no Forever: o simulador e o Warcraft Logs só cobrem PvE, e não há arena. O modo **PvP**
da tier list junta as tier lists de PvP de sites de fãs em `data/pvp.json` (a letra de cada site, a data e a fonte) e
mostra a média (S = 4, A = 3, B = 2, C = 1, D/F = 0). Cortes: S ≥ 3,3, A ≥ 2,75, B ≥ 2, C ≥ 1,4. "Divergente" marca as
specs em que um site está 3 letras ou mais longe de outro. Specs com menos de 3 fontes ficam sem média.
A atualização é manual: quando um site mudar a lista, troque a letra e a data em `data/pvp.json`.

### Talentos

[tools/sims/talents.py](tools/sims/talents.py) monta `data/talents.json` com as árvores do Forever (posição, pontos
máximos e pré-requisitos, dos arquivos de árvore do WoWSims) e o nome PT/EN e ícone de cada talento (tooltips do
Wowhead).

A página de cada spec mostra as builds dos guias de talentos do Wowhead para o Forever, com um seletor **PvE / PvP**
(no PvE, separadas em raide e masmorra). Os números são simulados com os talentos dessas builds de PvE: cada build em
[tools/sims/builds.py](tools/sims/builds.py) aponta para a build do guia correspondente (`wh`), e a página marca essa
build com um frasco. Uma build sem correspondente no guia (o Caçador Sobrevivência à distância) mantém os talentos do
preset do WoWSims e aparece à parte, como "Simulador".

As builds do Wowhead ficam em `data/talent-builds.json`, gerado por
[tools/talents/build_guides.py](tools/talents/build_guides.py) a partir de `tools/talents/wowhead_raw.txt`. O Wowhead
bloqueia leitura automática, então a atualização é manual: abra a página `talent-builds-pve-<função>` de cada spec num
navegador e copie o código de cada build **já convertido** (o link `talent-calc/<classe>/vgakgd…` que a página mostra,
não o `[talent=…]` do texto, que pode estar num formato antigo com outra ordem de talentos). Cada linha do arquivo é
`página|título|aba|código|data`. O script confere cada código contra as árvores e recusa os que não fecham.

### Atualização automática

O workflow [.github/workflows/update-sims.yml](.github/workflows/update-sims.yml) checa a cada 6 horas se saiu versão nova
do simulador (ele lança versão a cada patch e hotfix). Se saiu, roda todas as builds, atualiza as árvores de talentos, faz commit de `data/sims.json` e `data/talents.json` e o
GitHub Pages publica o site de novo. Para rodar na hora: aba **Actions** → **Update sim numbers** → **Run workflow**.
Se alguma build falhar (por exemplo, o simulador renomeou um preset), ela mantém o número anterior marcado como `stale`
e o workflow fica vermelho para avisar.

Rodar localmente (com o `wowsimcli` baixado dos releases e a pasta `ui/specs` da mesma versão):

```
python tools/sims/run.py --cli caminho/wowsimcli --specs caminho/wowsims/ui/specs --version v1.0.36
```

## Equipamento e consumíveis pelo simulador

`tools/sims/gear.py` escolhe, com o WoWSims Forever, o melhor equipamento de cada build (inclusive as variações de spec)
e grava `data/gear.json`. A página da spec mostra isso na seção "Melhor equipamento e consumíveis", com abas:

- **Pré-BiS**: o melhor conjunto pronto do WoWSims sem item de raide, melhorado slot a slot com os itens do pré-BiS do
  Wowhead e com todos os itens do banco do WoWSims que a classe pode usar (`tools/sims/itemdb.py`: raros ou melhores,
  nível de item 45+, com fonte conhecida). Todos passam por uma simulação rápida; os 8 melhores de cada slot vão para a
  simulação completa. O que cai em raide nunca entra aqui.
- **Uma aba por raide**: partindo do pré-BiS, cada item daquela raide que a spec pode usar (`data/raids.json`) é simulado;
  ficam os melhores de cada slot, e embaixo aparecem outras peças da raide que também melhoram, com o ganho.
- **BiS**: o melhor possível, partindo do melhor conjunto de raide do WoWSims e testando os itens de todas as raides.
- **Alternativas** (no addon): em cada aba, até 6 itens por slot, do melhor para o pior, com quanto se perde usando cada
  um. Se um deles superar o recomendado, passa a ser o recomendado e o slot é testado de novo. Entram também peças
  pré-raide nas abas de raide; no máximo 2 de patente de PvP por slot. `data/item-src.json` diz de onde vem cada item e o
  equivalente da outra facção, que o addon troca sozinho.
- **Consumíveis**: frasco, elixires, comida, poções, óleos/venenos e explosivos que o WoWSims usa para a build.

Todos os testes de uma build usam a mesma semente aleatória, então a diferença entre dois itens vem só do item. Cada
troca mantém o encantamento do slot; tanques são medidos pelo dano recebido (menor é melhor).

O robô `.github/workflows/update-gear.yml` roda depois de cada atualização dos números e uma vez por dia, mas só simula
quando a versão do WoWSims ou uma das entradas (loot das raides, pré-BiS, builds, o script) mudou. Ele divide as builds
em 13 partes que rodam ao mesmo tempo e junta tudo no fim. Para rodar à mão:

```
python tools/sims/gear.py --web CAMINHO/wowsimforever --cli CAMINHO/wowsimcli --specs CAMINHO/wowsims/ui/specs --version v1.0.83 --only warrior-fury
```

`--web` é o app local do WoWSims (vem em cada versão, ao lado do `wowsimcli`): dá os mesmos números, várias vezes mais
rápido, e precisa de `pip install grpcio-tools`. Sem ele, tudo roda pelo `wowsimcli`.

## Addon do jogo (Forever Tiers)

`addon/ForeverTiers/` é um addon para o WoW Forever (Interface 16001, API do WoW atual) que mostra dentro do jogo o mesmo
equipamento da seção "Melhor equipamento e consumíveis":

- `/ftiers` (ou o ícone na lista de addons) abre uma janela com a build escolhida (todas as builds e variações, de todas as
  classes) e as abas Pré-BiS, uma por raide, BiS e Consumíveis. Cada slot mostra o item, de onde vem (chefe e raide,
  missão, profissão, reputação), se já está equipado ou na bolsa, e o ganho no simulador; o tooltip da linha lista outras
  peças que também melhoram. Shift+clique põe o link do item no chat.
- Botão no minimapa com o ícone do site (`addon/ForeverTiers/icon.tga`, feito do logo por `tools/addon/make_icon.py`,
  sem o fundo preto): clique abre a janela, botão direito troca a build, arrastar move o botão; `/ftiers minimap` esconde
  ou mostra.
- O tooltip de qualquer item diz para que ele serve na build escolhida (pré-BiS, melhor em tal raide, +X DPS em tal raide,
  BiS, consumível).

O botão **Status** abre ao lado da janela a ficha do personagem com o set da aba (pré-BiS, cada raide, BiS), sem buffs e em
raide. Os números são os do próprio WoWSims (`tools/sims/stats.py` -> `data/gear-stats.json`, robô `update-stats.yml`, que
roda depois do robô de equipamento). Um set que mudou e ainda não foi recalculado aparece sem status, nunca com os antigos.

`tools/addon/build_addon.py` gera `Data.lua` a partir de `data/gear.json`, `data/raids.json` e `data/bis.json` e monta
`ForeverTiers.zip`. O deploy do site roda o gerador e o teste `tools/addon/test_addon.py` (o addon roda em Lua 5.1 contra
uma imitação da API do jogo, passando por todas as builds, abas, menus e tooltips) e publica o zip em
https://forevertiers.github.io/ForeverTiers.zip, sempre com os números do site. Se o teste falhar, o zip não é publicado,
mas o site sai normalmente. O teste não substitui abrir o jogo: ele prova que o código roda, não que a janela fica bonita.

Itens que as listas de pré-BiS do Wowhead dizem cair de um chefe de raide, mas que o guia de loot da raide não lista
(recompensas de missão da cabeça do chefe, fichas), contam como itens daquela raide no simulador e no addon.

Na página de uma spec que o WoWSims não simula, o site mostra a lista de pré-BiS e loot de raide do Wowhead; nas outras,
só o equipamento do simulador.

Clicar num item aponta o caminho até ele e abre o painel lateral com as alternativas do slot (`alts` em `data/gear.json`:
quanto se ganha ou perde trocando só aquele item). O caminho (`Route.lua`) usa o guia do addon Polestar quando ele está
instalado; sem ele, ou se ele não conhece o item, marca o NPC ou a entrada da raide (seta do Polestar ou do TomTom, ou o
marcador do mapa). Botão direito só abre os detalhes. O nível mostrado é o maior entre o de equipar e o que libera a missão;
este último só o Polestar sabe, sem ele aparece o nível da própria missão. As posições dos NPCs e os níveis das missões vêm
dos tooltips do Wowhead (`tools/addon/item_info.py` -> `data/item-info.json`); as entradas de raide estão em `DOORS`, em
`build_addon.py`.

## Specs sem simulação

Resto Druid, Resto Shaman e Holy Paladin aparecem como "sem sim", porque no WoWSims Forever elas são só planejador de
equipamento, sem nenhuma cura implementada. O Shaman Tank não existe no simulador. A cada versão nova do WoWSims, a Action
de sims roda [tools/sims/watch.py](tools/sims/watch.py) e abre uma issue ("WoWSims agora simula …" ou "WoWSims tem uma
spec nova: …") quando uma delas passar a ser simulada. Aí é só adicionar a build em `tools/sims/builds.py`.

## Copyright

© 2026 Forever Tiers. Todos os direitos reservados: veja [LICENSE](LICENSE). World of Warcraft, WoW Forever, logos, ícones
e nomes de itens são © Blizzard Entertainment. Este é um site de fãs, sem vínculo com a Blizzard.
