---
name: mcp-vagas-fontes
description: Avalie ou altere fontes de vagas, permissões de acesso, limites de requisição, datas e verificação de status no site oficial.
---

# Avaliar e ativar uma fonte

1. Leia o `AGENTS.md` e `docs/fontes.md` na raiz do projeto. Consulte a documentação e os termos oficiais sem autenticação. Anote o escopo permitido, a necessidade de credenciais, restrições sobre cópia ou exibição, atribuição e limites. Se o uso ficar incerto, não ative. Sugira outro feed, API ou consulta manual.
2. Registre o que cada data significa: primeira publicação, última publicação, publicação em agregador ou atualização. Anote o que prova que o anúncio está listado ou encerrado. Indique como preservar a descrição sem exceder a permissão da fonte.
3. Proponha um orçamento de requisições por fonte, com cache, timeout, limite de resposta e espera após `429`. Use hosts e endpoints permitidos por configuração, sem aceitar URLs arbitrárias nem seguir redirecionamentos para destinos não aprovados. Não envie buscas montadas com dados privados.
4. Implemente o adaptador com respostas simuladas. Cubra data ausente, status indeterminado, conteúdo não confiável e falhas de rede. Não dependa da disponibilidade real do serviço para rodar os testes.
5. Atualize o registro de fontes e peça aprovação para um teste real de baixo volume. Registre quais hosts e boards serão consultados. Não insira credenciais sem aprovação específica. Mantenha a fonte desligada por padrão.
