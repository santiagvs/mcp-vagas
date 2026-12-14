# Registro de fontes de vagas

Nenhuma fonte real está habilitada na configuração padrão. Uma API pública sem chave não concede, por si só, permissão para coletar em escala, armazenar ou republicar dados. Revise os termos e a finalidade documentada antes de habilitar um feed ou board específico.

Veja também a [pesquisa de empresas internacionais](fontes-internacionais.md): lote proposto, fontes em revisão e sites para consulta manual.

- **[Greenhouse Job Board API](https://developers.greenhouse.io/job-board.html#jobs)**
  - **Situação e acesso:** VTEX, EBANX, C6 Bank, Inter, Arco Educação e XP Inc. ativos no `ai-job-search`, via `GET` público documentado. QuintoAndar e Wikimedia continuam candidatas. Sem pesquisa global, áreas internas, formulários ou submissão.
  - **Datas, status e limites:** O detalhe pode trazer `first_published`, descrição e prazo. `updated_at` é edição. O board demonstra listagem na hora da consulta; ausência não prova fechamento.
- **[Ashby Job Postings API](https://developers.ashbyhq.com/docs/public-job-posting-api)**
  - **Situação e acesso:** Nubank e Alternative Payments ativos no `ai-job-search`; Canals continua candidata. Somente vagas com `isListed: true`, sem compensação, formulários ou API autenticada.
  - **Datas, status e limites:** `publishedAt` significa última publicação, não primeira. `workplaceType` diferencia remoto de híbrido. A presença no board é evidência de listagem na hora da consulta.
- **[Remotive API pública](https://remotive.com/remote-jobs/api)**
  - **Situação e acesso:** Candidata para descoberta de remotas. Use a API, não scraping do site. Atribua e mantenha o link da Remotive. Não republique em outras plataformas.
  - **Datas, status e limites:** Atraso de 24 h; data e status referem-se ao agregador. A [documentação](https://github.com/remotive-com/remote-jobs-api#request-rate-limiting) recomenda até quatro consultas por dia e informa bloqueio acima de duas por minuto. Use cache; não reconsulte a cada busca.
- **[Gupy](https://candidatos.gupy.io/ia-para-pessoas-candidatas)**
  - **Situação e acesso:** O MCP oficial para candidatos é distinto da [API empresarial](https://developers.gupy.io/docs/fluxo-de-pagina-de-carreiras), que exige token. [Catálogo e busca controlada conferidos; adaptador local testado offline](gupy.md), desligado por padrão e separado dos boards.
  - **Datas, status e limites:** O MCP não autoriza scraping, coleta em massa ou republicação. Sem data verificada, não conta como recente. Disponibilidade no empregador não foi verificada. Não enviar perfil, currículo ou histórico nem usar endpoints internos do portal.
- **[Adzuna](https://developer.adzuna.com/docs/terms_of_service)**
  - **Situação e acesso:** Fora do MVP. Permite busca pessoal, mas exige cadastro e chaves.
  - **Datas, status e limites:** A [busca](https://developer.adzuna.com/docs/search) retorna apenas um trecho da descrição. Não trate data ou status do agregador como prova do empregador.
- **[LinkedIn](https://www.linkedin.com/developers/apps/develop-with-mcp)**
  - **Situação e acesso:** Sem integração. Não confirmamos autorização para pesquisar vagas ou ler o feed. A [Job Posting API](https://learn.microsoft.com/en-us/linkedin/talent/job-postings/api/overview) permite publicação por parceiros autorizados.
  - **Datas, status e limites:** Os [termos](https://www.linkedin.com/legal/user-agreement#dos) restringem scraping e automação não autorizada. Use alertas e busca manual no LinkedIn; para análise no MCP, prefira o anúncio da empresa em uma fonte permitida.
- **[Remotar Jobs](https://remotar.com.br/)**
  - **Situação e acesso:** Sem integração. Os [termos para candidatos](https://remotar.com.br/termos-de-uso) proíbem scripts e crawlers; não encontramos um feed de vagas documentado para terceiros. Use a busca ou newsletter da Remotar, ou peça autorização explícita para um feed.
  - **Datas, status e limites:** A Remotar [agrega vagas de outros portais](https://blog.remotar.com.br/remotar-agora-integra-as-principais-plataformas-de-emprego-e-amplia-sua-oferta-de-vagas-remotas). Não inferir a primeira publicação nem a disponibilidade no empregador a partir da atualização do anúncio no agregador. Não confundir com Remotive.
- **[Indeed](https://br.indeed.com/)**
  - **Situação e acesso:** Sem integração. A [documentação do MCP oficial](https://docs.indeed.com/mcp/) descreve um beta exclusivo para o conector Claude, com login e uma ferramenta capaz de ler o perfil. O [app para ChatGPT](https://support.indeed.com/hc/en-us/articles/43197872743565-About-the-Indeed-App-on-ChatGPT) é outro canal e não autoriza acesso no OpenCode.
  - **Datas, status e limites:** Use a busca manual ou [alertas oficiais](https://support.indeed.com/hc/pt-br/articles/204488890). A [Job Sync API](https://docs.indeed.com/job-sync-api) é para parceiros que gerenciam anúncios, não uma API pública de busca. Não usar scraping nem automatizar login.
- **[Glassdoor](https://www.glassdoor.com.br/)**
  - **Situação e acesso:** Sem integração. A [central de ajuda](https://help.glassdoor.com/s/article/Glassdoor-API?language=en_US) informa que não oferece mais parcerias de API. Não encontramos API ou MCP autorizado para busca no OpenCode; os [termos](https://www.glassdoor.com/about/terms/) proíbem coleta automatizada sem autorização expressa por escrito.
  - **Datas, status e limites:** O [Indeed gerencia as integrações de anúncios](https://help.glassdoor.com/s/article/Job-Integrations?language=en_US) e compartilha vagas com o Glassdoor. Use [alertas oficiais](https://help.glassdoor.com/s/article/Job-Alerts-on-Glassdoor?language=en_US) e pesquisa manual de empresas, salários e entrevistas; confirme a vaga no empregador.

## Antes de ativar uma fonte

Registre os termos consultados, os hosts e boards permitidos, a atribuição, o limite de requisições, a política de retenção e as evidências de publicação e status. Apresente essas informações e a solicitação de teste ao usuário.

Quando houver aprovação, use consultas HTTPS de leitura com cache, limite de corpo e de tempo. Respeite `Retry-After` quando a fonte limitar o acesso; pare diante de uma proibição ou bloqueio. Não amplie os hosts aprovados seguindo links de anúncios ou redirecionamentos. Os sites consultados podem observar IP e horário do acesso mesmo sem receber o perfil.

## Piloto Greenhouse

- **Escopo:** somente `GET https://boards-api.greenhouse.io/v1/boards/vtex/jobs` e os detalhes `/jobs/{id}` de anúncios da lista. O [aviso de recrutamento da VTEX](https://www.vtex.com/documents/en-us/po-priv-005-recruitment-and-selection-privacy-notice-v3-2025-en.pdf) identifica o [board da VTEX](https://job-boards.greenhouse.io/vtex) como oficial. Não seguir os links da resposta nem consultar HTML. A Wellhub fica fora do piloto diante das restrições de coleta dos [seus termos](https://wellhub.com/en-us/terms/).
- **Uso pessoal:** a [documentação da API](https://developers.greenhouse.io/job-board.html#authentication) define os `GET` como públicos e sem autenticação; a [orientação do Greenhouse](https://support.greenhouse.io/hc/en-us/articles/10568627186203-Greenhouse-API-overview) menciona limites de tráfego. Não se presume licença para republicar: os resultados atribuem VTEX e Greenhouse, incluem o link oficial e não devolvem HTML nem o texto integral ao modelo. O guard canônico recebe campos textuais antes da triagem. A descrição limpa, quando disponível, só fica no cache em memória; sem gravação em disco pelo MCP.
- **Orçamento:** uma listagem e até cinco detalhes sequenciais por atualização. Cache em memória por uma hora por processo, sem agendamento nem atualização forçada. TLS verificado, sem redirecionamento, cookies, proxy ou credenciais; conexão de até 2 s, requisição de até 4 s e resposta de até 2 MiB. Aplicam-se as [pausas persistentes do provedor](arquitetura.md#pausas-entre-processos).
- **Limitações:** os detalhes priorizam vagas remotas com evidência geográfica e, como desempate, os registros editados mais recentemente. Só `first_published` verificável entra nos sete dias. Sem detalhe ou data, o resultado é `undated`. `404` no detalhe indica disponibilidade não confirmada; prazo encerrado ou `410` são evidências de encerramento. O piloto não verifica candidaturas anteriores nem tenta confirmar cada vaga do board.
- **Aceitação:** após aprovação explícita, executar uma busca de ponta a ponta e relatar quantas vagas recentes, sem data e bloqueadas foram vistas, inclusive se nenhum resultado corresponder. Não ampliar a lista de boards ou o orçamento para compensar um resultado vazio.

Execute uma vez, com o projeto já compilado e depois de aprovar o acesso:

```sh
guard="$HOME/Dev/ai-job-search/tools/posting_guard.py"
VAGAS_POSTING_GUARD="$guard" \
  python3 -B test/support/stdio_probe.py --live
```

O teste descobre as ferramentas, consulta VTEX uma vez e, se houver resultados, usa `get_job` no cache. Ele imprime contagens, não descrições.

**Execução de 11/12/2026:** a listagem retornou com sucesso. A busca devolveu 0 vagas recentes, 0 sem data e 0 bloqueadas pelo guard; a fonte não entrou em pausa. Não houve vaga no resultado para testar `get_job` com dados reais. Após ativar a VTEX no `~/Dev/ai-job-search/opencode.jsonc`, uma instância isolada do OpenCode registrou as três ferramentas com a rede externa desabilitada, sem repetir a busca.

## Expansão proposta: Greenhouse e Ashby

**Status:** preparada e testada com dados simulados. QuintoAndar, Wikimedia e Canals não foram consultadas pelo MCP nem habilitadas no OpenCode. A VTEX foi mantida no [lote de fintech e Curitiba](#piloto-fintech-e-curitiba).

- **Greenhouse**
  - **Board:** `vtex`
  - **Evidência de origem e escopo:** [Board da VTEX](https://job-boards.greenhouse.io/vtex), já aprovado no piloto anterior.
- **Greenhouse**
  - **Board:** `quintoandar`
  - **Evidência de origem e escopo:** A [página de vagas do Grupo QuintoAndar](https://carreiras.quintoandar.com.br/vagas-abertas/) incorpora este [board](https://job-boards.greenhouse.io/quintoandar). Apenas a API Job Board, sem interação com a plataforma imobiliária ou formulários.
- **Greenhouse**
  - **Board:** `wikimedia`
  - **Evidência de origem e escopo:** A [página de carreiras da Wikimedia Foundation](https://wikimediafoundation.org/jobs/) encaminha para anúncios no [board da fundação](https://job-boards.greenhouse.io/wikimedia). O fato de a vaga ser remota não garante elegibilidade no Brasil.
- **Ashby**
  - **Board:** `canals`
  - **Evidência de origem e escopo:** A [página de carreiras da Canals](https://www.canals.ai/careers) incorpora este [board](https://jobs.ashbyhq.com/canals). Os [termos da Canals](https://www.canals.ai/terms-of-service) tratam da assinatura do produto; não usamos o produto ou login. Limitamos a consulta à API pública documentada, sem republicação.

- **Hosts e orçamento:** três `GET` de listagem em `boards-api.greenhouse.io/v1/boards/{board}/jobs`, até cinco detalhes **no total** em `/jobs/{id}` e um `GET` em `api.ashbyhq.com/posting-api/job-board/canals`. **Até nove requisições por atualização**, sem retentativa automática. O Greenhouse divide os detalhes entre boards com candidatos. A atualização usa até 23 s para iniciar trabalho, mais até 1 s para coleta, antes do limite do transporte MCP. A cota é do MCP, não um limite publicado pelos provedores.
- **Pausas e retenção:** cache de vagas em memória por uma hora por provedor; o [estado de pausa](arquitetura.md#pausas-entre-processos) persiste entre processos. `429` interrompe apenas o provedor que limitou o acesso e espera pelo menos uma hora ou o `Retry-After`, se maior; quando ausente ou inválido, espera 24 h. `401`/`403` bloqueiam novas consultas ao provedor até revisão, não até o fim do processo. Continuam valendo os limites de HTTPS do piloto e a proibição de seguir links e redirecionamentos. Sem gravação de anúncios em disco, perfil, histórico ou credenciais na consulta.
- **Filtros e diagnóstico:** os sete dias usam `first_published` (Greenhouse) ou `publishedAt` (última publicação no Ashby), com o tipo de evidência explícito. Sem data verificável, a vaga aparece separadamente. Os diagnósticos mostram alcance da leitura, registros fora do escopo, exclusões na triagem, vagas bloqueadas pelo guard e limites atingidos. Uma contagem vazia não prova que uma empresa esteja sem vagas.
- **Teste após aprovação:** uma busca via `stdio`, conferindo status e contagens de cada board e exercitando `get_job` no cache de cada provedor com resultado. Se um board falhar, não insista nem o habilite silenciosamente. Depois do teste, altere apenas a entrada local de `vagas` no `ai-job-search`.

Com o projeto compilado, execute **após aprovação**:

```sh
guard="$HOME/Dev/ai-job-search/tools/posting_guard.py"
VAGAS_POSTING_GUARD="$guard" \
  python3 -B test/support/stdio_probe.py --expanded
```

**Fora desta rodada:** Remotive fica como próxima candidata a agregador, com cache que respeite a recomendação diária também entre reinícios do MCP. O Jusbrasil tem board oficial, mas seus [termos da plataforma](https://suporte.jusbrasil.com.br/hc/pt-br/articles/360041534072) restringem automação; fica fora até esclarecer o escopo para o board. Remotar Jobs, Indeed, Glassdoor e LinkedIn continuam sem integração.

## Piloto: fintech e Curitiba

Este é o lote ativo no `ai-job-search`. Não se soma automaticamente ao lote anterior nem altera o modo simulado padrão.

- **Greenhouse**
  - **Board:** `ebanx`
  - **Evidência e interesse:** A [página de carreiras do EBANX](https://www.ebanx.com/pt-br/carreiras/) aponta para seu [board oficial](https://job-boards.greenhouse.io/ebanx). Fintech de pagamentos com engenharia em Curitiba. Seus termos do serviço de pagamentos não são a base de acesso ao board.
- **Greenhouse**
  - **Board:** `c6bank`
  - **Evidência e interesse:** O [C6 Bank indica o próprio board](https://www.c6bank.com.br/blog/trabalhar-no-c6-bank-vagas-disponiveis). O `departments[]` do [link filtrado](https://job-boards.greenhouse.io/c6bank?departments%5B%5D=4001277005) pertence à interface web; a API será consultada sem esse parâmetro e a triagem será local. Não pressupor que vagas em São Paulo sejam remotas.
- **Greenhouse**
  - **Board:** `inter`
  - **Evidência e interesse:** O [portal de carreiras do Inter](https://carreiras.inter.co/carreiras/) usa Greenhouse; o [board](https://job-boards.greenhouse.io/inter) já publicou engenharia de software com Curitiba como opção.
- **Greenhouse**
  - **Board:** `arcoeducacao`
  - **Evidência e interesse:** A [Arco Educação](https://arcoeducacao.com.br/carreiras) incorpora o [board](https://job-boards.greenhouse.io/arcoeducacao). A Arcotech já anunciou engenharia remota e menciona escritório em Curitiba; conferir a modalidade por vaga.
- **Greenhouse**
  - **Board:** `xpinc`
  - **Evidência e interesse:** O [portal de oportunidades da XP Inc.](https://www.xpinc.com/oportunidades/) encaminha para o [board](https://job-boards.greenhouse.io/xpinc), que já publicou posições de engenharia .NET. Manter a triagem de localização.
- **Greenhouse**
  - **Board:** `vtex`
  - **Evidência e interesse:** [Board da VTEX](https://job-boards.greenhouse.io/vtex), mantido como referência do primeiro piloto.
- **Ashby**
  - **Board:** `nubank`
  - **Evidência e interesse:** O [portal atual do Nu](https://nu.com/pt/careers) aponta para o [board do Ashby](https://jobs.ashbyhq.com/nubank). Usar apenas esse board, sem duplicar o conteúdo do Greenhouse; distinguir vagas híbridas de remotas.
- **Ashby**
  - **Board:** `alternativepayments`
  - **Evidência e interesse:** O [portal de carreiras da Alternative Payments](https://www.alternativepayments.io/careers) incorpora o [board](https://jobs.ashbyhq.com/alternativepayments), com exemplos de engenharia remota no Brasil. Revisados os [termos do site](https://www.alternativepayments.io/terms-of-use); uso proposto apenas via API Job Postings, sem coleta do HTML nem republicação.

**Orçamento do lote:** oito listagens (seis Greenhouse e duas Ashby), mais até cinco detalhes no Greenhouse: **13 requisições `GET` no máximo** por atualização, para os mesmos dois hosts e com os limites, cache e pausas descritos acima. O Greenhouse pode redistribuir a cota local de 90 registros dos boards menores para os maiores (até 180 por board, sem aumentar a cota total). O Ashby mantém 90 por board. Ambos retêm até 30 candidatos por board e explicitam limites de tempo, leitura e detalhe. A janela padrão continua em sete dias, com opção de 14 ou 30 sobre o mesmo cache. Para Curitiba, sinalizar explicitamente híbrido, presencial ou modalidade não confirmada, em vez de presumir remoto.

Após aprovação, execute a prova via `stdio` com o projeto compilado:

```sh
guard="$HOME/Dev/ai-job-search/tools/posting_guard.py"
VAGAS_POSTING_GUARD="$guard" \
  python3 -B test/support/stdio_probe.py --targeted
```

**Execução de 11/12/2026:** as oito listagens responderam (`listed`), e o Greenhouse consultou cinco detalhes; 13 requisições ao todo. Foram selecionados 210 de 553 registros recebidos para triagem inicial. Sete vagas com data verificável estavam fora da janela; saíram **0 recentes, 3 sem data verificável** (todas da VTEX), nenhuma com Curitiba na localização e nenhum bloqueio do guard. A consulta foi parcial nos boards maiores e nos detalhes, portanto não prova ausência de vagas relevantes. `get_job` funcionou para uma vaga real da VTEX; não pôde ser exercitado com uma vaga do Ashby, pois nenhuma ficou visível. Após ativar os oito boards no `~/Dev/ai-job-search/opencode.jsonc`, o OpenCode isolado conectou e registrou as três ferramentas com rede externa desligada, sem uma segunda busca.

## Lote candidato: Brasil

**Proposta de troca para o teste, não para o lote ativo:** `vtex` → `trinks`; `c6bank` → `stone`. No piloto registrado acima, a VTEX só trouxe resultados sem data e não acrescentou evidência de Curitiba. A Trinks testa aderência mais específica a C#/.NET, React e produto próprio. O C6 continua interessante para fintech, mas há mais incerteza geográfica nas vagas de São Paulo; a Stone tem exemplos explícitos de pleno e remoto no Brasil. Nenhuma troca é remoção permanente, nem a cobertura parcial anterior estabelece que VTEX ou C6 não tenham vagas aderentes. Mantêm-se EBANX (engenharia em Curitiba), Inter (Curitiba), Arco (engenharia remota e presença em Curitiba), XP (engenharia .NET), Nu e Alternative Payments.

- **Stone**
  - **Portal, fonte e evidência:** [Jornada Stone](https://jornada.stone.com.br/vagas-abertas); Greenhouse [`stone`](https://job-boards.greenhouse.io/stone), identificado como “Stone - Linkedin”, de divulgação. Os exemplos do Jornada de [C# pleno](https://jornada.stone.com.br/times/tecnologia/oportunidades/8042144003) e [Go pleno com manutenção/migração de Elixir](https://jornada.stone.com.br/times/tecnologia/oportunidades/8221072003) indicam home office no Brasil. Elixir é parte da migração, não evidência de Phoenix ou de stack principal.
  - **Termos e pendências:** A [política do Jornada](https://jornada.stone.com.br/politica-de-privacidade) é de privacidade, não licença de coleta. O teste usa apenas o `GET` público do Greenhouse no board hospedado. A página desse board não exibia os dois IDs de exemplo na revisão: não foi confirmado que o slug cubra todo o portal ou essas vagas.
- **Trinks**
  - **Portal, fonte e evidência:** [Board de carreiras da Trinks](https://job-boards.greenhouse.io/trinks), Greenhouse `trinks`. O [exemplo pleno](https://job-boards.greenhouse.io/trinks/jobs/5578220003) menciona produto próprio, C#/.NET e React como uma das opções. O corpo diz 100% home office, mas o cabeçalho diz Rio de Janeiro: fica em verificação, sem assumir elegibilidade a partir de Curitiba.
  - **Termos e pendências:** Os [termos da plataforma Trinks](https://negocios.trinks.com/termos-de-uso/) restringem scripts e scraping. O [aviso a candidatos](https://sistema.trinks.com/lgpd-candidatos) cita Greenhouse e trata de dados de candidatura, não autoriza coleta. Não presumir que a restrição não se aplique ao board hospedado: **fora da allowlist e do teste real** até esclarecer o escopo ou obter permissão explícita. Por ora, só pesquisa manual e fixture.

Para os dois, presença na Job Board API indica listagem no instante da consulta, não garantia de vaga aberta no futuro. Confirme pelo ID dentro do board, detalhe oficial quando a cota permitir, e `first_published` interpretável. `updated_at`, data do índice e data da coleta não são publicação. Falha, ausência e falta de detalhe não significam encerramento. A [API pública](https://developers.greenhouse.io/job-board.html#jobs) não autoriza scraping do portal, cópia para disco nem republicação.

**Primeira execução:** autorizada e feita uma vez pelo usuário. O transporte anterior devolveu `-32603` (`Request execution timed out`) antes das contagens. Não há evidência sobre vagas, GETs, `429` ou pausa daquela execução. Não houve retentativa naquele teste. A correção foi validada offline e não reconstrói esses dados.

**Execução posterior, autorizada separadamente:** sete tentativas de listagem, seis respostas e timeout do Nubank, sem detalhe Greenhouse nem `429` reportado. A busca devolveu 1 sem data, 2 ambiciosas e 17 para verificar localização; nenhuma na lista principal de recentes. A Stone devolveu 189 registros, mas a varredura não chegou a esse board. Sem evidência para trocar fontes. O escalonamento de leitura e a reserva de tempo para detalhes foram ajustados depois, só com dados simulados.

**Escopo de uma futura execução, mediante nova aprovação e confirmação das condições de acesso:** `--candidate-brazil` em um subprocesso isolado, com **sete listagens** e até **cinco detalhes**, **12 GETs no máximo**:

- `boards-api.greenhouse.io/v1/boards/{board}/jobs` para `ebanx,inter,arcoeducacao,xpinc,stone`; detalhes apenas no mesmo caminho seguido de `/{id}`, para IDs recebidos.
- `api.ashbyhq.com/posting-api/job-board/{board}` para `nubank,alternativepayments`.
- Sem Trinks, sem repor a oitava posição com outro board, sem credenciais, dados privados, redirecionamentos ou retentativa. Cache, guard e pausas existentes. Se Trinks for liberada, o plano de oito listagens (13 GETs ao todo) requer nova revisão e aprovação; não ampliar esta execução.

### Como comparar os lotes

Conte **vagas únicas, recentes, de contratação direta em produto e com geografia verificada** na mesma janela, não registros recebidos. Use identidade/link oficiais; mantenha possíveis duplicatas em revisão. No grupo principal, priorize pleno em C#/.NET, React/TypeScript, Elixir/Phoenix, integrações e engenharia de produto. O setor é preferência, não filtro: inclua também SaaS B2B, e-commerce, proptech, saúde, educação, telecom, logística e ferramentas para desenvolvedores. Na revisão, contratação direta, aderência técnica e modalidade vêm antes do setor. Para além de híbrido/presencial em Curitiba, exija remoto integral com evidência de contratação a partir do Brasil, sem frequência obrigatória em outro escritório. `LATAM`, `global`, `remote-first` e sinais conflitantes vão para verificação quando o anúncio não resolve a modalidade ou a geografia.

Separe **empresa para acompanhar** (sem vaga comprovada), **vaga aberta e aderente** (presença oficial, escopo, vínculo e localização compatíveis) e **vaga ambiciosa** (Founding, sênior ou acima do nível alvo). Consultoria/alocação e vínculo/geografia não confirmados não entram na lista principal. Registre `undated` à parte, mesmo com boa aderência. A prova agrega evidência geográfica preliminar das vagas visíveis, não comprova contratação, senioridade ou localização contratual; a revisão de aderência é manual/local, sem enviar dados privados ao MCP. Anote `truncated`, cobertura parcial por board, lista vazia, indisponibilidade e pausas separadamente antes de comparar; zero resultados numa leitura parcial não prova zero vagas.

### Rodízio de produto próprio (não ativado)

- **Grupo QuintoAndar — proptech**: [Portal de carreiras](https://carreiras.quintoandar.com.br/vagas-abertas/) aponta para Greenhouse `quintoandar`, já na allowlist. Um [exemplo sênior de engenharia](https://job-boards.greenhouse.io/quintoandar/jobs/4471377009) descreve morar em qualquer lugar do Brasil e ida opcional ao escritório; esse exemplo é ambicioso, não vaga pleno confirmada. O portal também publica vagas de outros países. O [aviso a candidatos](https://carreiras.quintoandar.com.br/aviso-de-privacidade-para-pessoas-candidatas/) trata de candidatura, e os [termos da plataforma, ligados pelo portal](https://www.quintoandar.com.br/termos/) restringem scraping e cópia. **Primeira opção de rodízio se for esclarecido o uso da API hospedada:** trocar `nubank` por `quintoandar` para comparar fintech e proptech, sem ocupar slot novo. Não consultar HTML por automação nem mudar os lotes já documentados.
- **RD Station — SaaS B2B**: A [página em inglês](https://www.rdstation.com/en/trabalhe-conosco/) aponta para Greenhouse [`rdstation`](https://job-boards.greenhouse.io/rdstation), mas o [portal brasileiro atual](https://www.rdstation.com/trabalhe-conosco/) direciona o recrutamento para a TOTVS. O rótulo remoto Brasil em uma vaga não técnica no board é evidência sobre aquele anúncio, não de engenharia elegível nem de cobertura do feed. A [central legal](https://www.rdstation.com/legal-e-privacidade/) não resolve essa divergência nem autoriza coleta do portal. **Acompanhar manualmente**; considerar o mesmo slot de rodízio só depois de confirmar que `rdstation` representa as vagas públicas de engenharia ativas. Fora da allowlist.
- **Salvy — telecom B2B**: **Trilha manual de Curitiba**, sem board automatizado. O [portal da Salvy](https://salvy.com.br/carreiras) aponta para um [exemplo sênior de engenharia de produto](https://salvy.com.br/carreiras/senior-product-engineer): híbrido em Curitiba e região, uma ida ao escritório por semana, com 5+ anos. Boa referência **ambiciosa**, não vaga pleno nem evidência de que aceita candidaturas agora. Confirmar direto no portal antes de agir. Os termos de linhas corporativas se referem ao produto, não à automação de carreiras.

Para qualquer rodízio aprovado no Greenhouse, verificar presença pelo ID no `GET` público documentado e usar somente `first_published` para a primeira publicação. Não inferir datas pelo índice, nem coletar HTML ou enviar candidatura. Um rodízio futuro substitui um board, usa os mesmos hosts, cache e guard e não ultrapassa oito listagens + cinco detalhes. Nenhuma aprovação de execução anterior vale automaticamente para um rodízio.

### Outras empresas para acompanhar

- **Curitiba, portais manuais:** [Olist](https://www.olist.com/carreiras/) e [Contabilizei](https://carreira.inhire.com.br/carreiras/contabilizei) usam InHire; [MadeiraMadeira](https://careers-madeiramadeira.icims.com/jobs/search) usa iCIMS; [Grupo Boticário](https://www.grupoboticario.com.br/carreiras/) e [Junto Seguros](https://juntoseguros.gupy.io/) usam Gupy; [Pipefy](https://www.pipefy.com/pt-br/carreiras) usa seu portal próprio. Não usamos endpoints internos desses portais.
- **Outras APIs para avaliar:** [Bosch](https://jobs.smartrecruiters.com/BoschGroup) no SmartRecruiters e [Mashgin](https://jobs.lever.co/mashgin) no Lever publicam posições de software; Mashgin já anunciou contrato remoto especificamente para Curitiba. Ainda não fazem parte do MCP.
- **Fintechs pendentes:** [Clara](https://www.clara.com/pt-br/legal/termos-de-uso) e [Tilt](https://tilt.com/terms) têm cláusulas de coleta restritivas; ficam fora até esclarecer o escopo para os boards hospedados nos provedores.
