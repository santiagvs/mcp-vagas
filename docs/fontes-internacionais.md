# Pesquisa de empresas internacionais

Pesquisa de 11/12/2026 para **Software Engineer, Backend/.NET, Product Engineer e Full Stack**, com prioridade para produto próprio, startups e empresas em crescimento. A lista reúne 30 empresas avaliadas por meio dos portais de carreira, anúncios oficiais e, quando pertinente, termos aplicáveis. Não inferimos tamanho atual a partir do número de vagas, nem tratamos anúncios indexados como vagas abertas ou publicadas nos últimos sete dias.

## Primeiro piloto internacional

Os oito boards abaixo foram avaliados numa busca isolada pelo MCP e **não estão ativos no `ai-job-search`**. A prioridade é contratação direta e evidência geográfica por vaga. Canonical entra como referência de alcance global, não como empresa pequena.

- **Ascertain**
  - **Produto:** Software de operações em saúde
  - **Board e evidência para o Brasil:** O [site de carreiras](https://www.ascertain.com/careers) incorpora o Ashby `ascertain`. O anúncio de [Full-Stack Engineer](https://jobs.ashbyhq.com/ascertain/d7b2aa32-ec96-46ac-99d9-8c002a1fbd73) cita remotamente o Brasil e trabalho direto no produto.
- **Canals**
  - **Produto:** Automação para distribuidores
  - **Board e evidência para o Brasil:** O [site de carreiras](https://www.canals.ai/careers) incorpora o Ashby `canals`. O anúncio de [Software Engineer](https://jobs.ashbyhq.com/canals/b7c0adc4-4ee4-458a-8d14-403b390e2cb9) indica trabalho remoto e lista cidades brasileiras; não presumir contratação em qualquer cidade.
- **Infisical**
  - **Produto:** Ferramentas para desenvolvedores e gestão de segredos
  - **Board e evidência para o Brasil:** O [site de carreiras](https://infisical.com/careers) publica via Ashby `infisical`. O anúncio de [Full Stack Engineer](https://jobs.ashbyhq.com/infisical/782b9da8-20e1-48b2-919e-6c5430c58628) inclui o Brasil explicitamente entre os locais remotos.
- **Reacher**
  - **Produto:** Produto para marcas e criadores
  - **Board e evidência para o Brasil:** O [site de carreiras](https://www.reacherapp.com/careers) encaminha ao Ashby `reacher`. O anúncio de [Software Engineer – LATAM](https://jobs.ashbyhq.com/reacher/e4d436eb-dd77-44d0-9586-44d48ad84aea) descreve desenvolvimento de produto em equipe pequena, mas não confirma o Brasil nominalmente.
- **Savvy Wealth**
  - **Produto:** Plataforma para assessoria financeira
  - **Board e evidência para o Brasil:** O [site de carreiras](https://www.savvywealth.com/careers) incorpora o Ashby `savvy`. O anúncio de [Software Engineer – Remote LATAM](https://jobs.ashbyhq.com/savvy/c3589bc5-04c0-470d-a50d-2d38d4828710) lista o Brasil e descreve trabalho full stack no produto.
- **Supabase**
  - **Produto:** Plataforma de desenvolvimento em PostgreSQL
  - **Board e evidência para o Brasil:** O [site de carreiras](https://supabase.com/careers) aponta para o Ashby `supabase`. Há posições de engenharia rotuladas para trabalho remoto global e outras limitadas a regiões. Confirmar cada anúncio; “Global” não é uma confirmação contratual para o Brasil.
- **Sezzle**
  - **Produto:** Pagamentos e crédito
  - **Board e evidência para o Brasil:** O [site de carreiras](https://sezzle.com/careers) indica o Greenhouse `sezzle`; houve [anúncio de Software Engineer](https://job-boards.greenhouse.io/sezzle/jobs/7541130003) com recorte brasileiro, inclusive júnior. A empresa publica variantes por país: não presumir que a versão LATAM ou de outro país é intercambiável.
- **Canonical**
  - **Produto:** Ubuntu e produtos de infraestrutura
  - **Board e evidência para o Brasil:** O [site de carreiras](https://canonical.com/careers) usa o Greenhouse `canonical`. Há exemplos de [Backend SaaS nas Américas](https://job-boards.greenhouse.io/canonical/jobs/4647417) e [engenharia de software global](https://job-boards.greenhouse.io/canonical/jobs/8379825). Confirmar elegibilidade e eventual viagem por vaga.

A pesquisa leu separadamente a [documentação pública do Greenhouse](https://developers.greenhouse.io/job-board.html#jobs), a [do Ashby](https://developers.ashbyhq.com/docs/public-job-posting-api) e os documentos dos empregadores quando aplicáveis. Os [termos da Supabase](https://supabase.com/terms), da [Infisical](https://infisical.com/terms), da [Canals](https://www.canals.ai/terms-of-service) e da [Sezzle](https://legal.sezzle.com/user) descrevem o uso dos respectivos produtos; não são autorização de scraping nem de republicação. O teste proposto fica no `GET` público e documentado da API de carreira, nunca no produto, formulário ou site HTML. Se surgir restrição aplicável ao board, retire-o do lote.

**Orçamento aprovado para uma execução:** uma atualização isolada, com dois `GET` de listagem em `boards-api.greenhouse.io/v1/boards/{board}/jobs`, até cinco detalhes Greenhouse em `/jobs/{id}` e seis `GET` de listagem em `api.ashbyhq.com/posting-api/job-board/{board}`. **No máximo 13 requisições, sem retentativa automática.** Não consultar o lote atual na mesma execução. O piloto original examinava até 30 registros por board; para os limites locais atuais, veja a [arquitetura](arquitetura.md#adaptador-para-o-piloto-real). Aplicam-se as [pausas, o cache e o guard](fontes.md#expansão-proposta-greenhouse-e-ashby). Sem credenciais, perfil, histórico, persistência de anúncios pelo MCP ou envio do texto integral ao modelo. `get_job` usa o cache.

Greenhouse: `first_published` quando verificável, e nunca `updated_at` como primeira publicação. Ashby: `publishedAt` é a **última publicação** e apenas `isListed: true` entra. A listagem oficial prova presença na hora da consulta, não o status futuro. Sem data verificável, mostrar separadamente. `LATAM`, `AMER` e `Global` são pistas, não confirmação individual para o Brasil.

**Resultado de 11/12/2026:** Sezzle (159 registros), Ascertain (6) e Infisical (10) retornaram listagens. A leitura do Sezzle foi parcial (30 registros selecionados), com quatro consultas de detalhe. Canonical, Canals, Reacher, Savvy Wealth e Supabase retornaram `unavailable`: esse status não indica a causa da falha nem se o board tem vagas. Seis candidatos à triagem tinham datas fora da janela de sete dias. Saíram **0 vagas recentes e 0 sem data verificável**; não houve bloqueio do guard, pausa do provedor ou resultado para testar `get_job`. Não houve retentativa nem mudança no lote ativo.

Com o projeto compilado, o comando da prova fica disponível para uma nova execução **mediante aprovação**:

```sh
guard="$HOME/Dev/ai-job-search/tools/posting_guard.py"
VAGAS_POSTING_GUARD="$guard" \
  python3 -B test/support/stdio_probe.py \
  --international
```

## Lote internacional candidato

**Proposta para uma execução separada, sem ativação:** `reacher` → `careers.mural` e `supabase` → `sardine`. Reacher é um produto interessante, mas o exemplo confirma LATAM sem nomear Brasil. O recorte global da Supabase não confirma contratação no Brasil; Sardine tem um exemplo brasileiro com Curitiba, ainda que sênior. A troca se baseia na evidência geográfica e de produto, não no `unavailable` da primeira execução. As duas fontes ficam no registro e na allowlist para reconsideração. Mantêm-se Sezzle, Canonical, Ascertain, Canals, Infisical e Savvy Wealth.

- **Mural (pagamentos)**
  - **Portal, fonte e evidência:** A [página da empresa](https://muralpay.com/company) leva ao Ashby [`careers.mural`](https://jobs.ashbyhq.com/careers.mural). O [exemplo de Software Engineer LATAM](https://jobs.ashbyhq.com/careers.mural/19fba987-25ba-46be-a831-e94f2ad11598) descreve full stack React/TypeScript, integrações e pagamentos. Marcado remoto, lista São Paulo entre as cidades, não Curitiba. Diz que a contratação é inicial, sem afirmar ordem.
  - **Termos e pendências:** Os [termos do usuário](https://muralpay.com/legal/end-user-terms) tratam do produto; a [política de privacidade](https://muralpay.com/legal/privacy-policy) também cobre contatos de emprego. Nenhum autoriza extrair HTML, guardar cópias ou republicar. Testar apenas o `GET` público do Ashby; confirmar alcance geográfico, contratação a partir de Curitiba e nível antes de priorizar.
- **Sardine**
  - **Portal, fonte e evidência:** A [página de carreiras](https://www.sardine.ai/careers) usa Ashby [`sardine`](https://jobs.ashbyhq.com/sardine). O [exemplo de backend sênior](https://jobs.ashbyhq.com/sardine/301662be-e7ab-4827-936a-13fe02add4aa) declara remoto no Brasil, limitado a cidades nomeadas, incluindo Curitiba; pede 7+ anos. Evidência para a trilha ambiciosa, não para pleno nem para todo o país.
  - **Termos e pendências:** A [política de privacidade](https://www.sardine.ai/privacy-policy) distingue candidatura do produto; não foi localizada autorização separada de coleta do HTML ou republicação. O teste proposto é somente o `GET` público do Ashby; checar as condições de cada vaga e se o board acrescenta vagas pleno/integráveis, além de sênior.

Nos dois casos, usar a [API pública do Ashby](https://developers.ashbyhq.com/docs/public-job-posting-api) e o link atribuído ao empregador, seguindo as [políticas do provedor](https://www.ashbyhq.com/resources/terms-and-policies) quando aplicáveis. Considerar o anúncio listado apenas quando `isListed: true` vier do board oficial; `publishedAt` é última publicação, não primeira. Sem data verificável, usar `undated`; data de índice ou coleta não substitui a API. Os exemplos servem como evidência de aderência, não de abertura atual. Não consultar plataforma de produto, formulário, compensação ou portal HTML no piloto.

**Pedido de aprovação para uma execução:** `--candidate-international` em subprocesso isolado, com **oito listagens** e até **cinco detalhes**, **13 GETs no máximo**:

- `boards-api.greenhouse.io/v1/boards/{board}/jobs` para `sezzle,canonical`; detalhes apenas no mesmo caminho seguido de `/{id}`, para IDs recebidos.
- `api.ashbyhq.com/posting-api/job-board/{board}` para `ascertain,canals,infisical,savvy,careers.mural,sardine`.
- Sem juntar com o lote Brasil, sem credenciais, dados privados, redirecionamentos ou retentativa. Cache, guard e pausas existentes. Compare pelo [mesmo critério de utilidade](fontes.md#como-comparar-os-lotes).

## Próximas candidatas (não habilitadas)

- **[Trustly](https://www.trustly.com/careers)**
  - **Motivo para acompanhar:** Fintech sueca; o [Ashby](https://jobs.ashbyhq.com/trustly) mostra engenharia no Brasil, inclusive posições com restrições específicas.
  - **Próximo passo:** O site corporativo também aponta para Lever; comparar escopo por região e manter apenas um board por anúncio.
- **[Belvo](https://belvo.com/careers/)**
  - **Motivo para acompanhar:** Open finance na América Latina; o [Ashby](https://jobs.ashbyhq.com/belvo) já apresentou engenharia com Brasil entre os locais.
  - **Próximo passo:** Monitorar engenharia de software; dados e vagas de produto sem implementação não entram automaticamente.
- **[Sourcegraph](https://sourcegraph.com/jobs)**
  - **Motivo para acompanhar:** Ferramentas para desenvolvedores; a página indica Greenhouse `sourcegraph91`.
  - **Próximo passo:** Conferir vagas elegíveis ao Brasil por cargo; não inferir do modelo distribuído.
- **[Zapier](https://zapier.com/jobs)**
  - **Motivo para acompanhar:** Automação de produto; carreira remota com [board Ashby](https://jobs.ashbyhq.com/zapier).
  - **Próximo passo:** Validar recortes por vaga e termos antes de incluir.
- **[Mashgin](https://www.mashgin.com/careers)**
  - **Motivo para acompanhar:** Produto de checkout; [anúncio de Full Stack remoto em Curitiba](https://jobs.lever.co/mashgin/f82e7b37-9e91-416e-97b6-64449ab28f48).
  - **Próximo passo:** Avaliar a [API de listagem do Lever](https://github.com/lever/postings-api) e disponibilidade de data, sem substituir pela data de coleta.
- **[CarOnSale](https://www.caronsale.com/en/careers)**
  - **Motivo para acompanhar:** Marketplace automotivo, produto fora de fintech. O [exemplo de backend remoto no Brasil](https://job-boards.eu.greenhouse.io/caronsale/jobs/4949286101) pede 8+ anos e menciona contrato freelance.
  - **Próximo passo:** Observação manual na trilha sênior. Confirmar regime e presença no portal; o host europeu não faz parte deste piloto.
- **[dLocal](https://www.dlocal.com/careers/)**
  - **Motivo para acompanhar:** Fintech uruguaia com operações no Brasil.
  - **Próximo passo:** O portal indicou transição para Nodi; confirmar se existe uma API pública apropriada, sem reutilizar URLs antigas do Lever.
- **[PostHog](https://posthog.com/careers)**
  - **Motivo para acompanhar:** Produto de analytics, código aberto e equipe remota; boa pista para engenharia voltada ao produto.
  - **Próximo passo:** Portal próprio, sem vínculo confirmado com um dos adaptadores atuais; consulta manual por região.
- **[Nango](https://nango.dev/careers/)**
  - **Motivo para acompanhar:** Ferramenta para desenvolvedores e integrações B2B; o portal liga ao Ashby [`Nango`](https://jobs.ashbyhq.com/Nango). Os exemplos revisados foram Developer Relations remoto limitado aos EUA e Product Engineer híbrido em São Francisco. A política da empresa descreve equipe remota global, não uma vaga contratável no Brasil.
  - **Próximo passo:** **Acompanhar sem ativar.** O [termo da Nango](https://nango.dev/terms) é do produto, não uma licença de extração. Confirmar escopo da vaga e o slug exato documentado no endpoint antes de testar; na API pública, só `isListed: true` e `publishedAt` como última publicação. Candidato a ocupar a posição de `canals` num futuro rodízio, só após evidência por vaga de Brasil remoto; não se junta a nenhum lote nem entra na allowlist agora.
- **[Speechify](https://speechify.com/careers/)**
  - **Motivo para acompanhar:** Produto de áudio; [exemplo de engenharia com Curitiba no título](https://job-boards.greenhouse.io/speechify/jobs/5974753004).
  - **Próximo passo:** Confirmar escopo geográfico e termos do board antes de ativar.

## Não automatizar por enquanto

Os anúncios abaixo ajudam na busca manual. As cláusulas de coleta dos respectivos sites ou serviços são restritivas; falta verificar se há permissão independente para o uso do board hospedado no provedor. A existência de um link público não resolve isso.

- **[CharterUP](https://www.charterup.com/careers/)**
  - **Pista:** [Full Stack Brasil](https://job-boards.greenhouse.io/charterup/jobs/5507053008).
  - **Restrição revisada:** [Termos](https://www.charterup.com/terms-and-conditions/): restrição a extração programática dos serviços.
- **[Clipbook](https://clipbook.com/careers)**
  - **Pista:** [Founding Software Engineer com Brasil](https://jobs.ashbyhq.com/clipbook/a83afbff-3d1e-466e-8c1c-302dceb136e8).
  - **Restrição revisada:** [Termos](https://clipbook.com/termsofservice): restrições a mineração e coleta automatizada do site.
- **[Flex](https://www.flex.one/)**
  - **Pista:** [Backend remoto no Brasil](https://jobs.ashbyhq.com/flex/ac9526c7-8a63-4fb3-bea4-0cd3cad7a288).
  - **Restrição revisada:** [Termos](https://www.flex.one/legal-items/terms-of-service): acesso automatizado ao site requer permissão.
- **[Moxie](https://www.joinmoxie.com/careers)**
  - **Pista:** [Product Engineer, Backend, LATAM](https://jobs.ashbyhq.com/Moxie/f3ae34b7-132f-4249-b642-4d063f5e08d1).
  - **Restrição revisada:** [Termos](https://www.joinmoxie.com/terms-of-use): restrição a robôs e acesso automático ao site.
- **[Oden Technologies](https://oden.io/careers/)**
  - **Pista:** [Full Stack com Brasil ou Argentina](https://jobs.ashbyhq.com/oden-technologies/f8d10d29-fa1a-4a00-8d65-bfe4f3d97b49).
  - **Restrição revisada:** [Termos](https://oden.io/terms-of-use/): restrições a scraping, robôs e mineração.
- **[Podium](https://www.podium.com/careers)**
  - **Pista:** [Engenharia de produto remota no Brasil](https://job-boards.greenhouse.io/podium81/jobs/8214820).
  - **Restrição revisada:** [Termos](https://legal.podium.com/): uso automatizado dos serviços sujeito a regras específicas.
- **[Runpod](https://www.runpod.io/careers)**
  - **Pista:** Empresa de infraestrutura com equipe remota; condições variam por vaga.
  - **Restrição revisada:** [Termos](https://www.runpod.io/legal/terms-of-service): restrições a coleta automatizada do site.
- **[Grafana Labs](https://grafana.com/careers/)**
  - **Pista:** Engenharia de plataforma distribuída.
  - **Restrição revisada:** [Termos](https://grafana.com/legal/terms/): restrições a scraping e indexação dos serviços e do site.

### Trilhas complementares

- **.NET por consultorias nearshore, separadas de produto próprio:** [CodeRoad](https://job-boards.greenhouse.io/coderoad/jobs/4377865009), [Nortal/Nearsure](https://job-boards.greenhouse.io/nearsure) e [Truelogic](https://jobs.ashbyhq.com/truelogic/fd49f0c7-396e-4179-8a4e-427b1ce851fb) já anunciaram C#/.NET para LATAM. Verificar se é vaga de projeto aberto ou apenas banco de talentos e confirmar a contratação no Brasil. Não fazem parte do lote.
- **Remote-first sem evidência suficiente para priorizar Brasil:** [n8n](https://n8n.io/careers/), [Linear](https://linear.app/careers) e [Render](https://render.com/careers) têm produto próprio e indicam o Ashby. Rever a geografia das vagas quando houver uma pista concreta; no caso da n8n, o portal destaca Europa, Reino Unido e alguns locais nos EUA.
- **Diversidade por rodízio, não por volume:** VTEX e Olist são pistas de e-commerce, QuintoAndar de proptech, Ascertain de saúde, Arcotech de educação, Salvy de telecom, Canals de software para distribuidores/logística, Infisical e Nango de ferramentas para desenvolvedores, RD Station de SaaS B2B. Isso não confirma vaga aberta nem autoriza adicionar boards. A prioridade continua sendo produto direto, stack e geografia.

Para continuar a expansão sem prejudicar a cobertura, validar lotes separadamente. Só mudar o conjunto ativo depois de conferir as contagens, o guard e o detalhe em anúncios reais; não misturar listas nem aumentar o orçamento para compensar um lote vazio.
