# MCP local para busca de emprego

Servidor local para buscar e triar vagas. Não se conecta ao LinkedIn nem faz candidaturas.

**Ao clonar, o servidor inicia em simulação.** Os [oito boards do piloto](docs/fontes.md#piloto-fintech-e-curitiba) foram habilitados numa configuração local do OpenCode, fora deste repositório. A CLI de demonstração não consulta perfil nem histórico reais.

## O que você poderá fazer

- Buscar Software Engineer, Backend (inclusive .NET), Product Engineer e Full Stack sem filtro de setor. Na revisão das vagas, contratação direta em produto, aderência técnica e modalidade pesam mais que o setor.
- Na lista principal, ver remotas com evidência de contratação a partir do Brasil e híbridas/presenciais em Curitiba, separadas em `recent` e `undated`. `ambitious` separa sênior e Founding; `location_review` reúne geografia incerta, conflito entre cabeçalho e corpo e sinais de frequência obrigatória que impedem tratar a vaga como remota. Cada resultado mantém data, fonte, link e status da checagem.
- Na CLI local, cruzar resultados com seu perfil e histórico, eliminar candidaturas já registradas e ver evidências e lacunas. O relatório separará requisitos obrigatórios de diferenciais.
- Abrir a descrição completa no link oficial. No modo real, `get_job` só lê o cache e devolve metadados, requisitos triados e o link, com `description: null`. Apenas a simulação devolve uma descrição fictícia. O MCP não inclui perfil, histórico nem resultados personalizados.

## Preparar e testar

O `.tool-versions` fixa Elixir `1.20.5-otp-28` e Erlang `28.4.3`. Use `asdf current` para conferir as versões. Se a sua sessão não encontra `asdf`, inclua os diretórios locais no `PATH`:

```sh
export PATH="$HOME/.local/bin:$HOME/.asdf/shims:$PATH"
```

Com Hex 2.7 ou mais recente, prepare o ambiente e audite a dependência fixada. As duas primeiras linhas consultam o Hex; se a auditoria falhar, não compile:

```sh
mix deps.get &&
mix hex.audit --check-unused-ignores &&
mix compile --warnings-as-errors
```

Depois da preparação, estes comandos não consultam fontes externas:

```sh
mix test
mix vagas.demo
python3 -B test/support/stdio_probe.py
```

`mix vagas.demo` imprime o relatório privado com perfil e histórico fictícios. O cliente de teste em Python usa apenas a biblioteca padrão e fala MCP por `stdio`; não é o guard de produção.

## Executar o MCP

Um cliente MCP pode iniciar este comando na raiz do projeto, depois da compilação:

```sh
elixir --erl -noinput -S mix run --no-compile -e 'VagasMcp.Server.serve()'
```

O cliente descobre o servidor com `server/discover`, lê os esquemas em `tools/list` e usa `tools/call` para invocar `list_sources`, `search_jobs` ou `get_job`. Para testar uma busca de backend, envie `{"role":"backend","limit":5}` como argumentos de `search_jobs`. Use um ID retornado para pedir os detalhes em `get_job`. Rode `test/support/stdio_probe.py` para testar a sequência sem digitar mensagens JSON-RPC.

Para buscar contratações iniciais nos boards configurados, passe `{"founding_only":true}` a `search_jobs` e consulte `ambitious` e `location_review`. `LATAM`, `global` e `remote-first` sozinhos não confirmam elegibilidade. Quando há conflito, `location_issue` e `location_claims` explicam a divergência sem devolver o texto da descrição. O `limit` vale para as quatro listas juntas, na ordem `recent`, `undated`, `ambitious`, `location_review`. Para encontrar equipes antes da primeira vaga, veja o [guia de Founding Engineer](docs/founding-engineer.md).

### Compatibilidade com agentes

O MCP não depende de um modelo específico nem do agente `ai-job-search`. **Quem precisa ser compatível é o aplicativo que conecta ao MCP:** ele precisa poder iniciar um processo local por `stdio`, falar a revisão `2026-07-28` e permitir que o agente chame as ferramentas.

| Aplicativo | Compatibilidade com este projeto |
| --- | --- |
| [OpenCode V2](https://opencode.ai/docs/mcp-servers) | Validado em Linux com `protocol: "2026-07-28"`. Agentes desse OpenCode podem usar `vagas` se tiverem permissão, independentemente do provedor do modelo. |
| [Claude Code](https://code.claude.com/docs/en/mcp), [Codex local](https://developers.openai.com/codex/mcp) e [VS Code com Copilot](https://code.visualstudio.com/docs/agent-customization/mcp-servers) | Documentam MCP local por `stdio`, mas **não foram testados com este servidor**. A versão instalada precisa falar `2026-07-28`; clientes que só enviam `initialize` legado não conectam na configuração atual. |
| [ChatGPT web](https://developers.openai.com/codex/mcp#connect-an-existing-mcp-server), [Claude.ai web](https://claude.com/docs/connectors) e outros portais que só aceitam URL de MCP remoto | Não conectam diretamente: este servidor não tem URL, porta HTTP nem endpoint hospedado. |

Exemplo mínimo do OpenCode V2 para iniciar em modo simulado. Use um `cwd` absoluto e um `elixir` acessível no `PATH` do aplicativo. Não adicione `VAGAS_*` para o primeiro teste.

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "mcp": {
    "servers": {
      "vagas": {
        "type": "local",
        "cwd": "/caminho/para/mcp-linkedin",
        "command": ["elixir", "--erl", "-noinput", "-S", "mix", "run", "--no-compile", "-e", "VagasMcp.Server.serve()"],
        "protocol": "2026-07-28"
      }
    }
  }
}
```

Na sessão do OpenCode que tiver `vagas` configurado, use `/mcps` para verificar a conexão. O OpenCode gerencia o subprocesso a partir do `opencode.jsonc`; não é preciso deixar outro terminal aberto. Descobrir e listar as ferramentas não consulta as fontes. O processo encerra quando o cliente fecha o canal. Não há agendamento de buscas, porta HTTP do MCP, perfil ou histórico na busca.

### Modo real (fintech e Curitiba)

O servidor inicia por `stdio` como no modo simulado. Para o modo real, forneça localmente o `posting_guard.py` canônico compatível e seu `page_decode.py`: esses arquivos **não vêm com o clone**. Sem o guard, nenhuma vaga externa é liberada e não há consulta à rede.

A [integração nativa em Elixir](docs/guard-nativo.md) está disponível nesta branch para revisão offline, sem mudar o guard usado pelo OpenCode.

A configuração usada no piloto local de `vagas` recebeu:

| Variável de ambiente | Valor no `ai-job-search` |
| --- | --- |
| `VAGAS_SOURCE` | `boards` |
| `VAGAS_GREENHOUSE_BOARDS` | `ebanx,c6bank,inter,arcoeducacao,xpinc,vtex` |
| `VAGAS_ASHBY_BOARDS` | `nubank,alternativepayments` |
| `VAGAS_POSTING_GUARD` | Caminho absoluto para o `posting_guard.py` no checkout separado |

Use `list_sources` para conferir a configuração sem consultar as fontes. `search_jobs` consulta os boards e verifica até cinco detalhes no Greenhouse, respeitando o [orçamento do piloto](docs/fontes.md#piloto-fintech-e-curitiba); os detalhes do Ashby vêm na listagem. Chamadas adicionais usam o cache; `get_job` não faz requisições externas. A descrição completa fica no link do empregador.

Para ampliar a janela de publicação de sete dias, passe `{"role":"backend","window_days":14}` ou `{"window_days":30}`. Isso muda a triagem do mesmo cache, não o volume de requisições. Vagas sem data verificável continuam separadas em `undated`.

Em buscas reais, `coverage_partial` sinaliza boards indisponíveis ou leitura incompleta; `truncated` indica apenas o limite de resultados. `status: "listed"` com `rows_received: 0` é lista vazia. Timeout HTTP, prazo esgotado, `429` e pausa não são lista vazia. `requests_this_call` distingue tentativas de listagem/detalhe iniciadas e finalizadas localmente; zero ao ler cache. Veja [prazos, observabilidade e pausas](docs/arquitetura.md#prazo-e-diagnóstico-da-busca).

O Greenhouse alterna a leitura entre boards e protege tempo para consultar detalhes sem ultrapassar os cinco GETs de detalhe. Se a reserva cortar uma listagem ou parte da varredura, o diagnóstico informa `detail_time_reserved`.

Em cada atualização do cache, o cargo pedido orienta a seleção de candidatos. No Greenhouse, `founding_only` também muda a seleção dos até cinco detalhes: títulos explícitos vêm primeiro, com uma vaga adjacente reservada para procurar evidência na descrição. `cache_intent` mostra o cargo e o filtro pedidos na busca que iniciou a atualização do provedor; `details_partial` indica detalhe não solicitado ou incompleto, não ausência de vagas. Trocar `role`, `founding_only` ou `window_days` sobre o mesmo cache não abre nova cota. Em buscas de backend, `backend_evidence` distingue evidência no título (`title`) de responsabilidades no anúncio (`description`); títulos adjacentes sem descrição que permita a checagem entram na contagem `role_unverified`, não como backend confirmado.

O modo real usa `/usr/bin/curl`, `/usr/bin/python3` e `/usr/bin/flock` fornecidos pelo sistema. O comando do MCP não instala nada. Pausas sobrevivem ao encerramento do processo; se um pedido ficar em aberto, o provedor fica bloqueado até revisão. Remova as variáveis `VAGAS_*` da entrada local e recarregue o OpenCode para voltar à simulação. Não reinicie o servidor para forçar nova consulta durante uma pausa. No WSL, os executáveis do `asdf` precisam estar no `PATH` do processo que inicia o MCP.

QuintoAndar, Wikimedia e Canals não fazem parte do lote ativo. `search_jobs` informa os status dos boards consultados e as contagens de exclusões na triagem; `history_checked` continua `false` no MCP. O teste real separado (`--targeted`) não roda por padrão.

A [pesquisa internacional](docs/fontes-internacionais.md) tem um lote separado (`--international`), testado em uma busca isolada e ainda desligado no OpenCode.

O [modo separado para a Gupy](docs/gupy.md) está desligado por padrão. O adaptador foi testado com respostas simuladas (`python3 -B test/support/stdio_probe.py --offline-gupy`); o próximo piloto real exige aprovação separada.

Os lotes candidatos de [Brasil](docs/fontes.md#lote-candidato-brasil) e [internacional](docs/fontes-internacionais.md#lote-internacional-candidato) não foram consultados nem ativados. O roteiro avalia vagas únicas e aderentes com localização verificável, não o volume de anúncios.

Se o perfil, as preferências, o histórico ou o guard canônico estiverem em outro checkout, basta indicar o caminho. Mantenha esses arquivos fora do contexto do modelo e não cole seu conteúdo em prompts ou logs.

## Publicar o código

Versione o código, a documentação, os testes com dados fictícios, `.tool-versions` e `mix.lock`. Não publique `deps/`, `_build/`, configurações locais, credenciais, currículo, perfil, histórico ou cópias de anúncios. A configuração do `ai-job-search` e o guard canônico vivem em outro checkout. Antes do push, revise os arquivos preparados com `git diff --cached --name-status` e `git diff --cached`. A licença MIT do Snodo vale para a dependência; a licença deste projeto deve ser definida separadamente.

## Documentação

- [AGENTS.md](AGENTS.md): regras do projeto e ordem de entrega.
- [Arquitetura e contrato](docs/arquitetura.md): dados, privacidade e critérios de aceitação.
- [Registro de fontes](docs/fontes.md): acesso, datas e limites.
- [Workflows do OpenCode](.agents/README.md): como carregar os procedimentos de implementação, fontes e validação.
