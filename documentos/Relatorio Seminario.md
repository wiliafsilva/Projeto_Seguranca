# 1. INTRODUÇÃO

As aplicações Web estão presentes em quase todos os serviços digitais atuais, como lojas virtuais, bancos, sistemas acadêmicos e redes sociais. Por ficarem expostas à internet, qualquer pessoa pode interagir com elas, inclusive quem tem intenção de atacá-las. Por esse motivo, a segurança de aplicações Web é um dos temas mais relevantes da área de Segurança da Informação.

Este seminário investiga um problema que está na raiz de muitas falhas de segurança em aplicações Web: a confiança indevida nas entradas do usuário. O navegador é um ambiente controlado por quem o utiliza, e tudo o que sai dele, como campos de formulário, campos ocultos, parâmetros da URL e cookies, pode ser lido e alterado antes de chegar ao servidor. Quando o servidor aceita esses dados sem verificá-los, um atacante consegue mudar preços, acessar dados de outras pessoas ou executar ações que não deveria.

O tema merece ser estudado porque essas falhas são frequentes e aparecem nas listas das vulnerabilidades mais críticas do mundo, como o OWASP Top 10. Além disso, costumam ser fáceis de explorar e, ao mesmo tempo, graves, pois podem causar prejuízo financeiro, vazamento de dados pessoais e comprometimento de sistemas inteiros.

Para tornar o estudo concreto, a equipe desenvolveu a Loja Lab, uma loja virtual fictícia em duas versões, uma com falhas inseridas de propósito e outra com essas falhas corrigidas. Ao longo deste relatório são apresentados os conceitos envolvidos, as quatro falhas estudadas, os riscos associados e as medidas de proteção correspondentes.

# 2. OBJETIVOS

## 2.1 Objetivo geral

Compreender e demonstrar como a confiança indevida nas entradas do usuário compromete a segurança de uma aplicação Web, apresentando os riscos envolvidos e as medidas de proteção adequadas.

## 2.2 Objetivos específicos

- Explicar a arquitetura de uma aplicação Web e o conceito de fronteira de confiança.
- Reproduzir, em ambiente controlado, quatro falhas comuns: manipulação de campo oculto, validação apenas no cliente, referência direta insegura a objeto (IDOR) e atribuição em massa.
- Avaliar o impacto de cada falha para usuários e organizações.
- Implementar e verificar as correções, relacionando cada medida de proteção ao risco correspondente.

# 3. FUNDAMENTAÇÃO TEÓRICA

Uma aplicação Web segue o modelo cliente-servidor, com comunicação pelo protocolo HTTP ou por sua versão criptografada, o HTTPS. O cliente (navegador) exibe as páginas e envia as requisições, executando HTML, CSS e JavaScript, e é controlado pelo usuário. O servidor recebe as requisições, aplica as regras de negócio e responde, executando, neste trabalho, código PHP e consultas a um banco de dados MySQL, sendo controlado pela organização.

O ponto central é a fronteira de confiança: tudo o que ocorre no cliente pode ser manipulado pelo usuário, enquanto apenas o que ocorre no servidor está sob controle da organização. A consequência prática é direta: esconder um valor com CSS ou validá-lo apenas com JavaScript melhora a experiência de uso, mas não constitui mecanismo de segurança.

Toda requisição HTTP pode carregar dados controlados pelo usuário, como parâmetros na URL, corpo de requisições POST (incluindo campos ocultos), cookies e cabeçalhos. Com um proxy de interceptação, esses valores podem ser alterados antes de a requisição chegar ao servidor. O campo HTML do tipo hidden, por exemplo, não aparece na tela, mas está no código-fonte e é enviado normalmente com o formulário, podendo ser visualizado e alterado por qualquer usuário. Da mesma forma, atributos como min, max e required, bem como validações feitas em JavaScript, são ignorados por quem envia a requisição diretamente ao servidor.

As vulnerabilidades deste trabalho são classificadas pelo CWE (Common Weakness Enumeration), um catálogo internacional de fraquezas de software, e relacionadas ao OWASP Top 10:2025, referência das falhas mais críticas em aplicações Web. A Tabela 1 resume as quatro falhas estudadas.

Tabela: Falhas estudadas e sua classificação. Fonte: elaborada pela equipe (2026).

| # | Vulnerabilidade | CWE | OWASP Top 10:2025 |
|---|---|---|---|
| C1 | Manipulação de campo oculto | CWE-472 | A06 Insecure Design |
| C2 | Validação apenas no cliente | CWE-602, CWE-20 | A06 Insecure Design |
| C3 | Referência direta insegura a objeto (IDOR) | CWE-639 | A01 Broken Access Control |
| C4 | Atribuição em massa | CWE-915 | A01 Broken Access Control |

# 4. DESENVOLVIMENTO DO TEMA

## 4.1 Ambiente do laboratório

Para demonstrar o problema de forma controlada, a equipe desenvolveu a Loja Lab, uma loja virtual fictícia em duas versões: uma com as quatro falhas inseridas de propósito e outra com as mesmas falhas corrigidas. O mesmo ataque é aplicado às duas versões, o que torna visível tanto o impacto de cada falha quanto a eficácia da correção. A Figura 1 apresenta a arquitetura do laboratório.

![Arquitetura do laboratório Loja Lab. Fonte: elaborada pela equipe (2026).](../evidencias/diagrama-laboratorio.png)

Todo o laboratório é executado no computador da equipe. O servidor Web utiliza PHP 8.3 com Apache, em contêiner Docker, e disponibiliza as duas versões da loja na porta 8000. O banco de dados utiliza MySQL 8.0, também em contêiner, com dois bancos separados. A porta está vinculada apenas ao endereço local, de modo que nenhum outro computador da rede acessa a loja, e todos os dados são fictícios. As ferramentas utilizadas foram o navegador e suas ferramentas de desenvolvedor, o Burp Suite Community, para interceptar e alterar as requisições, e o comando curl, para enviar requisições diretamente ao servidor.

## 4.2 Falha C1: alteração do preço em campo oculto

Na página do produto Notebook Pro 14, de preço R$ 2.499,90, o valor estava armazenado em um campo oculto do formulário, visível no código-fonte, conforme a Figura 2.

![Preço do produto enviado ao navegador em um campo oculto.](../evidencias/C1/C1-01-codigo-fonte-hidden.png)

Ao acionar a compra, a requisição foi interceptada no Burp Suite e o valor do parâmetro preco foi alterado de 2499.90 para 0.01 (Figura 3). Na versão vulnerável, o servidor aceitou o valor recebido e registrou o pedido por R$ 0,01 (Figura 4).

![Requisição de compra alterada no Burp Suite: preço modificado para 0.01.](../evidencias/C1/C1-03-burp-alterada.png)

![Versão vulnerável: pedido registrado por R$ 0,01.](../evidencias/C1/C1-04-vulneravel-pedido.png)

Na versão segura, o formulário não envia mais o preço, e o servidor o obtém do banco de dados a partir do identificador do produto. Mesmo acrescentando o parâmetro preco à requisição, o servidor o ignora, e o pedido foi registrado pelo valor correto, de R$ 2.499,90 (Figura 5).

![Versão segura: preço correto, obtido do banco de dados.](../evidencias/C1/C1-07-segura-pedido.png)

## 4.3 Falha C2: validação apenas no cliente

O limite de 1 a 5 unidades por compra existia apenas no HTML e em JavaScript. Pelo navegador, o valor -10 é bloqueado (Figura 6). A requisição foi então enviada diretamente ao servidor, com o parâmetro quantidade igual a -10.

![O navegador bloqueia a quantidade inválida (validação no cliente).](../evidencias/C2/C2-01-navegador-bloqueia.png)

Na versão vulnerável, o pedido foi registrado com total negativo, de R$ -899,00 (Figura 7), e o estoque do produto aumentou de 50 para 60 unidades, pois a quantidade negativa foi subtraída do estoque. Na versão segura, a mesma requisição é recusada pelo servidor, com resposta HTTP 400 (Figura 8).

![Versão vulnerável: pedido com total negativo.](../evidencias/C2/C2-03-vulneravel-pedido.png)

![Versão segura: compra recusada pelo servidor.](../evidencias/C2/C2-07-segura-recusa.png)

## 4.4 Falha C3: acesso ao pedido de outro cliente (IDOR)

A página de detalhes do pedido é aberta por meio do número presente na URL, como pedido.php?id=1. Na versão vulnerável, o servidor não confere se o pedido pertence ao usuário autenticado. Ao substituir id=1 por id=2 na URL, a cliente Ana acessou o pedido de outro cliente, com nome, e-mail, CPF e endereço (Figura 9).

![Versão vulnerável: dados pessoais de outro cliente expostos ao alterar o número na URL.](../evidencias/C3/C3-03-vulneravel-outro-cliente.png)

Na versão segura, a consulta exige que o pedido pertença ao usuário autenticado. A mesma URL retorna a mensagem "Pedido não encontrado", com resposta HTTP 404, idêntica à de um pedido inexistente, para não revelar quais identificadores existem (Figura 10).

![Versão segura: acesso negado ao pedido de outro cliente.](../evidencias/C3/C3-04-segura-nao-encontrado.png)

## 4.5 Falha C4: elevação para administrador (atribuição em massa)

O formulário "Meus dados" apresenta apenas os campos nome, e-mail e endereço. Na versão vulnerável, o servidor grava qualquer campo recebido que corresponda a uma coluna da tabela de usuários. Ao interceptar a requisição e acrescentar o campo perfil com o valor admin (Figura 11), a cliente comum passou a ter perfil de administradora e acessou o painel administrativo, com o faturamento e os CPFs de todos os clientes (Figura 12).

![Requisição de "Meus dados" com o campo adicional perfil igual a admin.](../evidencias/C4/C4-02-burp-perfil-admin.png)

![Versão vulnerável: cliente promovida a administradora, com acesso aos dados de todos.](../evidencias/C4/C4-03-vulneravel-painel.png)

Na versão segura, apenas os campos nome, e-mail e endereço são aceitos, e o campo perfil é ignorado. O ataque não tem efeito e o painel permanece inacessível para a cliente (Figura 13).

![Versão segura: cliente permanece sem acesso ao painel administrativo.](../evidencias/C4/C4-05-segura-negado.png)

## 4.6 Monitoramento

Além de bloquear os ataques, a versão segura registra no log do servidor cada tentativa suspeita, atendendo à prática de monitoramento (Figura 14). Esse registro permite detectar comportamentos maliciosos e investigar incidentes.

![Tentativas de ataque registradas pela versão segura.](../evidencias/logs/logs-01-segura.png)

A Tabela 2 sintetiza os resultados dos quatro cenários nas duas versões.

Tabela: Síntese dos resultados nas duas versões. Fonte: elaborada pela equipe (2026).

| Cenário | Versão vulnerável | Versão segura |
|---|---|---|
| C1 (preço) | Pedido por R$ 0,01 | Pedido por R$ 2.499,90 |
| C2 (quantidade) | Total R$ -899,00; estoque alterado | Recusa (HTTP 400) |
| C3 (pedido alheio) | Expõe CPF e endereço de outro cliente | Pedido não encontrado (HTTP 404) |
| C4 (administrador) | Acesso ao painel administrativo | Acesso negado (HTTP 403) |

# 5. RISCOS, AMEAÇAS E IMPACTOS NA SEGURANÇA

Os quatro cenários confirmam a ideia central do trabalho: o que vem do navegador está sob controle do usuário e não pode ser considerado confiável. Em todos eles, a página parecia correta para um usuário comum, e a falha só se manifestou para quem alterou a requisição.

Cada falha afeta um ou mais princípios da segurança da informação. A falha C1 (preço) e a falha C2 (quantidade) comprometem a integridade, pois permitem registrar pedidos com valores e quantidades inválidos, com impacto financeiro direto para a organização. A falha C3 (IDOR) compromete a confidencialidade, ao expor dados pessoais de clientes, o que configura risco de vazamento e de sanções previstas na Lei Geral de Proteção de Dados. A falha C4 (atribuição em massa) é a mais grave, pois compromete os três princípios ao conceder controle administrativo a um usuário comum, permitindo ler, alterar e apagar dados de todos os clientes.

Em termos de probabilidade, todas as falhas são de fácil exploração: bastam o navegador, um proxy de interceptação como o Burp Suite ou o comando curl, sem necessidade de conhecimento avançado. A combinação de alta probabilidade e alto impacto torna essas vulnerabilidades especialmente perigosas. É importante observar ainda que o uso de HTTPS não evitaria nenhum dos casos, pois a criptografia protege os dados em trânsito, enquanto a alteração é feita pelo próprio usuário antes do envio.

# 6. MEDIDAS DE PREVENÇÃO, PROTEÇÃO E MITIGAÇÃO

As correções aplicadas à versão segura seguem um princípio comum: o servidor não deve confiar no cliente. Cada medida está relacionada diretamente ao risco correspondente.

Para a falha C1, o preço passou a ser obtido do banco de dados a partir do identificador do produto, e o formulário não envia mais esse valor, o que elimina a possibilidade de o usuário alterá-lo. Para a falha C2, a quantidade passou a ser validada no servidor, com verificação de tipo e de intervalo, além da conferência de estoque, o que impede valores negativos ou acima do limite. Para a falha C3, a consulta ao pedido passou a exigir que o registro pertença ao usuário autenticado, aplicando o controle de acesso por objeto e impedindo o acesso a dados de terceiros. Para a falha C4, adotou-se uma lista de campos permitidos, de modo que apenas nome, e-mail e endereço possam ser alterados, impedindo a elevação de privilégio.

Como medidas gerais de proteção e mitigação, recomenda-se validar todas as entradas no servidor com lista de permitidos, obter valores sensíveis diretamente do servidor, verificar a autorização em cada acesso a recurso, aceitar apenas os campos esperados em cada operação e registrar as tentativas suspeitas em log, para permitir a detecção e a investigação de incidentes. Essas práticas, combinadas, reduzem de forma significativa a superfície de ataque da aplicação.

# 7. CONCLUSÃO

Este seminário teve como objetivo compreender e demonstrar como a confiança indevida nas entradas do usuário compromete a segurança de uma aplicação Web. Por meio da Loja Lab, foram reproduzidas quatro falhas comuns e verificadas as respectivas correções, aplicando o mesmo ataque às versões vulnerável e segura.

Os resultados mostraram que as falhas são fáceis de explorar e, ao mesmo tempo, graves, pois comprometem a confidencialidade, a integridade e a disponibilidade da informação, com impacto financeiro, vazamento de dados pessoais e elevação de privilégio. As correções, por outro lado, mostraram-se simples e eficazes, exigindo poucas linhas de código e seguindo todas o mesmo princípio de não confiar no cliente.

Conclui-se que a segurança de uma aplicação Web não pode depender da interface. Campos ocultos, limites no HTML e telas que escondem opções apenas organizam a experiência de uso, enquanto a proteção efetiva está em validar e autorizar cada requisição no servidor. Como desafio atual e perspectiva futura, destaca-se a importância de ampliar esse tipo de verificação para outras classes de vulnerabilidade, como injeção de SQL e Cross-Site Scripting, e de adotar testes de segurança periódicos seguindo guias reconhecidos, como o OWASP Web Security Testing Guide.

%%REFERENCIAS%%
