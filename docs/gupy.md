# MCP da Gupy para candidatos

O [conector oficial da Gupy](https://candidatos.gupy.io/ia-para-pessoas-candidatas) atende pessoas candidatas no endpoint `https://candidates.mcp.api.gupy.io/mcp`. É diferente da [API empresarial](https://developers.gupy.io/docs/fluxo-de-pagina-de-carreiras), que exige token. O [repositório da Gupy](https://github.com/gupy-io/gupy-skills-candidato#integração-mcp-opcional) documenta `search_jobs` e `get_job_by_id` para vagas públicas. Não confunda as ferramentas de leitura com as skills opcionais de currículo e orientação. O OpenCode não aparece nas instruções oficiais consultadas e não foi testado.

## O que está pronto

O leitor local `VagasMcp.Sources.GupyCatalog` lê uma única página de `tools/list` por meio do Snodo já instalado. Ele resume apenas os nomes, tipos e obrigatoriedade de parâmetros das duas ferramentas documentadas. Não segue paginação, não chama ferramentas, não repassa descrições, instruções, exemplos ou valores padrão do servidor. `catalog_compatible` indica apenas que as duas ferramentas apareceram com esquemas de leitura utilizáveis no catálogo, não que seus argumentos ou resultados tenham sido validados em produção.

```sh
mix test test/gupy_catalog_test.exs
```

O teste do catálogo usa um servidor fictício no mesmo processo. Os parâmetros da fixture são intencionalmente sintéticos. Não há conector remoto configurado nem mudança nos lotes de Greenhouse/Ashby.

## Checagem autorizada do catálogo — 14/12/2026

O endpoint oficial negociou **MCP `2025-11-25`** sem autenticação ou identificador de sessão. Foram três POSTs: `initialize` (200), `notifications/initialized` (202) e exatamente um `tools/list` (200), sem paginação. Não houve `tools/call`, busca de vagas nem envio de dados pessoais. Esta foi uma checagem HTTP direta, não um teste do OpenCode.

O catálogo expôs quatro ferramentas marcadas como leitura. `search_jobs` aceita, entre outros, `term` (texto), `city` (texto), `isRemote` (booleano) e `limit` (número). `get_job_by_id` exige `id` numérico. `list_companies` e `get_company_by_id` não fazem parte da integração planejada. Nenhuma ferramenta publicou `outputSchema`; ainda não sabemos a estrutura das vagas retornadas nem o que o servidor garante sobre publicação, localização ou disponibilidade.

## Busca controlada — 14/12/2026

Depois da aprovação, fizemos uma única chamada a `search_jobs` com `term: "desenvolvedor backend C#"` e `limit: 3` no mesmo endpoint. Foram três POSTs ao todo (`initialize`, `notifications/initialized`, `tools/call`), sem login, dados pessoais, redirecionamento, paginação, chamada de detalhe ou retentativa. O [canal oficial para candidatos](https://candidatos.gupy.io/ia-para-pessoas-candidatas) prevê buscas desse tipo; os [termos da plataforma](https://www.gupy.io/en/termos-de-uso-recrutamento-e-selecao-candidatos) restringem agregar, copiar ou duplicar conteúdo. Não encontramos cota numérica publicada para esse MCP nas páginas consultadas. A prova não gravou anúncios nem mostrou seus textos, títulos, IDs ou URLs; reportou apenas forma e contagem.

- **Transporte observado:** HTTP 200 com SSE para negociação e busca, sem identificador de sessão. A busca devolveu um bloco `content` do tipo `text`, contendo JSON, e não devolveu `structuredContent`. Isso é observação de uma execução, não um esquema estável publicado.
- **Forma observada:** `data.data` era uma lista com **três registros** e `data.pagination` continha `total`, `limit` e `offset` numéricos. Entre os campos observados: `id`, `companyId`, `name`, `description`, `careerPageName` e `jobUrl`; os campos geográficos e de modalidade variaram entre registros.
- **Semântica não confirmada:** houve `applicationDeadline` como data sem horário, mas é prazo de candidatura, não publicação. O teste não verificou aderência ao termo, elegibilidade no Brasil, situação atual, primeira publicação ou comportamento de `get_job_by_id`. Presença no índice não prova disponibilidade no empregador.

## Adaptador local, desligado por padrão

O modo `gupy` funciona sozinho; nunca se soma aos boards existentes. `list_sources` não faz tráfego. Se o `posting_guard.py` canônico estiver disponível, `search_jobs` pode atualizar o cache com **até três POSTs** para `https://candidates.mcp.api.gupy.io/mcp`: `initialize`, `notifications/initialized` e uma chamada de `search_jobs` limitada a três registros, com termo predefinido por família de cargo (sem `role`, usa o termo de backend). Não aceita consulta livre, não faz `tools/list`, paginação ou `get_job_by_id` remotos e não segue links ou redirecionamentos. Não usa credenciais, perfil ou histórico. O protocolo remoto é fixado em `2025-11-25`; se o servidor exigir sessão ou devolver envelope inesperado, a busca para sem tentar outra versão.

Cada POST tem conexão de até 2 s, prazo de até 4 s e corpo limitado a 256 KiB. JSON e SSE encerrado são aceitos no transporte; a resposta da ferramenta é validada no formato observado (`content[0].text` → `data.data`). Se o servidor mantiver o SSE aberto além do prazo, a busca indica timeout. O cache em memória dura uma hora por processo; filtros posteriores não provocam nova consulta durante esse período. Pausas por `429`, acesso negado e tentativas interrompidas usam o mesmo estado persistente dos outros provedores, em uma entrada exclusiva para Gupy. Sem retentativa automática.

Os campos textuais usados e a descrição passam pelo `posting_guard.py` **antes da triagem**. O cache retém metadados e sinais de triagem, não a descrição ou trechos de requisitos. `get_job` é apenas local. Só são aceitos links HTTPS com formato `https://{subdomínio}.gupy.io/jobs/{id}` e ID consistente; parâmetros e fragmentos são descartados. A forma real dos links ou dos valores de modalidade ainda precisa ser confirmada pelo piloto do adaptador, sem ampliar a regra por tentativa e erro. Nenhuma vaga vira `recent` sem data de publicação confirmada; as compatíveis sem data entram em `undated` ou `ambitious`, as de geografia incerta em `location_review`. A disponibilidade fica `unconfirmed`.

```sh
mix test test/gupy_catalog_test.exs \
  test/gupy_test.exs test/stdio_test.exs
python3 -B test/support/stdio_probe.py --offline-gupy
```

### Interrupção do piloto de 14/12/2026

O processo isolado terminou com `SIGKILL` (código 137) sem emitir o relatório. O estado operacional da Gupy terminou em `ready`, sem pausa registrada no momento da inspeção. Esse estado não informa quantos POSTs foram feitos, se a chamada de busca respondeu ou quantos anúncios foram triados. Resultado inconclusivo, não lista vazia. Não houve retentativa, alteração de configuração ou ativação da fonte. A busca HTTP direta anterior continua válida como evidência do formato observado, não como prova do adaptador real.

A prova com o mesmo isolamento e a rede bloqueada concluiu com a fixture; uma execução offline paralela também recebeu `SIGKILL`, enquanto uma repetição offline em série concluiu. Não foi possível identificar quem enviou o sinal nem atribuir a queda à Gupy. A versão anterior guardava o `stderr` em um arquivo temporário anônimo e só calculava o diagnóstico depois de uma exceção do probe; se o probe inteiro morresse, o relatório e os contadores ficavam inacessíveis. Além disso, o limite externo de 35 s podia interromper um probe que esperava até 55 s **por chamada local**. Essa incompatibilidade é uma falha de diagnóstico, não prova da causa da queda.

A correção passou com a rede bloqueada, inclusive no caminho de produção do probe: o `curl` foi substituído **dentro do isolamento** por `test/support/gupy_curl_fixture.py`, e o guard Python canônico foi montado só com `page_decode.py`. A fixture conferiu as três requisições que o adaptador preparou; a prova devolveu uma vaga sintética em `undated` e `get_job` leu apenas o cache. O JSONL foi gravado em um diretório do host separado do sandbox. Nenhum desses testes consultou a Gupy.

### Próximo piloto real — aprovação separada

Executar **uma vez**, com o projeto compilado. O arquivo de evidência deve ser novo; seu diretório deve permanecer acessível no host após o término. Se houver sandbox, monte apenas esse diretório como gravável para a evidência e mantenha o diretório compartilhado de pausas. Não use uma montagem temporária que desapareça com o processo.

```sh
state_dir="${XDG_STATE_HOME:-$HOME/.local/state}"
pilot_dir="$(mktemp -d "$state_dir/vagas-pilot.XXXXXX")"
guard=/caminho/para/tools/posting_guard.py
VAGAS_POSTING_GUARD="$guard" \
  python3 -B test/support/stdio_probe.py \
  --gupy-pilot \
  --evidence-file "$pilot_dir/evidence.jsonl"
```

Escopo: somente o host `candidates.mcp.api.gupy.io`, caminho `/mcp`, os três POSTs acima e a busca `desenvolvedor backend C#` com limite 3. A prova reporta contagens e estados por etapa, sem texto de anúncio. Não repetir se houver falha ou pausa. Isso não muda a configuração do OpenCode. Não conectar a URL remota diretamente ao agente, pois as descrições entrariam sem o guard.

O probe tem **38 s de prazo total para chamadas MCP locais** e mais até 5 s para encerramento normal. Use um limite externo de pelo menos 60 s para deixar margem ao arranque e à coleta do diagnóstico. Isso não altera os prazos HTTP ou o teto de requisições. O JSONL (`0600`) é sincronizado registro a registro; contém só etapas locais, tentativas observadas por fase, desfechos normalizados e, quando disponível, a conclusão do probe. O arquivo não contém URLs de vagas, busca, anúncios, cabeçalhos, dados privados ou stderr bruto. Sem `probe_finished`, trate a execução como incompleta. As tentativas registradas são um **limite inferior**; ausência ou zero não provam ausência de tráfego. O teste offline mata separadamente o servidor MCP e o probe para impedir regressões.

**Resultado da nova execução autorizada:** as três etapas terminaram com `ok`, sem pausa, timeout ou retentativa. O arquivo `0600` registrou `probe_finished` e as três tentativas finalizadas; o probe levou cerca de 2,2 s. A Gupy devolveu três registros. O adaptador examinou todos e descartou os três como `invalid_fields`, sem distinguir nessa contagem se a causa foi URL, campo obrigatório ou formato de metadado. Nenhum anúncio foi normalizado ou retornado, não houve bloqueio do guard registrado e `get_job` não pôde ser exercitado. `coverage_partial: false` indica que a página recebida foi examinada por inteiro; não indica que os registros eram utilizáveis. A fonte continua desligada na configuração ativa.

### Diagnóstico das rejeições (validado offline)

A próxima execução poderá distinguir campos ausentes ou inválidos (`missing_company`, `invalid_id`, `invalid_workplace_type` etc.), descrição fora do limite e problemas de link (`job_url_origin_not_allowed`, `job_url_path_not_allowed`, `job_url_id_mismatch`). `sources[].invalid_fields_by_reason` só contém rótulos fixos e contagens. Uma linha pode contribuir para mais de um motivo, mas conta uma vez em `diagnostics.invalid_fields`. `all_rows_invalid: true` identifica uma página não vazia rejeitada por inteiro por problemas de estrutura; não se aplica a lista vazia, bloqueio do guard ou exclusão na triagem.

Não registramos valores dos anúncios rejeitados. As regras de link não foram afrouxadas. O teste `--offline-gupy` inclui uma vaga sintética aceita e outra rejeitada por dois motivos; comprova que o MCP devolve o diagnóstico sem a URL rejeitada nem o texto. Isso não recupera o motivo dos três descartes da execução anterior. Um novo piloto continua a exigir aprovação separada.

**Piloto com diagnóstico detalhado — 14/12/2026:** uma única busca retornou três registros e finalizou os três POSTs sem pausa nem retentativa. Os três foram descartados por `job_url_path_not_allowed`: passaram pela regra de origem do link, mas o caminho não correspondia a `/jobs/{id}`. Não houve outros motivos de estrutura registrados, nenhum anúncio avançou para o guard ou para a triagem e `get_job` não pôde ser exercitado. O teste não registrou os caminhos recebidos. Antes de habilitar a fonte, verificar documentalmente a forma oficial do link e testar uma validação específica sem seguir URLs nem ampliar a regra para caminhos arbitrários.
