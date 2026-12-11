---
name: mcp-vagas-implementacao
description: Implemente ou altere o núcleo de busca e triagem, a integração com posting_guard.py ou o servidor MCP offline em Elixir e Snodo.
---

# Implementar o MVP offline

1. Leia o `AGENTS.md` e `docs/arquitetura.md` na raiz do projeto. Confirme o escopo da entrega. Procure `CLAUDE.md`, `.claude/`, o guard e as fontes canônicas. Registre ausências e não use o contexto do modelo para ler o perfil ou histórico reais.
2. Confirme as versões do `asdf` e apresente as dependências e a estratégia de execução. Peça aprovação antes de instalar ou alterar dependências. Não baixe pacotes no comando que o OpenCode usará para iniciar o MCP.
3. Modele a vaga normalizada e implemente uma fonte simulada. Faça a seleção por cargo, data e local em funções que recebam a referência de tempo e retornem resultados reproduzíveis. Preserve a origem de cada evidência.
4. Acrescente adaptadores de leitura para perfil, preferências e histórico apenas onde houver uma fonte canônica identificada. Nos testes, simule dados presentes, ausentes e inválidos. Reserve os resultados privados à CLI local.
5. Isole a chamada ao `posting_guard.py`. Teste o contrato com um substituto de teste explícito; ele não pode servir como fallback para anúncios externos. Sem o guard canônico, peça o caminho ou proponha um guard para revisão.
6. Exponha as ferramentas previstas via Snodo por `stdio`, sem abrir porta ou habilitar rede. Mantenha consultas de vagas no modo público separadas de consultas privadas na CLI. Carregue `mcp-vagas-validacao` antes de concluir.
