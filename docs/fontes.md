# Registro de fontes de vagas

Nenhuma fonte real está habilitada na configuração padrão. Uma API pública sem chave não concede, por si só, permissão para coletar em escala, armazenar ou republicar dados. Revise os termos e a finalidade documentada antes de habilitar um feed ou board específico.

Veja também a [pesquisa de empresas internacionais](fontes-internacionais.md): lote proposto, fontes em revisão e sites para consulta manual.

| Fonte | Situação e acesso | Datas, status e limites |
| --- | --- | --- |
| [Greenhouse Job Board API](https://developers.greenhouse.io/job-board.html#jobs) | VTEX, EBANX, C6 Bank, Inter, Arco Educação e XP Inc. ativos no `ai-job-search`, via `GET` público documentado. QuintoAndar e Wikimedia continuam candidatas. Sem pesquisa global, áreas internas, formulários ou submissão. | O detalhe pode trazer `first_published`, descrição e prazo. `updated_at` é edição. O board demonstra listagem na hora da consulta; ausência não prova fechamento. |
| [Ashby Job Postings API](https://developers.ashbyhq.com/docs/public-job-posting-api) | Nubank e Alternative Payments ativos no `ai-job-search`; Canals continua candidata. Somente vagas com `isListed: true`, sem compensação, formulários ou API autenticada. | `publishedAt` significa última publicação, não primeira. `workplaceType` diferencia remoto de híbrido. A presença no board é evidência de listagem na hora da consulta. |
| [Remotive API pública](https://remotive.com/remote-jobs/api) | Candidata para descoberta de remotas. Use a API, não scraping do site. Atribua e mantenha o link da Remotive. Não republique em outras plataformas. | Atraso de 24 h; data e status referem-se ao agregador. A [documentação](https://github.com/remotive-com/remote-jobs-api#request-rate-limiting) recomenda até quatro consultas por dia e informa bloqueio acima de duas por minuto. Use cache; não reconsulte a cada busca. |
| [Gupy](https://developers.gupy.io/docs/fluxo-de-pagina-de-carreiras) | Fora do MVP. A API oficial para páginas de carreira exige token da empresa. Consulte vagas públicas manualmente ou peça acesso documentado. | Não use endpoints internos do portal. |
| [Adzuna](https://developer.adzuna.com/docs/terms_of_service) | Fora do MVP. Permite busca pessoal, mas exige cadastro e chaves. | A [busca](https://developer.adzuna.com/docs/search) retorna apenas um trecho da descrição. Não trate data ou status do agregador como prova do empregador. |
| [LinkedIn](https://www.linkedin.com/developers/apps/develop-with-mcp) | Sem integração. Não confirmamos autorização para pesquisar vagas ou ler o feed. A [Job Posting API](https://learn.microsoft.com/en-us/linkedin/talent/job-postings/api/overview) permite publicação por parceiros autorizados. | Os [termos](https://www.linkedin.com/legal/user-agreement#dos) restringem scraping e automação não autorizada. Use alertas e busca manual no LinkedIn; para análise no MCP, prefira o anúncio da empresa em uma fonte permitida. |
| [Remotar Jobs](https://remotar.com.br/) | Sem integração. Os [termos para candidatos](https://remotar.com.br/termos-de-uso) proíbem scripts e crawlers; não encontramos um feed de vagas documentado para terceiros. Use a busca ou newsletter da Remotar, ou peça autorização explícita para um feed. | A Remotar [agrega vagas de outros portais](https://blog.remotar.com.br/remotar-agora-integra-as-principais-plataformas-de-emprego-e-amplia-sua-oferta-de-vagas-remotas). Não inferir a primeira publicação nem a disponibilidade no empregador a partir da atualização do anúncio no agregador. Não confundir com Remotive. |
| [Indeed](https://br.indeed.com/) | Sem integração. A [documentação do MCP oficial](https://docs.indeed.com/mcp/) descreve um beta exclusivo para o conector Claude, com login e uma ferramenta capaz de ler o perfil. O [app para ChatGPT](https://support.indeed.com/hc/en-us/articles/43197872743565-About-the-Indeed-App-on-ChatGPT) é outro canal e não autoriza acesso no OpenCode. | Use a busca manual ou [alertas oficiais](https://support.indeed.com/hc/pt-br/articles/204488890). A [Job Sync API](https://docs.indeed.com/job-sync-api) é para parceiros que gerenciam anúncios, não uma API pública de busca. Não usar scraping nem automatizar login. |
| [Glassdoor](https://www.glassdoor.com.br/) | Sem integração. A [central de ajuda](https://help.glassdoor.com/s/article/Glassdoor-API?language=en_US) informa que não oferece mais parcerias de API. Não encontramos API ou MCP autorizado para busca no OpenCode; os [termos](https://www.glassdoor.com/about/terms/) proíbem coleta automatizada sem autorização expressa por escrito. | O [Indeed gerencia as integrações de anúncios](https://help.glassdoor.com/s/article/Job-Integrations?language=en_US) e compartilha vagas com o Glassdoor. Use [alertas oficiais](https://help.glassdoor.com/s/article/Job-Alerts-on-Glassdoor?language=en_US) e pesquisa manual de empresas, salários e entrevistas; confirme a vaga no empregador. |

## Antes de ativar uma fonte

Registre os termos consultados, os hosts e boards permitidos, a atribuição, o limite de requisições, a política de retenção e as evidências de publicação e status. Apresente essas informações e a solicitação de teste ao usuário.

Quando houver aprovação, use consultas HTTPS de leitura com cache, limite de corpo e de tempo. Respeite `Retry-After` quando a fonte limitar o acesso; pare diante de uma proibição ou bloqueio. Não amplie os hosts aprovados seguindo links de anúncios ou redirecionamentos. Os sites consultados podem observar IP e horário do acesso mesmo sem receber o perfil.

## Piloto Greenhouse

- **Escopo:** somente `GET https://boards-api.greenhouse.io/v1/boards/vtex/jobs` e os detalhes `/jobs/{id}` de anúncios da lista. O [aviso de recrutamento da VTEX](https://www.vtex.com/documents/en-us/po-priv-005-recruitment-and-selection-privacy-notice-v3-2025-en.pdf) identifica o [board da VTEX](https://job-boards.greenhouse.io/vtex) como oficial. Não seguir os links da resposta nem consultar HTML. A Wellhub fica fora do piloto diante das restrições de coleta dos [seus termos](https://wellhub.com/en-us/terms/).
- **Uso pessoal:** a [documentação da API](https://developers.greenhouse.io/job-board.html#authentication) define os `GET` como públicos e sem autenticação; a [orientação do Greenhouse](https://support.greenhouse.io/hc/en-us/articles/10568627186203-Greenhouse-API-overview) menciona limites de tráfego. Não se presume licença para republicar: os resultados atribuem VTEX e Greenhouse, incluem o link oficial e não devolvem HTML nem o texto integral ao modelo. O guard canônico recebe campos textuais antes da triagem. A descrição limpa, quando disponível, só fica no cache em memória; sem gravação em disco pelo MCP.
- **Orçamento:** uma listagem e até cinco detalhes sequenciais por atualização, com até 30 registros da lista examinados localmente. Cache em memória por uma hora por processo, sem agendamento nem atualização forçada. TLS verificado, sem redirecionamento, cookies, proxy ou credenciais; conexão de até 2 s, requisição de até 4 s e resposta de até 2 MiB. `429` pausa o lote e espera pelo menos uma hora ou o `Retry-After`, se maior; sem indicação válida, espera 24 h. `401`/`403` pausa a fonte pelo restante do processo.
- **Limitações:** os detalhes priorizam vagas remotas com evidência geográfica e, como desempate, os registros editados mais recentemente. Só `first_published` verificável entra nos sete dias. Sem detalhe ou data, o resultado é `undated`. `404` no detalhe indica disponibilidade não confirmada; prazo encerrado ou `410` são evidências de encerramento. O piloto não verifica candidaturas anteriores nem tenta confirmar cada vaga do board.
- **Aceitação:** após aprovação explícita, executar uma busca de ponta a ponta e relatar quantas vagas recentes, sem data e bloqueadas foram vistas, inclusive se nenhum resultado corresponder. Não ampliar a lista de boards ou o orçamento para compensar um resultado vazio.

Execute uma vez, com o projeto já compilado e depois de aprovar o acesso:

```sh
VAGAS_POSTING_GUARD="$HOME/Dev/ai-job-search/tools/posting_guard.py" \
  python3 -B test/support/stdio_probe.py --live
```

O teste descobre as ferramentas, consulta VTEX uma vez e, se houver resultados, usa `get_job` no cache. Ele imprime contagens, não descrições.

**Execução de 11/12/2026:** a listagem retornou com sucesso. A busca devolveu 0 vagas recentes, 0 sem data e 0 bloqueadas pelo guard; a fonte não entrou em pausa. Não houve vaga no resultado para testar `get_job` com dados reais. Após ativar a VTEX no `~/Dev/ai-job-search/opencode.jsonc`, uma instância isolada do OpenCode registrou as três ferramentas com a rede externa desabilitada, sem repetir a busca.

## Expansão proposta: Greenhouse e Ashby

**Status:** preparada e testada com dados simulados. QuintoAndar, Wikimedia e Canals não foram consultadas pelo MCP nem habilitadas no OpenCode. A VTEX foi mantida no [lote de fintech e Curitiba](#piloto-fintech-e-curitiba).

| Provedor | Board | Evidência de origem e escopo |
| --- | --- | --- |
| Greenhouse | `vtex` | [Board da VTEX](https://job-boards.greenhouse.io/vtex), já aprovado no piloto anterior. |
| Greenhouse | `quintoandar` | A [página de vagas do Grupo QuintoAndar](https://carreiras.quintoandar.com.br/vagas-abertas/) incorpora este [board](https://job-boards.greenhouse.io/quintoandar). Apenas a API Job Board, sem interação com a plataforma imobiliária ou formulários. |
| Greenhouse | `wikimedia` | A [página de carreiras da Wikimedia Foundation](https://wikimediafoundation.org/jobs/) encaminha para anúncios no [board da fundação](https://job-boards.greenhouse.io/wikimedia). O fato de a vaga ser remota não garante elegibilidade no Brasil. |
| Ashby | `canals` | A [página de carreiras da Canals](https://www.canals.ai/careers) incorpora este [board](https://jobs.ashbyhq.com/canals). Os [termos da Canals](https://www.canals.ai/terms-of-service) tratam da assinatura do produto; não usamos o produto ou login. Limitamos a consulta à API pública documentada, sem republicação. |

- **Hosts e orçamento:** três `GET` de listagem em `boards-api.greenhouse.io/v1/boards/{board}/jobs`, até cinco detalhes **no total** em `/jobs/{id}` e um `GET` em `api.ashbyhq.com/posting-api/job-board/canals`. **Até nove requisições por atualização**, sem retentativa automática. O Greenhouse divide os detalhes entre boards com candidatos. Cada provedor processa até 30 registros por board, com um orçamento compartilhado de 47 s para a atualização. A cota é do MCP, não um limite publicado pelos provedores.
- **Pausas e retenção:** cache em memória de uma hora por provedor, somente no subprocesso atual. `429` pausa apenas o provedor que limitou o acesso, por pelo menos uma hora e respeitando `Retry-After`; quando ausente ou inválido, espera 24 h. `401`/`403` pausa aquele provedor até o encerramento do processo. Não reiniciar para contornar uma pausa. Continuam valendo os limites de HTTPS do piloto e a proibição de seguir links e redirecionamentos. Atribuição ao empregador e ao provedor com link oficial; sem HTML ou texto integral na resposta. Sem gravação de anúncios em disco pelo MCP, perfil, histórico ou credenciais na consulta.
- **Filtros e diagnóstico:** os sete dias usam `first_published` (Greenhouse) ou `publishedAt` (última publicação no Ashby), com o tipo de evidência explícito. Sem data verificável, a vaga aparece separadamente. Os diagnósticos mostram alcance da leitura, registros fora do escopo, exclusões na triagem, vagas bloqueadas pelo guard e limites atingidos. Uma contagem vazia não prova que uma empresa esteja sem vagas.
- **Teste após aprovação:** uma busca via `stdio`, conferindo status e contagens de cada board e exercitando `get_job` no cache de cada provedor com resultado. Se um board falhar, não insista nem o habilite silenciosamente. Depois do teste, altere apenas a entrada local de `vagas` no `ai-job-search`.

Com o projeto compilado, execute **após aprovação**:

```sh
VAGAS_POSTING_GUARD="$HOME/Dev/ai-job-search/tools/posting_guard.py" \
  python3 -B test/support/stdio_probe.py --expanded
```

**Fora desta rodada:** Remotive fica como próxima candidata a agregador, com cache que respeite a recomendação diária também entre reinícios do MCP. O Jusbrasil tem board oficial, mas seus [termos da plataforma](https://suporte.jusbrasil.com.br/hc/pt-br/articles/360041534072) restringem automação; fica fora até esclarecer o escopo para o board. Remotar Jobs, Indeed, Glassdoor e LinkedIn continuam sem integração.

## Piloto: fintech e Curitiba

Este é o lote ativo no `ai-job-search`. Não se soma automaticamente ao lote anterior nem altera o modo simulado padrão.

| Provedor | Board | Evidência e interesse |
| --- | --- | --- |
| Greenhouse | `ebanx` | A [página de carreiras do EBANX](https://www.ebanx.com/pt-br/carreiras/) aponta para seu [board oficial](https://job-boards.greenhouse.io/ebanx). Fintech de pagamentos com engenharia em Curitiba. Seus termos do serviço de pagamentos não são a base de acesso ao board. |
| Greenhouse | `c6bank` | O [C6 Bank indica o próprio board](https://www.c6bank.com.br/blog/trabalhar-no-c6-bank-vagas-disponiveis). O `departments[]` do [link filtrado](https://job-boards.greenhouse.io/c6bank?departments%5B%5D=4001277005) pertence à interface web; a API será consultada sem esse parâmetro e a triagem será local. Não pressupor que vagas em São Paulo sejam remotas. |
| Greenhouse | `inter` | O [portal de carreiras do Inter](https://carreiras.inter.co/carreiras/) usa Greenhouse; o [board](https://job-boards.greenhouse.io/inter) já publicou engenharia de software com Curitiba como opção. |
| Greenhouse | `arcoeducacao` | A [Arco Educação](https://arcoeducacao.com.br/carreiras) incorpora o [board](https://job-boards.greenhouse.io/arcoeducacao). A Arcotech já anunciou engenharia remota e menciona escritório em Curitiba; conferir a modalidade por vaga. |
| Greenhouse | `xpinc` | O [portal de oportunidades da XP Inc.](https://www.xpinc.com/oportunidades/) encaminha para o [board](https://job-boards.greenhouse.io/xpinc), que já publicou posições de engenharia .NET. Manter a triagem de localização. |
| Greenhouse | `vtex` | [Board da VTEX](https://job-boards.greenhouse.io/vtex), mantido como referência do primeiro piloto. |
| Ashby | `nubank` | O [portal atual do Nu](https://nu.com/pt/careers) aponta para o [board do Ashby](https://jobs.ashbyhq.com/nubank). Usar apenas esse board, sem duplicar o conteúdo do Greenhouse; distinguir vagas híbridas de remotas. |
| Ashby | `alternativepayments` | O [portal de carreiras da Alternative Payments](https://www.alternativepayments.io/careers) incorpora o [board](https://jobs.ashbyhq.com/alternativepayments), com exemplos de engenharia remota no Brasil. Revisados os [termos do site](https://www.alternativepayments.io/terms-of-use); uso proposto apenas via API Job Postings, sem coleta do HTML nem republicação. |

**Orçamento do lote:** oito listagens (seis Greenhouse e duas Ashby), mais até cinco detalhes no Greenhouse: **13 requisições `GET` no máximo** por atualização, para os mesmos dois hosts e com os limites, cache e pausas descritos acima. O Greenhouse lê até 30 registros de cada board e divide o orçamento de detalhes entre boards com candidatos. O teto de tempo pode fazer a busca terminar com cobertura parcial; os diagnósticos indicam isso. A janela continua em sete dias. Para Curitiba, sinalizar explicitamente híbrido, presencial ou modalidade não confirmada, em vez de presumir remoto.

Após aprovação, execute a prova via `stdio` com o projeto compilado:

```sh
VAGAS_POSTING_GUARD="$HOME/Dev/ai-job-search/tools/posting_guard.py" \
  python3 -B test/support/stdio_probe.py --targeted
```

**Execução de 11/12/2026:** as oito listagens responderam (`listed`), e o Greenhouse consultou cinco detalhes; 13 requisições ao todo. Foram selecionados 210 de 553 registros recebidos para triagem inicial. Sete vagas com data verificável estavam fora da janela; saíram **0 recentes, 3 sem data verificável** (todas da VTEX), nenhuma com Curitiba na localização e nenhum bloqueio do guard. A consulta foi parcial nos boards maiores e nos detalhes, portanto não prova ausência de vagas relevantes. `get_job` funcionou para uma vaga real da VTEX; não pôde ser exercitado com uma vaga do Ashby, pois nenhuma ficou visível. Após ativar os oito boards no `~/Dev/ai-job-search/opencode.jsonc`, o OpenCode isolado conectou e registrou as três ferramentas com rede externa desligada, sem uma segunda busca.

### Outras empresas para acompanhar

- **Curitiba, portais manuais:** [Olist](https://www.olist.com/carreiras/) e [Contabilizei](https://carreira.inhire.com.br/carreiras/contabilizei) usam InHire; [MadeiraMadeira](https://careers-madeiramadeira.icims.com/jobs/search) usa iCIMS; [Grupo Boticário](https://www.grupoboticario.com.br/carreiras/) e [Junto Seguros](https://juntoseguros.gupy.io/) usam Gupy; [Pipefy](https://www.pipefy.com/pt-br/carreiras) usa seu portal próprio. Não usamos endpoints internos desses portais.
- **Outras APIs para avaliar:** [Bosch](https://jobs.smartrecruiters.com/BoschGroup) no SmartRecruiters e [Mashgin](https://jobs.lever.co/mashgin) no Lever publicam posições de software; Mashgin já anunciou contrato remoto especificamente para Curitiba. Ainda não fazem parte do MCP.
- **Fintechs pendentes:** [Stone](https://jornada.stone.com.br/vagas-abertas) tem anúncios no Greenhouse, mas falta confirmar se o board encontrado é o feed oficial completo de carreira. [Clara](https://www.clara.com/pt-br/legal/termos-de-uso) e [Tilt](https://tilt.com/terms) têm cláusulas de coleta restritivas; ficam fora até esclarecer o escopo para os boards hospedados nos provedores.
