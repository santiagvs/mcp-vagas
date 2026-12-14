# Guard nativo no MCP: integração para revisão

O padrão não mudou: o servidor inicia em modo simulado, e nos modos de
fonte externa o backend de guard padrão continua sendo o Python canônico.
Esta branch prepara uma opção para revisão, sem alterar o OpenCode nem
aprovar novas consultas.

## Preparar e provar offline

Com Elixir/Erlang e as dependências atuais do MCP já preparados:

```sh
mix compile --warnings-as-errors
mix test --warnings-as-errors
mkdir -p .local
elixir scripts/build_native_guard.exs \
  /caminho/para/ai-job-search/tools/posting_guard_elixir \
  .local/guard-revisao
python3 -B test/support/stdio_probe.py --offline-native .local/guard-revisao
```

Use o checkout de revisão do guard em `guard-elixir-parity`. O diretório
de destino deve ser novo. O build verifica o SHA-256 do conjunto exato de
fontes e tabelas indicado em `lib/vagas_mcp/native_guard_pin.ex`, copia
apenas os bytes já verificados e compila o núcleo; não inclui a CLI de
arquivos, não chama Python e não busca dependências. Os BEAMs ficam fora
do versionamento. Use checkout e diretório de artefato sob seu controle;
o pin verifica as fontes usadas no build, não torna um `-pa` arbitrário confiável.

O probe verifica que a falta do artefato não permite buscar, confere a
inicialização com o artefato sem consultar fontes e chama o servidor
por stdio com respostas sintéticas de Greenhouse e Ashby. Espera duas
vagas liberadas e duas bloqueadas, sem descrições no detalhe. Rode com a
rede bloqueada; ele não precisa de credenciais, perfil ou histórico.

## Comportamento proposto

- `VAGAS_GUARD_BACKEND` ausente ou `python` mantém o caminho existente.
  `native` exige o artefato preparado no code path e que
  `VAGAS_POSTING_GUARD` esteja ausente. Não há fallback automático,
  inclusive quando o pin não bate. Reversão futura é uma mudança explícita
  de configuração.
- O adaptador nativo preserva a limpeza de HTML escapado e usa a mesma
  decisão de aprovação do backend Python. Achados, texto vazio,
  marcação residual, erro, falta de vaga no pool ou timeout não liberam
  texto. `get_job` continua sem descrição.
- O pool admite até dois workers sem fila de avaliação, dá a cada trabalho
  350 ms e cancela workers se o chamador desaparecer. O slot só é liberado
  após a saída do worker. O teto de heap equivale a 32 MiB em palavras
  da VM, incluindo binários compartilhados referenciados pelo worker.
  Isso não é um limite de RSS do processo inteiro nem um sandbox do SO.
- Para avaliação em um shell isolado, o cliente de teste carrega os
  BEAMs do MCP, Snodo e do guard diretamente com `elixir -pa`, sem Mix
  no processo do MCP. Não aponte o OpenCode para a branch de revisão.

A troca do guard ativo, a migração de comandos e permissões da CLI do
`ai-job-search` e quaisquer consultas reais continuam fora desta etapa.
