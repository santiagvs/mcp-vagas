# GeekHunter e outros boards em avaliação

O fato de uma plataforma exibir vagas publicamente não autoriza incorporar seu portal ao MCP. Esta revisão usou documentação e termos públicos. Não houve login, consulta a um feed de vagas, alteração da allowlist nem ativação de fontes.

## GeekHunter — consulta manual

A [central de dúvidas de candidatos](https://www.geekhunter.com/pt/candidates/faq) encaminha ao portal próprio para buscar vagas. Os [termos em português](https://www.geekhunter.com/pt/termos-de-uso), vigentes desde 8 de novembro de 2026, exigem autorização escrita prévia para coleta ou extração automatizada. As integrações de ATS descritas para contratantes não são uma API de busca para candidatos. Não foi encontrada uma API ou um MCP oficialmente documentado e autorizado para esse uso.

Use o portal manualmente. Só reavalie uma integração se a GeekHunter documentar um canal apropriado ou der autorização escrita com escopo de leitura, retenção e atribuição.

## Lever — candidata, sem empregador aprovado

A [documentação oficial da Postings API](https://github.com/lever/postings-api) descreve leitura por `GET` dos anúncios publicados de um empregador. Não confundir com a API interna de recrutamento e não usar os formulários de candidatura. Presença na lista evidencia publicação naquele board na hora da consulta; ausência não comprova encerramento. A documentação do JSON público consultada não estabelece um campo de data de publicação para a triagem: sem confirmação por anúncio ou contrato oficial, manter `undated`.

O [portal de carreiras da Mashgin](https://www.mashgin.com/careers) é uma pista, não autorização de coleta. Seus [termos](https://www.mashgin.com/terms-and-conditions) restringem extração e recuperação sistemática de conteúdo. Manter Mashgin em consulta manual até esclarecer o alcance da restrição sobre o board hospedado. Uma vaga histórica com Curitiba não comprova cobertura atual.

## SmartRecruiters — contrato em revisão

A [Posting API](https://developers.smartrecruiters.com/docs/posting-api) documenta listagem de anúncios ativos por empresa, mas distingue esse fluxo de acesso a anúncios internos com credenciais. O campo [`releasedDate`](https://developers.smartrecruiters.com/docs/objects) indica quando o anúncio foi liberado; não o trate como primeira publicação se houve republicação. Uma falha ou ausência no resultado não prova encerramento.

A [Bosch](https://www.bosch.com/careers) é uma pista para pesquisa manual. Antes de implementar, confirmar o board oficial do empregador, as condições aplicáveis e se o endpoint público documentado atende à leitura de terceiros sem chave nem OAuth. Não usar credenciais de recrutamento, endpoints internos ou descobrir o slug por tentativa.

## Próxima candidata a implementação

Priorizar um empregador de produto com board oficial ou um feed cuja documentação preveja leitura por terceiros e cujos termos sejam compatíveis. O primeiro teste proposto para uma nova API seria uma única listagem por atualização, sem paginação, credenciais, detalhes ou retentativa; cache por pelo menos uma hora e qualquer cota menor publicada pelo provedor; pausa após `429`. Anúncios passam pelo guard Python canônico antes da triagem, sem gravar descrições ou republicar conteúdo. Só depois de fixtures offline e aprovação separada se faz uma consulta real.
