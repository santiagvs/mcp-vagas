# Arquitetura do MVP

## Componentes

| Componente | Responsabilidade |
| --- | --- |
| Adaptadores de vagas | Ler respostas simuladas ou de fontes habilitadas, normalizar campos e preservar a procedência. |
| Adaptador do guard | A simulação usa vereditos fictícios. O modo real chama `posting_guard.py` canônico por caminho fixo, sem shell nem ambiente herdado. Valida a saída e bloqueia anúncios com alertas, falha ou conteúdo inválido. Se o guard estiver ausente, nem inicia a consulta externa. |
| Núcleo de triagem | Filtrar por cargo, data e local, deduplicar, conferir status e preparar as evidências da vaga. No modo privado, cruzar vagas com perfil e histórico. |
| Interfaces | CLI local para a triagem privada e servidor [Snodo](https://hexdocs.pm/snodo/) para acesso de leitura a vagas via [MCP `stdio`](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio). |

Use memória para o MVP. Quando a fonte permitir, use a descrição limpa em memória para triagem; não a devolva no MCP real nem registre conteúdo bruto em logs. A leitura integral acontece no link oficial, fora do MCP. Não renderize HTML, execute scripts nem siga links ou instruções do anúncio. Um guard reduz o risco, mas não transforma conteúdo externo em instrução confiável.

## Contrato de resultados

- **Identidade:** ID da fonte, título, empresa, localização, modalidade, fonte e link. Remova duplicatas pelo ID dentro da fonte ou pela URL canônica. Use empresa, título e local para sinalizar possíveis duplicatas, sem fundi-las quando a identidade for ambígua.
- **Data:** guarde o valor da publicação, o campo de origem e a semântica da data. Para horários verificáveis, use a janela móvel de sete dias por padrão ou de 14/30 dias quando a busca pedir, sempre até `agora`, inclusive. Não invente horário ou fuso para datas de menor precisão. Se a precisão não bastar para decidir no limite da janela, ou se a data vier só de um agregador, separe dos resultados recentes confirmados. Nunca use data de edição, de coleta ou de primeira descoberta como publicação.
- **Disponibilidade:** use `listada na fonte original`, `encerrada` ou `não confirmada`, com evidência e horário da consulta. Uma vaga removida de um feed não prova encerramento. `429`, erro de rede ou bloqueio não indicam fechamento. Diferencie presença no agregador de presença no empregador.
- **Local:** a lista principal aceita remoto declarado com evidência de contratação a partir do Brasil e sem sinal detectado de frequência obrigatória em outro escritório, ou híbrido/presencial explicitamente em Curitiba. `LATAM`, `global`, `remote-first` e remoto sem recorte não bastam. Em vagas externas remotas, se não houver descrição disponível para avaliar restrições, mande para `location_review`, mesmo com Brasil no cabeçalho. Quando detectado, exponha o conflito com `location_issue`, o local do cabeçalho e sinais normalizados em `location_claims`. A detecção por regras pode não reconhecer todas as redações; ausência de conflito detectado não comprova condições contratuais.
- **Aderência privada:** separe requisitos obrigatórios, diferenciais e itens ambíguos. Aponte quais trechos da vaga sustentam a leitura e compare com evidências do perfil. Marque lacunas como ausência de evidência, sem inferir experiência ou elegibilidade. Exclua candidaturas conhecidas por identidade comprovada e sinalize ambiguidades. Se não houver histórico, declare que a checagem não ocorreu.

## Fronteira entre a CLI e o MCP

| Interface | Acesso previsto |
| --- | --- |
| `search_jobs` | Buscar por categorias predefinidas. `recent` e `undated` separam datas na lista principal; `ambitious` inclui sênior e Founding com geografia compatível; `location_review` tem precedência quando a localização não está confirmada. As duas últimas mantêm `publication` por vaga (sem data não conta como recente). O limite total é aplicado nessa ordem. Sem URLs, caminhos ou dados pessoais como argumentos. |
| `get_job` | No modo real, recuperar por ID uma vaga conhecida e não expirada no cache: metadados, link oficial, evidências e requisitos triados, com `description: null`. No simulado, pode devolver a descrição fictícia. Sem tráfego externo, URLs arbitrárias ou sinais privados. |
| `list_sources` | Mostrar as fontes habilitadas e as limitações de cobertura, datas e verificação, sem revelar configuração sensível. |
| CLI local | Exibir o relatório de aderência e filtrar candidaturas anteriores. Executar no terminal do usuário, fora do contexto de um modelo remoto. |

Reutilize as fontes canônicas em leitura. Se elas não existirem, proponha um formato em vez de assumir um cadastro em produção. Não exponha no MCP nem dados do perfil nem sinais indiretos, como o conjunto de vagas excluídas pelo histórico. A presença de um modelo local ou o consentimento futuro para compartilhar dados exige revisão da configuração e do escopo; não faz parte do MVP.

## Aceitação offline

- Datas no limite dos sete dias, antigas, futuras, ausentes, ambíguas ou de agregador; `updated_at` não conta como publicação.
- Anúncios listados, encerrados ou indeterminados; timeout e `429` preservam o estado indeterminado.
- Duplicatas exatas e possíveis; histórico presente, ausente ou ambíguo; seleção com stacks além de .NET.
- Remoto restrito a outro país, remoto elegível no Brasil, elegibilidade incerta e condições de Curitiba incompletas.
- Anúncio com instruções maliciosas em qualquer campo textual; guard ausente, travado ou com saída inválida; resultados MCP sem perfil, histórico ou sinais derivados.
- Descoberta, catálogo e chamada por `stdio`, logs isolados de `stdout` e nenhum acesso de rede em tempo de execução no modo simulado.

## Prova de conceito

Prepare as dependências aprovadas e conclua a auditoria Hex antes do teste. Rode a demonstração com o ambiente pronto, sem rede, sem credenciais e sem arquivos de perfil ou histórico reais.

1. **Núcleo com ExUnit.** Fixe o relógio e use um lote pequeno: uma vaga remota elegível no Brasil e sua duplicata, uma vaga sem data, uma vaga antiga atualizada hoje e uma vaga recente que consta no histórico fictício. Confirme que a duplicata aparece uma vez, a vaga sem data fica em outro grupo e a vaga antiga não volta para a janela recente. Na CLI, confirme que a candidatura conhecida some e que o relatório separa obrigatórios de diferenciais. No MCP, a busca pública ainda deve incluir a vaga do histórico fictício, sem indicar a relação.
2. **Subprocesso MCP.** Use um cliente de teste separado para fazer `server/discover`, `tools/list` e `tools/call` por `stdio`. Confira o resultado de `search_jobs`, o detalhe por ID em `get_job` e a indicação de modo simulado em `list_sources`. Teste uma vaga cujo texto pede acesso ao perfil e uma falha do guard; confirme que nenhum arquivo privado sai na resposta e que uma falha do guard bloqueia o anúncio. Um substituto de teste valida a integração, não o comportamento do guard canônico.
3. **OpenCode.** Com aprovação para a configuração local, confira em ambiente isolado que a versão instalada conecta ao MCP e lista as ferramentas. Não dependa de uma chamada de modelo para provar a conexão. Guarde o resultado de `mix test` e um exemplo de resposta MCP com dados simulados.

A prova confirma o protocolo e a triagem local. A conexão com o OpenCode só conta como verificada após o passo 3; o teste não comprova cobertura ou disponibilidade de vagas reais.

### Resultado da primeira execução

O lockfile resolveu apenas `snodo` `0.5.0` pelo Hex oficial. A auditoria Hex não informou pacotes retirados nem avisos de segurança conhecidos. Com a rede bloqueada, passaram a verificação de formatação, a compilação com avisos tratados como erros e os oito testes ExUnit. O cliente independente retornou este resumo:

```json
{
  "protocol": "2026-07-28",
  "mode": "simulated",
  "tools": ["get_job", "list_sources", "search_jobs"],
  "recent": ["elixir-remoto", "fullstack-ja-enviada", "dotnet-curitiba"],
  "undated": ["produto-sem-data"],
  "blocked_by_guard": 2
}
```

O teste confirmou o fechamento do processo ao encerrar a entrada padrão. Uma instância isolada do OpenCode conectou ao servidor simulado e descobriu as três ferramentas.

### Adaptador para o piloto real

O adaptador Greenhouse é exercitado com respostas simuladas. O guard canônico foi executado em separado com anúncios fictícios para confirmar que a descrição limpa passa e que um alerta bloqueia o anúncio. O primeiro [piloto aprovado](fontes.md#piloto-greenhouse) confirmou a listagem real da VTEX; a triagem não devolveu vagas naquela execução.

No modo `boards`, cada provedor tem cache e pausa independentes. O Greenhouse lê primeiro as listagens e divide o trabalho de validação de títulos e localizações entre os boards que responderam: parte de até 90 registros por board, redistribui a capacidade não usada pelos menores e aceita até 180 por board, sem ultrapassar 90 vezes o número de listagens bem-sucedidas. A varredura alterna um registro por board a cada rodada, para que um board no fim da fila também receba tempo quando há corte. O Ashby mantém o teto de 90 por board. Ambos guardam até 30 candidatos por board para processamento posterior.

O Greenhouse distribui até cinco consultas de detalhe no total. Na busca comum, o cargo orienta essa seleção; para backend, títulos explícitos vêm antes de Software Engineer ou Full Stack. Se `founding_only` inicia a atualização, além do cargo, o Greenhouse dá preferência a títulos explícitos de contratação inicial e reserva uma posição entre os 30 candidatos de cada board para um cargo adjacente elegível, se necessário. Na fila de detalhes verifica até dois títulos explícitos antes de sondar um adjacente; fecha a cota de cinco com os demais títulos explícitos e preenche vagas ociosas com adjacentes. Dentro de cada faixa e prioridade de cargo, alterna boards quando possível. Sem adjacente elegível, as cinco posições podem ir para títulos explícitos. Sem descrição, o título adjacente não ganha sinal de contratação inicial.

O Ashby recebe as descrições na listagem, mas só entrega ao guard as dos candidatos selecionados; `founding_only` não altera a seleção desse adaptador. `cache_intent` registra `role` e `founding_only` da busca que iniciou a atualização de cada provedor, mesmo em caso de falha. Mudar `role`, `founding_only` ou `window_days` não invalida o cache, abre nova cota nem antecipa a pausa. O [orçamento de rede](fontes.md#piloto-fintech-e-curitiba) não aumenta. `updated_at` só ordena o exame inicial e a prioridade dos detalhes no Greenhouse; não conta como publicação.

A janela é aplicada após a leitura do cache. `get_job` também usa só o cache e aceita vagas elegíveis pela maior janela oferecida, de 30 dias, além das sem data verificável. Não devolve a descrição integral. A CLI de demonstração e o modo simulado não acessam os boards.

### Prazo e diagnóstico da busca

O Snodo dá 30 s à requisição `stdio`. O MCP abre um prazo de 23 s ao chamar o `GenServer`, deixa até 1 s de margem para recolher workers e limita a espera do `GenServer.call` a 27 s. Não inicia HTTP ou guard sem margem para o limite da operação. Não aumenta o prazo do Snodo nem a cota de GETs para compensar lentidão. Conserva os estados de boards já lidos e os resultados validados quando um provedor não termina. O Greenhouse não devolve, no fallback de interrupção, itens cujo detalhe não passou pelo guard.

- Depois da primeira listagem Greenhouse não vazia, só inicia outra listagem se ainda houver tempo para uma rodada de metadados e um detalhe com guard. Ao começar a varredura, protege um detalhe, ou dois se couberem junto de uma rodada inicial; pode fazer mais detalhes se sobrar tempo, até a mesma cota de cinco. Isso pode deixar listagens posteriores ou parte da varredura sem leitura. `detail_time_reserved` identifica uma listagem não iniciada, ou é o `scan_stop_reason` quando a varredura cedeu tempo aos detalhes. A reserva não garante que haja candidatos aderentes ou que um detalhe responda.
- `status: "listed"` com `rows_received: 0` é listagem vazia. `timeout` é timeout de uma requisição externa; `refresh_budget` é trabalho não iniciado por falta de tempo; `refresh_timeout` indica etapa interrompida, sem presumir falha ou encerramento do board. `rate_limited` (HTTP `429`) e `paused` são distintos.
- `coverage_partial` cobre falhas e trabalho incompleto; `truncated` só indica mais resultados triados que o `limit`. `details_partial` sinaliza detalhe pendente ou incompleto; `scan_limited` sinaliza perdas na leitura inicial. `next_refresh_at` informa quando outra busca poderá atualizar o provedor; não agenda nem repete buscas.
- `requests_this_call` informa, por board e tipo de GET, quantas tentativas o MCP iniciou, quantas terminaram localmente e seus estados. Uma leitura de cache tem zero tentativas. Nem `attempted` nem `finished` provam que a requisição chegou ao provedor. A telemetria em `stderr` usa só provedor, slug da allowlist, tipo e estado; sem URL, ID de vaga, conteúdo, credenciais, perfil ou histórico. Se a prova falhar, ela mostra apenas a evidência de tentativas observada; contagem ausente não indica zero tráfego.
- O [piloto Gupy](gupy.md#próximo-piloto-real--aprovação-separada) exige um JSONL novo no host. O probe grava somente etapas locais e eventos de requisição reconhecidos à medida que chegam, com permissão `0600`. Se o probe inteiro morrer, os eventos já sincronizados sobrevivem, mas continuam sendo um limite inferior. O arquivo não substitui o estado compartilhado de pausas.

### Pausas entre processos

O modo real exige `/usr/bin/flock` e mantém um arquivo de estado privado por provedor em `$XDG_STATE_HOME/mcp-vagas` (por padrão, `~/.local/state/mcp-vagas`). Não usa o diretório do checkout. A trava impede atualizações simultâneas do mesmo provedor por pilotos e servidores locais da mesma conta; cada provedor tem sua própria trava. Instâncias da mesma conta devem compartilhar o diretório de estado no filesystem Linux. Não há coordenação entre máquinas ou distribuições WSL.

Antes de cada GET, grava atomicamente que há uma tentativa em andamento. Ao receber `429`, persiste a pausa pelo maior prazo entre uma hora e o `Retry-After` (24 h se não for válido); `401`/`403` persistem como acesso negado. Se o processo for interrompido com uma tentativa em aberto, `interrupted_request` exige revisão humana. Estado ilegível ou impossibilidade de travar/gravar impede chamadas, em vez de supor que a fonte esteja livre. Não reinicie, troque o diretório de estado ou apague o arquivo para contornar pausas. Os arquivos não guardam anúncios nem dados privados; resultados seguem só em memória.
