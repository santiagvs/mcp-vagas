# Workflows de agentes

Use `@mcp-vagas-implementacao`, `@mcp-vagas-fontes` ou `@mcp-vagas-validacao` no prompt do OpenCode para carregar o workflow da tarefa. O OpenCode [descobre skills de projeto](https://opencode.ai/docs/skills#discovery) em `.agents/skills/`, sem configuração adicional.

| Skill | Quando usar |
| --- | --- |
| [`mcp-vagas-implementacao`](skills/mcp-vagas-implementacao/SKILL.md) | Implementar ou alterar a leitura de dados, a triagem ou o servidor offline. |
| [`mcp-vagas-fontes`](skills/mcp-vagas-fontes/SKILL.md) | Avaliar termos, implementar um adaptador ou propor acesso a vagas reais. |
| [`mcp-vagas-validacao`](skills/mcp-vagas-validacao/SKILL.md) | Verificar uma entrega, testar o protocolo ou integrar o servidor ao OpenCode. |

Leia [AGENTS.md](../AGENTS.md) primeiro. Os workflows dizem como executar cada etapa; não ampliam o escopo nem concedem autorização.
