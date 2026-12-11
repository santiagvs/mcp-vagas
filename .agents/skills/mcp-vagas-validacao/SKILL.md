---
name: mcp-vagas-validacao
description: Verifique o código e os resultados da triagem offline, teste MCP por stdio ou configure o servidor local no OpenCode preservando as opções existentes.
---

# Validar e integrar ao OpenCode

1. Leia a política de dependências no `AGENTS.md` e a prova de conceito em `docs/arquitetura.md`, na raiz do projeto. Se houver mudanças de dependência, revise a origem e o lockfile e conclua a auditoria Hex antes de compilar. Com o ambiente preparado, rode `mix format --check-formatted`, `mix compile --warnings-as-errors` e `mix test`. Testes não devem depender de credenciais, perfil real ou rede.
2. Inicie o servidor como subprocesso de teste. Verifique a descoberta MCP, `tools/list` e pelo menos uma chamada a `search_jobs` com dados simulados. Confirme o encerramento ao fechar a entrada e confira que `stdout` contém só mensagens MCP; envie logs a `stderr`, sem perfil, histórico, segredos ou texto original do anúncio.
3. Antes de editar a configuração, inspecione o OpenCode local e as configurações existentes sem revelar valores sensíveis ou iniciar servidores remotos. Consulte a [documentação MCP do OpenCode](https://opencode.ai/docs/mcp-servers). Proponha apenas uma entrada de servidor local em `mcp.servers` no arquivo do projeto. Preserve as demais opções, inclusive comentários quando usar JSONC; não mexa na configuração global.
4. Depois da aprovação, configure o comando com diretório de trabalho e resolução explícita do `asdf` ou do executável já preparado, sem depender de shell interativo. Valide primeiro o subprocesso isolado. Confira o catálogo pelo OpenCode sem acionar outros MCPs ou um provedor remoto apenas para testar a conexão; se não puder isolar a checagem no host, registre a limitação.
5. Atualize o README com os comandos de preparação, execução e teste que funcionaram e um exemplo de invocação com dados simulados. Registre o que passou, o que não foi testado e quais modos e fontes ficaram desligados.
