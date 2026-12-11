# MCP local para busca de emprego

Servidor local para buscar e triar vagas. Não se conecta ao LinkedIn nem faz candidaturas.

**Ao clonar, o servidor inicia em simulação.** Os [oito boards do piloto](docs/fontes.md#piloto-fintech-e-curitiba) foram habilitados numa configuração local do OpenCode, fora deste repositório. A CLI de demonstração não consulta perfil nem histórico reais.

## O que você poderá fazer

- Buscar vagas de Software Engineer, Backend (inclusive .NET), Product Engineer e Full Stack, com prioridade para remoto elegível a partir do Brasil. Em Curitiba, o relatório destacará as condições de vagas híbridas e presenciais para você avaliar.
- Ver vagas publicadas nos últimos sete dias em uma lista separada das vagas sem data verificável. Cada resultado terá fonte, link, modalidade e status da última checagem.
- Na CLI local, cruzar resultados com seu perfil e histórico, eliminar candidaturas já registradas e ver evidências e lacunas. O relatório separará requisitos obrigatórios de diferenciais.
- Ler a descrição completa quando a fonte permitir. O MCP não entregará ao modelo dados do perfil, histórico ou resultados personalizados no modo padrão.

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

Na sessão do OpenCode que tiver `vagas` configurado, use `/mcps` para verificar a conexão. O OpenCode gerencia o subprocesso a partir do `opencode.jsonc`; não é preciso deixar outro terminal aberto. Descobrir e listar as ferramentas não consulta as fontes. O processo encerra quando o cliente fecha o canal. Não há agendamento de buscas, porta HTTP do MCP, perfil ou histórico na busca.

### Modo real (fintech e Curitiba)

O servidor inicia por `stdio` como no modo simulado. Para o modo real, forneça localmente o `posting_guard.py` canônico compatível e seu `page_decode.py`: esses arquivos **não vêm com o clone**. Sem o guard, nenhuma vaga externa é liberada e não há consulta à rede.

A configuração usada no piloto local de `vagas` recebeu:

| Variável de ambiente | Valor no `ai-job-search` |
| --- | --- |
| `VAGAS_SOURCE` | `boards` |
| `VAGAS_GREENHOUSE_BOARDS` | `ebanx,c6bank,inter,arcoeducacao,xpinc,vtex` |
| `VAGAS_ASHBY_BOARDS` | `nubank,alternativepayments` |
| `VAGAS_POSTING_GUARD` | Caminho absoluto para o `posting_guard.py` no checkout separado |

Use `list_sources` para conferir a configuração sem consultar as fontes. `search_jobs` consulta os boards e verifica até cinco detalhes no Greenhouse, respeitando o [orçamento do piloto](docs/fontes.md#piloto-fintech-e-curitiba); os detalhes do Ashby vêm na listagem. Chamadas adicionais usam o cache; `get_job` não faz requisições externas. A descrição completa fica no link do empregador.

O modo real usa `/usr/bin/curl` e `/usr/bin/python3` fornecidos pelo sistema. O comando do MCP não instala nada. Remova as variáveis `VAGAS_*` da entrada local e recarregue o OpenCode para voltar à simulação. Não reinicie o servidor para forçar nova consulta durante uma pausa da fonte.

QuintoAndar, Wikimedia e Canals não fazem parte do lote ativo. `search_jobs` informa os status dos boards consultados e as contagens de exclusões na triagem; `history_checked` continua `false` no MCP. O teste real separado (`--targeted`) não roda por padrão.

A [pesquisa internacional](docs/fontes-internacionais.md) tem um lote separado (`--international`), preparado para validação e ainda desligado.

Se o perfil, as preferências, o histórico ou o guard canônico estiverem em outro checkout, basta indicar o caminho. Mantenha esses arquivos fora do contexto do modelo e não cole seu conteúdo em prompts ou logs.

## Publicar o código

Versione o código, a documentação, os testes com dados fictícios, `.tool-versions` e `mix.lock`. Não publique `deps/`, `_build/`, configurações locais, credenciais, currículo, perfil, histórico ou cópias de anúncios. A configuração do `ai-job-search` e o guard canônico vivem em outro checkout. Antes do push, revise os arquivos preparados com `git diff --cached --name-status` e `git diff --cached`. A licença MIT do Snodo vale para a dependência; a licença deste projeto deve ser definida separadamente.

## Documentação

- [AGENTS.md](AGENTS.md): regras do projeto e ordem de entrega.
- [Arquitetura e contrato](docs/arquitetura.md): dados, privacidade e critérios de aceitação.
- [Registro de fontes](docs/fontes.md): acesso, datas e limites.
- [Workflows do OpenCode](.agents/README.md): como carregar os procedimentos de implementação, fontes e validação.
