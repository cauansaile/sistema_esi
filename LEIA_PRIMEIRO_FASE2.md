# Sistema ESI — Fase 2: multi-escolas, permissões e convites (piloto)

**Entrega de atualização para o repositório `cauansaile/sistema_esi`**, baseada na Fase 1; NÃO é um projeto novo. O ZIP contém **somente arquivos novos/alterados**, para não substituir seu `css/style.css`, seus dados nem seus HTMLs existentes.

## O que está implementado

- **Seleção explícita de escola** para a mesma conta com mais de um vínculo (não compartilha dados entre escolas).
- **Cargos**: `director` (direção), `secretary` (secretaria), `teacher` (professor), `finance` (financeiro). Cargos antigos `admin` e `staff` passam a `director` e `secretary`.
- **Políticas RLS novas por operação**, restringindo alunos, notas e financeiro. Nenhuma tabela escolar recebe UPDATE/DELETE direto pelo navegador nesta versão.
- **Lista mínima de alunos** (`id`, `name`, `classroom`) para financeiro e professores; contatos de responsáveis não são entregues a esses cargos na consulta específica.
- **Turmas atribuídas a professores**, associadas ao texto do campo `classroom`. A direção gerencia as turmas em Equipe e acessos.
- **Convites**: direção cria link de uso único válido por 7 dias, vinculado ao e-mail confirmado do destinatário, pode visualizar o status e revogar convites. **O convite não é enviado por e-mail automaticamente:** a direção copia e envia o link por canal seguro.
- **Equipe**: alterar cargo, suspender/reativar contas, atribuir turmas. Não se permite suspender a própria conta nem remover o último diretor ativo.
- **Criação de escola em piloto** por usuário de e-mail confirmado e sem vínculo; **desativada por padrão** no banco, a ser habilitada APENAS na homologação, antes de existir cobrança.
- Mantém o build de `dist/` da Fase 1, sem publicar SQL, documentação ou backups.

**NÃO incluído nesta fase:** Asaas, planos e assinaturas, envio automático de e-mails, turmas/disciplinas completas, revisão jurídica/adequação integral à LGPD, auditoria integral de alterações de equipe, ferramenta de recuperação de usuários. Não é um SaaS comercial pronto para lançar.

## Matriz básica de acesso

| Cargo | Alunos e responsáveis | Notas | Financeiro | Equipe |
|---|---|---|---|---|
| Direção | Ver/cadastrar | Ver/lançar | Ver/lançar | Gerenciar |
| Secretaria | Ver/cadastrar | Ver | Sem acesso | Sem acesso |
| Professor(a) | Somente diretório mínimo dos alunos das turmas atribuídas | Ver/lançar nas turmas atribuídas | Sem acesso | Sem acesso |
| Financeiro | Somente diretório mínimo para identificar alunos | Sem acesso | Ver/lançar | Sem acesso |

**Proteção real = SQL/RLS; ocultar links no HTML não é uma proteção.** Os privilégios na tabela limitam atualização e exclusão, independentemente do cargo. Não confunda a tabela `payments` (mensalidades internas da escola) com a assinatura comercial futura do Sistema ESI.

---

## PARTE A — Preparar os arquivos sem mudar a produção

1. No VS Code abra seu repositório `sistema_esi` e confirme que sua `main` atual funciona na produção. Faça cópia local e tenha backup recuperável do banco.
2. Abra o terminal e crie uma branch NOVA, mantendo a produção intacta:

   ```powershell
   git checkout main
   git pull --ff-only origin main
   git checkout -b fase2-multiescolas
   ```

3. Extraia `sistema-esi-fase2-atualizacoes.zip`. **Copie o CONTEÚDO do ZIP para a raiz `sistema_esi/`**, não uma pasta aninhada. Serão adicionados `equipe.html`, `escolas.html`, `convite.html`, `nova-escola.html`, `css/fase2.css`, SQL e este guia. Serão substituídos `js/app.js`, `scripts/build.mjs`, `scripts/check.mjs`, `tests/build.test.mjs` e `package.json`. **Se personalizou esses arquivos desde a Fase 1, compare e mescle alterações antes de substituir.** O arquivo `css/style.css` NÃO está incluído. Não altere `js/config.js` nem o `vercel.json` da Fase 1.
4. Verifique tudo antes de registrar o commit:

   ```powershell
   node --version
   npm run check
   npm test
   git status
   ```

5. Envie a branch sem publicar na `main`:

   ```powershell
   git add -A
   git commit -m "Fase 2: escolas, perfis e convites"
   git push -u origin fase2-multiescolas
   ```

6. No projeto existente da Vercel, confira `Settings > Environment Variables`: **Preview aponta SOMENTE para o Supabase de homologação**. Production continua apontando para o banco original. Em `Deployments`, abra a implantação Preview da branch `fase2-multiescolas` e confira se ela está `Ready`. Se a Preview já existia antes das variáveis, faça Redeploy da Preview. Verifique no console do navegador: `window.ESI_SUPABASE_URL` deve ser a URL da homologação.

**Não use a branch `main` para testar esta fase.**

## PARTE B — Aplicar a migração APENAS na homologação

1. Abra **Supabase → sistema-esi-homologacao**. Certifique-se de estar no projeto de TESTES.
2. Abra `database/migracoes/20261215_02_multi_escolas_permissoes.sql` no VS Code; copie o **conteúdo** completo (`Ctrl+A`, `Ctrl+C`).
3. No Supabase vá em `SQL Editor > New query`; cole o SQL e execute **uma vez**. Ele inicia com `BEGIN;` e termina com `COMMIT;`. Se o Supabase alertar sobre alterações destrutivas, isso ocorre porque o script substitui as policies antigas e alguns grants. **Não é uma permissão para executá-lo em produção sem testes.**
4. Verifique o resultado da consulta:

   ```sql
   SELECT version, applied_at FROM app_private.schema_change_log
   WHERE version='20261215_02_multi_escolas_permissoes';
   ```

5. Execute individualmente as consultas de `database/tests/02_verificacao_fase2.sql`. Não deve haver nenhuma das 7 tabelas sem RLS; policies antigas `..._access` `FOR ALL` precisam ter desaparecido; não pode haver privilégios diretos UPDATE/DELETE para `authenticated`.
6. A migração modifica os cargos existentes na HOMOLOGAÇÃO: `admin` vira `director`, `staff` vira `secretary`. Não altera nem apaga os alunos já existentes.

**Ordem importante:** como o JS antigo usa consultas amplas, **aplique o SQL na homologação antes de começar os testes no novo frontend**. A migração e o novo frontend devem ser testados como conjunto. Não aplique o SQL em produção neste momento.

## PARTE C — Testes com duas escolas e papéis

1. Use as duas escolas e os usuários A/B já criados na Fase 1; entre na Preview com ambos, um de cada vez. Se sua conta estiver nas duas escolas, o sistema abrirá `escolas.html` para você escolher uma instituição. O seletor também fica no topo das páginas.
2. Como Diretor da escola A, acesse **Equipe e acessos**, informe o e-mail de um usuário de testes e o cargo `Professor(a)`; clique em **Criar convite**. Copie o link gerado com **Copiar link** e envie-o ao e-mail de teste por um canal privado. O link contém um token sigiloso e de uso único.
3. Abra o convite em um perfil anônimo ou outro navegador. Entre com o **mesmo e-mail** do convite; se a conta ainda não existir, clique em **Criar conta**, confirme o e-mail na caixa postal e abra o link novamente. No Supabase de homologação, configure `Authentication > URL Configuration > Redirect URLs` para permitir o endereço de Preview da Vercel e a página `convite.html`; use a URL indicada no seu próprio deploy. Depois clique em **Aceitar convite com esta conta**.
4. Volte à **Equipe e acessos** como Diretor. Verifique se o professor aparece e clique em **Turmas**. Digite uma turma que exista exatamente no campo `Turma` dos alunos fictícios (ex.: `3º Ano A`). Sem turma associada, professor não deve visualizar alunos nem lançar notas.
5. Entre com o professor, confira que ele pode consultar o diretório mínimo de estudantes daquela turma via **Notas** e que não consegue abrir Financeiro ou acessar contatos dos responsáveis por uma requisição direta à tabela `students`.
6. Faça convite para cargo `Financeiro` e confira que vê pagamentos/despesas da sua escola, mas não tem acesso a notas, contatos ou contas da escola B.
7. Faça convite para `Secretaria` e confira que vê/cadastra alunos, consulta notas, mas não lança novas notas nem acessa Financeiro.
8. Revogue um convite de teste antes de ele ser aceito; ele deve passar a falhar. Suspenda um funcionário teste e verifique que ele deixa de acessar a escola. Reative somente se necessário.
9. Teste novamente o isolamento A/B: nenhum usuário da A pode ler registros da B. Execute `database/tests/03_isolamento_manual_homologacao.sql` **somente na homologação**, substituindo os UUIDs. Garanta que a escola B realmente tem registros fictícios — uma tabela vazia retornaria 0 mesmo sem proteção.
10. Teste um usuário de e-mail confirmado sem vínculo. A página `nova-escola.html` deve informar que o cadastro não está habilitado por padrão. Para **habilitar somente a homologação**, se quiser testar o provisionamento:

   ```sql
   UPDATE app_private.feature_flags
   SET enabled=true
   WHERE flag='school_self_signup';
   ```

   Entre na Preview com um terceiro usuário confirmado e sem vínculo. Acesse `nova-escola.html` e crie uma escola fictícia C. Ao fim, desative a funcionalidade na homologação:

   ```sql
   UPDATE app_private.feature_flags
   SET enabled=false
   WHERE flag='school_self_signup';
   ```

11. Teste a expiração, reuso e confirmação de e-mail do convite. Opcionalmente, verifique os registros de auditoria da Fase 1. As funções de equipe ainda não registram auditoria administrativa completa; isso é uma pendência para um release comercial.

**Se algum teste falhar, pare na homologação e NÃO publique em produção.** A execução do SQL Editor como `postgres` não demonstra isolamento porque esse papel contorna RLS; simule o papel `authenticated` e o UUID real do usuário ou teste com duas sessões autenticadas.

## PARTE D — Produção (somente após aprovação explícita dos testes)

1. Tenha **backup recuperável** do Supabase de produção (incluindo plano para `auth` e Storage, se usados) e um procedimento de restauração testado. Não cole dados reais de alunos na homologação.
2. Execute o diagnóstico `database/auditoria/01_diagnostico_somente_leitura.sql` e compare o banco real com o schema de origem e a migração Fase 1.
3. Planeje uma janela de manutenção: **o SQL restringe permissões do frontend antigo** e deve ser coordenado com a publicação do novo frontend. Em produção, `admin` vira `director` e `staff` vira `secretary`; revise o impacto de cargos antes de aplicar.
4. Somente depois de validar a homologação, execute `database/migracoes/20261215_02_multi_escolas_permissoes.sql` **no Supabase de PRODUÇÃO**. NÃO execute `database/schema.sql` novamente.
5. Faça merge de `fase2-multiescolas` para `main`, após uma última verificação:

   ```powershell
   git checkout main
   git pull --ff-only origin main
   git merge --no-ff fase2-multiescolas
   npm run check
   npm test
   git push origin main
   ```

6. Em **Vercel > Deployments**, confira Production `Ready`, abra o site e verifique `window.ESI_SUPABASE_URL` no Console para confirmar o banco de produção. Teste login, consulta, cadastro e equipe sem criar dados fictícios de alunos reais.
7. Mantenha o flag `school_self_signup` **false em produção** até integrar contratação, cobrança recorrente, antifraude e fluxos comerciais na fase posterior.

**Se a implantação ou permissão falhar:** não tente reaplicar `schema.sql`, não desative RLS e não publique chaves `sb_secret_`. Rollback do frontend da Vercel não desfaz as mudanças SQL; poderá ser necessária uma correção aditiva ou uma restauração cuidadosamente planejada, em janela de manutenção.

## Segurança e privacidade — limites conhecidos

- O banco é compartilhado e segregado por escola (`school_id`); funções `SECURITY DEFINER` possuem validações explícitas do usuário e escola, mas precisam de testes independentes contra acesso cruzado e escalada de privilégio.
- O portal de funcionários ainda é um piloto: disparo de convite é manual, sem envio automático. O token é apresentado apenas uma vez, armazenado em hash SHA-256 e expirado após 7 dias.
- As permissões de UPDATE/DELETE direto são negadas nesta versão; a direção administra papéis e turmas somente por RPCs específicas.
- O Supabase Auth precisa de confirmação de e-mail e uma configuração de URLs de redirecionamento segura; domínios de Preview também devem ser permitidos antes de fazer testes de inscrição.
- Mantenha ambientes separados e nunca use dados reais de crianças na homologação. LGPD exige contratos, base legal, políticas de retenção, atendimento a titulares, medidas operacionais, resposta a incidentes e avaliação de segurança contínua.
- Funções e políticas de banco que usam SECURITY DEFINER devem ser auditadas. Esta atualização não foi submetida a pentest e não deve ser comercializada até testes de segurança independentes.
