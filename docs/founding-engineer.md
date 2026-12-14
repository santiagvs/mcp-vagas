# Encontrar a primeira ou segunda contratação de engenharia

Há duas buscas diferentes: **uma vaga anunciada** e **uma conversa com quem ainda não publicou vaga**. Use links públicos para as duas. Não trate uma conversa como vaga aberta, “stealth” como prova de que o time é pequeno, nem o título “Founding Engineer” como promessa de equity.

## Pistas verificadas em 11/12/2026

| Pista | O que vale confirmar |
| --- | --- |
| [StaysUp / AgentBus](https://news.ycombinator.com/item?id=50742258) | O anúncio original descreve uma equipe pequena, trabalho remoto com duas horas de sobreposição com a Europa Central e contrato ou tempo integral. Comece pelo [projeto público](https://github.com/StaysUp/agentbus) e use o canal indicado pelo anúncio. Não informa ordem de contratação nem confirma o Brasil. |
| [Clipbook](https://clipbook.com/careers) | A página da empresa lista Founding Senior Software Engineer para EUA/LATAM; o anúncio indexado mencionava o Brasil. [Adam Joseph](https://clipbook.com/about) é o fundador e CEO. Há engenheiros no time; o título não indica contratação nº 1 ou 2. Consulta manual, conforme o [registro de fontes](fontes-internacionais.md#não-automatizar-por-enquanto). |
| [BuildQ](https://buildq.ai/careers/founding-engineer) | O anúncio diz que o time de engenharia já tem duas pessoas. Interessante se três também servir; confirmar contratação a partir do Brasil. [Dylan Goss](https://buildq.ai/company) é o CTO. |
| [Stealth brasileira no Hacker News](https://news.ycombinator.com/item?id=50840520) | Busca **sócio técnico**, não oferece salário claro e declara um concurso com prêmio. A identidade dos fundadores e a participação não são públicas; não recomendar envio de código, credenciais ou trabalho de produção antes de verificar empresa, pessoas, regras e propriedade intelectual. |
| [Moreta](https://moretapay.com/careers/backend-engineer-payments-647080f9) | Empresa pequena de pagamentos; a vaga de backend consultada lista EUA, Canadá, Japão e Tailândia. **Não priorizar para o Brasil**, mesmo como exemplo de contratação inicial. |

O anúncio de Founding Engineer da Sierra Studio para supply chain aparecia em resultados de busca, mas o [link do anúncio no Ashby](https://jobs.ashbyhq.com/sierra-studio/475c1ad3-9023-43cc-a5b5-56dfa08c321c) devolveu 404. Acompanhe o [portal da Sierra](https://sierra.studio/jobs); não trate esse anúncio como aberto.

## Fundadores para conhecer antes da vaga

O [Demo Day do Latitud](https://reveal.latitud.com/) reúne fundadores pre-seed e oferece um canal público para pedir apresentação. Não confirmei vaga, tamanho da engenharia nem possibilidade de contratação no Brasil:

- **Leonardo Vieira — [Marti](https://reveal.latitud.com/companies/marti):** software de atendimento e receita para pequenos negócios. Boa conversa para quem gosta de produto e de trabalhar perto de clientes.
- **Bruno Cesar — Pandora:** perfil no Demo Day menciona sua experiência em pagamentos no Brasil. Conversa para explorar backend/fintech; não inferir stack ou vaga.
- **João Davi Souza Nascimento — [Supersonic Labs](https://reveal.latitud.com/companies/supersonic-labs):** modelos que rodam em hardware local. Pista para quem quer trabalhar em software de infraestrutura e produto técnico.

Em **Curitiba**, use a [agenda do Vale do Pinhão](https://valedopinhao.com.br/) e procure as próximas edições do *Business Round*, os finalistas do [Pitch Vale do Pinhão](https://curitiba.pr.gov.br/noticias/pitch-vale-do-pinhao-premia-startups-e-fortalece-ecossistema-de-inovacao-de-curitiba/84472) e encontros do Sebrae/PR. Comece por finalistas com protótipo ou primeiros clientes, não só pelos vencedores. O [YC Co-Founder Matching](https://www.ycombinator.com/cofounder-matching) é outra trilha, **só se a pessoa quiser sociedade**, não um substituto de emprego remunerado.

**Clustter:** pista manual para investigar com os fundadores. Sem board documentado para automatizar, nem confirmação de vaga aberta, ordem da contratação ou possibilidade de trabalhar a partir de Curitiba. Confirme identidade, canal público e condições antes de tratar como oportunidade.

## Rotina e triagem

- Acompanhe o [Who is hiring? do Hacker News](https://news.ycombinator.com/item?id=50716606), [YC Startup Jobs](https://www.ycombinator.com/jobs), demo days e páginas dos próprios fundadores. Busque `first engineering hire`, `founding engineer`, `engineer #2` e `technical co-founder` separadamente. Não descarte um bom lead de relacionamento por ter mais de sete dias: reconfirme seu estado antes de entrar em contato.
- Em um contato inicial, pergunte: **quantas pessoas escrevem código hoje, incluindo fundadores e consultorias?** Seria a primeira contratação fora do time fundador, a segunda pessoa na engenharia ou uma contratação para um time já montado?
- Confirme remuneração em dinheiro, contratação a partir do Brasil, horário, autonomia sobre produto e termos de equity. Se for sociedade, separe participação, vesting, dedicação e risco de caixa de um contrato de trabalho. Use apenas canais profissionais publicados; não envie mensagens em lote.
- Uma abertura pode ser: “Vi que vocês estão construindo [produto] para [cliente]. Estou buscando ser uma das duas primeiras contratações de engenharia, com responsabilidade do produto à produção. Vocês já têm alguém tocando engenharia com os fundadores? Aqui vai um exemplo do que eu já construí: [link].”

## O que o MCP cobre

`search_jobs` aceita `{"founding_only":true,"limit":10}`. Se essa busca iniciar a atualização, o Greenhouse prioriza títulos explícitos e reserva parte dos mesmos cinco detalhes para investigar um título adjacente. Sobre cache aquecido, o filtro não força atualização; confira `cache_intent`, `details_partial` e `coverage_partial` para interpretar um resultado vazio.

`founding_signal` indica `title_only` ou uma afirmação explícita do anúncio (`ad_says_first`, `ad_says_second`), não uma verificação independente. Nem “early engineering hire” nem a falta de descrição provam ordem de contratação. Confirme com os fundadores o que se está contando e se a posição ainda existe. O MCP não importa contatos ou anúncios desta pesquisa e não ativa consultas no Hacker News, YC, Latitud ou LinkedIn.

As vagas de contratação inicial geograficamente compatíveis aparecem em `ambitious`; as que precisam de confirmação ficam em `location_review`, mesmo com sinal de Founding. Uma empresa desta trilha é uma pista de relacionamento, não uma vaga aberta.
