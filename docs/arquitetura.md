# Arquitetura do MVP

## Componentes

| Componente | Responsabilidade |
| --- | --- |
| Adaptadores de vagas | Ler respostas simuladas ou de fontes habilitadas, normalizar campos e preservar a procedência. |
| Adaptador do guard | A simulação usa vereditos fictícios. O modo real chama `posting_guard.py` canônico por caminho fixo, sem shell nem ambiente herdado. Valida a saída e bloqueia anúncios com alertas, falha ou conteúdo inválido. Se o guard estiver ausente, nem inicia a consulta externa. |
| Núcleo de triagem | Filtrar por cargo, data e local, deduplicar, conferir status e preparar as evidências da vaga. No modo privado, cruzar vagas com perfil e histórico. |
| Interfaces | CLI local para a triagem privada e servidor [Snodo](https://hexdocs.pm/snodo/) para acesso de leitura a vagas via [MCP `stdio`](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/stdio). |

Use memória para o MVP. Preserve a descrição integral em texto simples quando a fonte permitir, com acesso sob demanda e sem exibir conteúdo bruto em logs. Não renderize HTML, execute scripts nem siga links ou instruções do anúncio. Um guard reduz o risco, mas não transforma conteúdo externo em instrução confiável.

## Contrato de resultados

- **Identidade:** ID da fonte, título, empresa, localização, modalidade, fonte e link. Remova duplicatas pelo ID dentro da fonte ou pela URL canônica. Use empresa, título e local para sinalizar possíveis duplicatas, sem fundi-las quando a identidade for ambígua.
- **Data:** guarde o valor da publicação, o campo de origem e a semântica da data. Para horários verificáveis, use a janela móvel de sete dias por padrão ou de 14/30 dias quando a busca pedir, sempre até `agora`, inclusive. Não invente horário ou fuso para datas de menor precisão. Se a precisão não bastar para decidir no limite da janela, ou se a data vier só de um agregador, separe dos resultados recentes confirmados. Nunca use data de edição, de coleta ou de primeira descoberta como publicação.
- **Disponibilidade:** use `listada na fonte original`, `encerrada` ou `não confirmada`, com evidência e horário da consulta. Uma vaga removida de um feed não prova encerramento. `429`, erro de rede ou bloqueio não indicam fechamento. Diferencie presença no agregador de presença no empregador.
- **Local:** priorize remoto com evidência de que aceita contratação a partir do Brasil. Não trate “remoto” sem região como “mundial”. Para Curitiba, mostre remuneração, regime e frequência presencial quando informados. Se faltarem critérios ou dados, indique que a decisão exige revisão.
- **Aderência privada:** separe requisitos obrigatórios, diferenciais e itens ambíguos. Aponte quais trechos da vaga sustentam a leitura e compare com evidências do perfil. Marque lacunas como ausência de evidência, sem inferir experiência ou elegibilidade. Exclua candidaturas conhecidas por identidade comprovada e sinalize ambiguidades. Se não houver histórico, declare que a checagem não ocorreu.

## Fronteira entre a CLI e o MCP

| Interface | Acesso previsto |
| --- | --- |
| `search_jobs` | Buscar por categorias predefinidas, com limite de resultados; devolver vagas públicas permitidas, recentes e sem data verificável em grupos separados. Sem URLs, caminhos ou dados pessoais como argumentos. |
| `get_job` | Recuperar uma vaga conhecida por ID e, quando permitido, sua descrição completa, após passar pelo guard. Sem downloads ou navegação por URLs arbitrárias. |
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

No modo `boards`, cada provedor tem cache e pausa independentes. O Greenhouse lê primeiro as listagens e divide o trabalho de validação de títulos e localizações entre os boards que responderam: parte de até 90 registros por board, redistribui a capacidade não usada pelos menores e aceita até 180 por board, sem ultrapassar 90 vezes o número de listagens bem-sucedidas. O Ashby mantém o teto de 90 por board. Ambos guardam até 30 candidatos por board para processamento posterior.

O Greenhouse distribui até cinco consultas de detalhe no total. Se a busca que atualizou o cache pediu backend, títulos explícitos vêm primeiro e títulos adjacentes como Software Engineer ou Full Stack são investigados com a cota que sobrar; dentro de cada faixa a seleção alterna boards se possível. O Ashby recebe as descrições na listagem, mas só entrega ao guard as dos candidatos selecionados. Busca seguinte com outro cargo usa o cache existente. O [orçamento de rede](fontes.md#piloto-fintech-e-curitiba) não aumenta. `updated_at` só ordena o exame inicial e a prioridade dos detalhes no Greenhouse; não conta como publicação.

A janela é aplicada após a leitura do cache. `get_job` também usa só o cache e aceita vagas elegíveis pela maior janela oferecida, de 30 dias, além das sem data verificável. Não devolve a descrição integral. A CLI de demonstração e o modo simulado não acessam os boards.

O diagnóstico por board distingue falha de listagem (`status`), falha de detalhe (`detail_outcomes`), ausência de registros, limites locais e falta de tempo. `details_skipped_for_role` separa detalhes não solicitados deliberadamente por causa do cargo prioritário. `next_refresh_at` é o momento em que uma busca poderá reconsultar o provedor; não agenda buscas. Números HTTP de listagem são expostos quando conhecidos, não corpos, cabeçalhos ou logs do provedor. Contagens de exclusão referem-se ao que foi examinado, não ao total de vagas do empregador.
