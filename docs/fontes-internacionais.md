# Pesquisa de empresas internacionais

Pesquisa de 11/12/2026 para **Software Engineer, Backend/.NET, Product Engineer e Full Stack**, com prioridade para produto próprio, startups e empresas em crescimento. A lista reúne 30 empresas avaliadas por meio dos portais de carreira, anúncios oficiais e, quando pertinente, termos aplicáveis. Não inferimos tamanho atual a partir do número de vagas, nem tratamos anúncios indexados como vagas abertas ou publicadas nos últimos sete dias.

## Primeiro piloto internacional

Os oito boards abaixo foram avaliados numa busca isolada pelo MCP e **não estão ativos no `ai-job-search`**. A prioridade é contratação direta e evidência geográfica por vaga. Canonical entra como referência de alcance global, não como empresa pequena.

| Empresa | Produto | Board e evidência para o Brasil |
| --- | --- | --- |
| Ascertain | Software de operações em saúde | O [site de carreiras](https://www.ascertain.com/careers) incorpora o Ashby `ascertain`. O anúncio de [Full-Stack Engineer](https://jobs.ashbyhq.com/ascertain/d7b2aa32-ec96-46ac-99d9-8c002a1fbd73) cita remotamente o Brasil e trabalho direto no produto. |
| Canals | Automação para distribuidores | O [site de carreiras](https://www.canals.ai/careers) incorpora o Ashby `canals`. O anúncio de [Software Engineer](https://jobs.ashbyhq.com/canals/b7c0adc4-4ee4-458a-8d14-403b390e2cb9) indica trabalho remoto e lista cidades brasileiras; não presumir contratação em qualquer cidade. |
| Infisical | Ferramentas para desenvolvedores e gestão de segredos | O [site de carreiras](https://infisical.com/careers) publica via Ashby `infisical`. O anúncio de [Full Stack Engineer](https://jobs.ashbyhq.com/infisical/782b9da8-20e1-48b2-919e-6c5430c58628) inclui o Brasil explicitamente entre os locais remotos. |
| Reacher | Produto para marcas e criadores | O [site de carreiras](https://www.reacherapp.com/careers) encaminha ao Ashby `reacher`. O anúncio de [Software Engineer – LATAM](https://jobs.ashbyhq.com/reacher/e4d436eb-dd77-44d0-9586-44d48ad84aea) descreve desenvolvimento de produto em equipe pequena, mas não confirma o Brasil nominalmente. |
| Savvy Wealth | Plataforma para assessoria financeira | O [site de carreiras](https://www.savvywealth.com/careers) incorpora o Ashby `savvy`. O anúncio de [Software Engineer – Remote LATAM](https://jobs.ashbyhq.com/savvy/c3589bc5-04c0-470d-a50d-2d38d4828710) lista o Brasil e descreve trabalho full stack no produto. |
| Supabase | Plataforma de desenvolvimento em PostgreSQL | O [site de carreiras](https://supabase.com/careers) aponta para o Ashby `supabase`. Há posições de engenharia rotuladas para trabalho remoto global e outras limitadas a regiões. Confirmar cada anúncio; “Global” não é uma confirmação contratual para o Brasil. |
| Sezzle | Pagamentos e crédito | O [site de carreiras](https://sezzle.com/careers) indica o Greenhouse `sezzle`; houve [anúncio de Software Engineer](https://job-boards.greenhouse.io/sezzle/jobs/7541130003) com recorte brasileiro, inclusive júnior. A empresa publica variantes por país: não presumir que a versão LATAM ou de outro país é intercambiável. |
| Canonical | Ubuntu e produtos de infraestrutura | O [site de carreiras](https://canonical.com/careers) usa o Greenhouse `canonical`. Há exemplos de [Backend SaaS nas Américas](https://job-boards.greenhouse.io/canonical/jobs/4647417) e [engenharia de software global](https://job-boards.greenhouse.io/canonical/jobs/8379825). Confirmar elegibilidade e eventual viagem por vaga. |

A pesquisa leu separadamente a [documentação pública do Greenhouse](https://developers.greenhouse.io/job-board.html#jobs), a [do Ashby](https://developers.ashbyhq.com/docs/public-job-posting-api) e os documentos dos empregadores quando aplicáveis. Os [termos da Supabase](https://supabase.com/terms), da [Infisical](https://infisical.com/terms), da [Canals](https://www.canals.ai/terms-of-service) e da [Sezzle](https://legal.sezzle.com/user) descrevem o uso dos respectivos produtos; não são autorização de scraping nem de republicação. O teste proposto fica no `GET` público e documentado da API de carreira, nunca no produto, formulário ou site HTML. Se surgir restrição aplicável ao board, retire-o do lote.

**Orçamento aprovado para uma execução:** uma atualização isolada, com dois `GET` de listagem em `boards-api.greenhouse.io/v1/boards/{board}/jobs`, até cinco detalhes Greenhouse em `/jobs/{id}` e seis `GET` de listagem em `api.ashbyhq.com/posting-api/job-board/{board}`. **No máximo 13 requisições, sem retentativa automática.** Não consultar o lote atual na mesma execução. O piloto original examinava até 30 registros por board; para os limites locais atuais, veja a [arquitetura](arquitetura.md#adaptador-para-o-piloto-real). Aplicam-se as [pausas, o cache e o guard](fontes.md#expansão-proposta-greenhouse-e-ashby). Sem credenciais, perfil, histórico, persistência de anúncios pelo MCP ou envio do texto integral ao modelo. `get_job` usa o cache.

Greenhouse: `first_published` quando verificável, e nunca `updated_at` como primeira publicação. Ashby: `publishedAt` é a **última publicação** e apenas `isListed: true` entra. A listagem oficial prova presença na hora da consulta, não o status futuro. Sem data verificável, mostrar separadamente. `LATAM`, `AMER` e `Global` são pistas, não confirmação individual para o Brasil.

**Resultado de 11/12/2026:** Sezzle (159 registros), Ascertain (6) e Infisical (10) retornaram listagens. A leitura do Sezzle foi parcial (30 registros selecionados), com quatro consultas de detalhe. Canonical, Canals, Reacher, Savvy Wealth e Supabase retornaram `unavailable`: esse status não indica a causa da falha nem se o board tem vagas. Seis candidatos à triagem tinham datas fora da janela de sete dias. Saíram **0 vagas recentes e 0 sem data verificável**; não houve bloqueio do guard, pausa do provedor ou resultado para testar `get_job`. Não houve retentativa nem mudança no lote ativo.

Com o projeto compilado, o comando da prova fica disponível para uma nova execução **mediante aprovação**:

```sh
VAGAS_POSTING_GUARD="$HOME/Dev/ai-job-search/tools/posting_guard.py" \
  python3 -B test/support/stdio_probe.py --international
```

## Próximas candidatas (não habilitadas)

| Empresa | Motivo para acompanhar | Próximo passo |
| --- | --- | --- |
| [Trustly](https://www.trustly.com/careers) | Fintech sueca; o [Ashby](https://jobs.ashbyhq.com/trustly) mostra engenharia no Brasil, inclusive posições com restrições específicas. | O site corporativo também aponta para Lever; comparar escopo por região e manter apenas um board por anúncio. |
| [Belvo](https://belvo.com/careers/) | Open finance na América Latina; o [Ashby](https://jobs.ashbyhq.com/belvo) já apresentou engenharia com Brasil entre os locais. | Monitorar engenharia de software; dados e vagas de produto sem implementação não entram automaticamente. |
| [Sourcegraph](https://sourcegraph.com/jobs) | Ferramentas para desenvolvedores; a página indica Greenhouse `sourcegraph91`. | Conferir vagas elegíveis ao Brasil por cargo; não inferir do modelo distribuído. |
| [Zapier](https://zapier.com/jobs) | Automação de produto; carreira remota com [board Ashby](https://jobs.ashbyhq.com/zapier). | Validar recortes por vaga e termos antes de incluir. |
| [Mashgin](https://www.mashgin.com/careers) | Produto de checkout; [anúncio de Full Stack remoto em Curitiba](https://jobs.lever.co/mashgin/f82e7b37-9e91-416e-97b6-64449ab28f48). | Avaliar a [API de listagem do Lever](https://github.com/lever/postings-api) e disponibilidade de data, sem substituir pela data de coleta. |
| [dLocal](https://www.dlocal.com/careers/) | Fintech uruguaia com operações no Brasil. | O portal indicou transição para Nodi; confirmar se existe uma API pública apropriada, sem reutilizar URLs antigas do Lever. |
| [PostHog](https://posthog.com/careers) | Produto de analytics, código aberto e equipe remota; boa pista para engenharia voltada ao produto. | Portal próprio, sem vínculo confirmado com um dos adaptadores atuais; consulta manual por região. |
| [Speechify](https://speechify.com/careers/) | Produto de áudio; [exemplo de engenharia com Curitiba no título](https://job-boards.greenhouse.io/speechify/jobs/5974753004). | Confirmar escopo geográfico e termos do board antes de ativar. |

## Não automatizar por enquanto

Os anúncios abaixo ajudam na busca manual. As cláusulas de coleta dos respectivos sites ou serviços são restritivas; falta verificar se há permissão independente para o uso do board hospedado no provedor. A existência de um link público não resolve isso.

| Empresa | Pista | Restrição revisada |
| --- | --- | --- |
| [CharterUP](https://www.charterup.com/careers/) | [Full Stack Brasil](https://job-boards.greenhouse.io/charterup/jobs/5507053008). | [Termos](https://www.charterup.com/terms-and-conditions/): restrição a extração programática dos serviços. |
| [Clipbook](https://clipbook.com/careers) | [Founding Software Engineer com Brasil](https://jobs.ashbyhq.com/clipbook/a83afbff-3d1e-466e-8c1c-302dceb136e8). | [Termos](https://clipbook.com/termsofservice): restrições a mineração e coleta automatizada do site. |
| [Flex](https://www.flex.one/) | [Backend remoto no Brasil](https://jobs.ashbyhq.com/flex/ac9526c7-8a63-4fb3-bea4-0cd3cad7a288). | [Termos](https://www.flex.one/legal-items/terms-of-service): acesso automatizado ao site requer permissão. |
| [Moxie](https://www.joinmoxie.com/careers) | [Product Engineer, Backend, LATAM](https://jobs.ashbyhq.com/Moxie/f3ae34b7-132f-4249-b642-4d063f5e08d1). | [Termos](https://www.joinmoxie.com/terms-of-use): restrição a robôs e acesso automático ao site. |
| [Oden Technologies](https://oden.io/careers/) | [Full Stack com Brasil ou Argentina](https://jobs.ashbyhq.com/oden-technologies/f8d10d29-fa1a-4a00-8d65-bfe4f3d97b49). | [Termos](https://oden.io/terms-of-use/): restrições a scraping, robôs e mineração. |
| [Podium](https://www.podium.com/careers) | [Engenharia de produto remota no Brasil](https://job-boards.greenhouse.io/podium81/jobs/8214820). | [Termos](https://legal.podium.com/): uso automatizado dos serviços sujeito a regras específicas. |
| [Runpod](https://www.runpod.io/careers) | Empresa de infraestrutura com equipe remota; condições variam por vaga. | [Termos](https://www.runpod.io/legal/terms-of-service): restrições a coleta automatizada do site. |
| [Grafana Labs](https://grafana.com/careers/) | Engenharia de plataforma distribuída. | [Termos](https://grafana.com/legal/terms/): restrições a scraping e indexação dos serviços e do site. |

### Trilhas complementares

- **.NET por consultorias nearshore, separadas de produto próprio:** [CodeRoad](https://job-boards.greenhouse.io/coderoad/jobs/4377865009), [Nortal/Nearsure](https://job-boards.greenhouse.io/nearsure) e [Truelogic](https://jobs.ashbyhq.com/truelogic/fd49f0c7-396e-4179-8a4e-427b1ce851fb) já anunciaram C#/.NET para LATAM. Verificar se é vaga de projeto aberto ou apenas banco de talentos e confirmar a contratação no Brasil. Não fazem parte do lote.
- **Remote-first sem evidência suficiente para priorizar Brasil:** [n8n](https://n8n.io/careers/), [Linear](https://linear.app/careers) e [Render](https://render.com/careers) têm produto próprio e indicam o Ashby. Rever a geografia das vagas quando houver uma pista concreta; no caso da n8n, o portal destaca Europa, Reino Unido e alguns locais nos EUA.

Para continuar a expansão sem prejudicar a cobertura, validar lotes separadamente. Só mudar o conjunto ativo depois de conferir as contagens, o guard e o detalhe em anúncios reais; não misturar listas nem aumentar o orçamento para compensar um lote vazio.
