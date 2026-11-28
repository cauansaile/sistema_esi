# Sistema ESI — Fase 1 prática

Esta entrega é um **pacote de atualização**, pensado para ser mesclado com o seu repositório `cauansaile/sistema_esi`, sem apagar os alunos cadastrados no Supabase e sem substituir o seu CSS personalizado.

**Nenhum acesso a seu Supabase/Vercel ou banco real foi efetuado. Nenhum SQL de produção foi executado.** Não comercialize este protótipo até concluir testes de isolamento e a Fase 2 (permissões por função).

## O que mudou

1. `index.html`: remove credenciais de demonstração obsoletas.
2. `js/app.js`: seleciona explicitamente uma escola e filtra todas as leituras por `school_id`; quando a conta tem dois vínculos, bloqueia o carregamento até existir o seletor (Fase 2). RLS continua obrigatória.
3. `scripts/build.mjs` + `package.json` + `vercel.json`: geram `dist/`, único diretório público; arquivos SQL, docs e backups não são publicados.
4. Configurações Supabase da Vercel por ambiente: `ESI_SUPABASE_URL` e `ESI_SUPABASE_PUBLISHABLE_KEY` (somente credenciais públicas).
5. Cabeçalhos web e CSP. A CSP permite `cdn.jsdelivr.net`, Google Fonts e `*.supabase.co`; ajuste se usar domínio de API customizado.
6. SQL versionado de auditoria aditiva e relatórios SQL somente leitura.
7. Teste automático do build e roteiro para testar isolamento em homologação.

## PARTE A — Aplicar os arquivos localmente

1. Abra seu repositório **existente** `sistema_esi` no VS Code. Faça um backup local da pasta. Não exclua `.git`.
2. No terminal do VS Code, crie uma branch de trabalho, **antes de copiar**:

   ```bash
   git checkout main
   git pull origin main
   git checkout -b fase1-preparacao
   ```

3. Extraia o ZIP **de atualizações**. Copie seu conteúdo DIRETAMENTE para dentro da raiz `sistema_esi/`, não crie uma pasta extra. Aceite substituir somente `index.html` e `js/app.js` **depois de conferir se fez alterações próprias neles**. Se fez, mescle as diferenças manualmente. Não há `css/style.css` no ZIP de atualização.
4. O arquivo local `js/config.js` deve permanecer funcionando para o Live Server. Ele não precisa mais estar no Git. Se estiver versionado, execute:

   ```bash
   git rm --cached js/config.js
   ```

   Esse comando remove o arquivo apenas do índice Git (não apaga a cópia local). A regra `.gitignore` evita novos commits acidentais. **Nunca use `git rm js/config.js` sem `--cached`.**
5. Confira se já possui Node.js 20 ou superior:

   ```bash
   node --version
   npm run check
   npm test
   ```

6. **Não execute `npm run build` sem as duas variáveis de ambiente.** Na Vercel elas serão fornecidas automaticamente.
7. Salve a branch e envie para o GitHub:

   ```bash
   git add -A
   git commit -m "Fase 1: preparacao SaaS, auditoria e build seguro"
   git push -u origin fase1-preparacao
   ```

## PARTE B — Criar um banco para testes

1. Abra Supabase > **New project** e crie `sistema-esi-homologacao`, separado do projeto que hoje guarda os alunos. NÃO reutilize o banco de produção.
2. Na homologação, abra SQL Editor > New query. Execute `database/schema.sql` **do repositório original**, que cria as tabelas e uma escola de exemplo. Isso deve ser feito **somente em um projeto vazio de testes**.
3. Execute `database/setup/00_permissoes_homologacao.sql` na homologação.
4. Execute `database/auditoria/01_diagnostico_somente_leitura.sql`. O primeiro SELECT (tabelas sem RLS) deve retornar zero linhas, e a verificação de inconsistências deve retornar 0 e 0.
5. Execute `database/migracoes/20261123_01_registro_auditoria.sql` na HOMOLOGAÇÃO.
6. Crie dois usuários de testes em Authentication > Users. No SQL Editor, crie uma segunda escola fictícia:

   ```sql
   INSERT INTO public.schools(name) VALUES ('Escola Teste B') RETURNING id;
   ```

7. Consulte os UUIDs das duas escolas, se necessário:

   ```sql
   SELECT id, name FROM public.schools;
   ```

8. Vincule o usuário A apenas à escola A e o usuário B apenas à escola B (substitua os UUIDs):

   ```sql
   INSERT INTO public.memberships(school_id,user_id,role)
   VALUES ('UUID_ESCOLA_A','UUID_USUARIO_A','admin'),
          ('UUID_ESCOLA_B','UUID_USUARIO_B','admin');
   ```

9. Com o sistema publicado em homologação, cadastre registros FICTÍCIOS para as escolas A e B.
10. Use `database/tests/01_checagem_rls_manual.sql` substituindo UUID do usuário A e da escola B. Resultado esperado: 0 nas quatro consultas. Repita invertendo A/B.
11. Execute a auditoria novamente e confira o log no SQL Editor:

    ```sql
    SELECT occurred_at, school_id, entity_name, action
    FROM app_private.audit_events
    ORDER BY occurred_at DESC LIMIT 20;
    ```

    Nenhum nome, nota ou contato pessoal deve estar no log. Teste também cadastros e login com o usuário A e o usuário B.

## PARTE C — Publicação de homologação na Vercel

1. No projeto da Vercel conectado ao GitHub, abra **Settings > Environment Variables**.
2. Cadastre **duas variáveis para o ambiente Preview** (não Production):

   | Name | Value |
   |---|---|
   | `ESI_SUPABASE_URL` | Project URL da **homologação**, `https://...supabase.co` |
   | `ESI_SUPABASE_PUBLISHABLE_KEY` | Chave `sb_publishable_...` da homologação |

3. Faça um deploy da branch `fase1-preparacao` como **Preview**. Se já tiver uma preview criada antes das variáveis, clique em **Redeploy**.
4. O `vercel.json` define Build Command `node scripts/build.mjs` e Output Directory `dist`. Deixe Framework Preset como **Other**. Não altere a Root Directory: deve apontar para a pasta onde está `index.html` e `package.json` (normalmente `./`). Se já havia overrides manuais de build/output, remova-os ou alinhe com os valores do `vercel.json`.
5. Abra a URL de Preview, faça login com um usuário de **homologação** e teste o cadastro e a separação dos dados. O build interrompe a publicação quando as variáveis estão ausentes ou incorretas; isso é intencional.

## PARTE D — Backup e ativação controlada em produção

**Somente depois de os testes de homologação passarem:**

1. Leia `docs/ROTINA_BACKUP_E_LGPD.md`. Faça backup recuperável do Supabase de produção e defina a estratégia de restauração. **Não copie dados reais para homologação.**
2. Execute `database/auditoria/01_diagnostico_somente_leitura.sql` no **Supabase de produção** e registre os resultados.
3. Compare o banco real com o `schema.sql`; pode haver mudanças manuais desde sua criação. Não reexecute `database/schema.sql` em produção.
4. Com backup e aprovação, execute **somente** `database/migracoes/20261123_01_registro_auditoria.sql` no SQL Editor de produção. É aditivo; cria log privado e triggers. O log é para operações FUTURAS e não importa mudanças históricas.
5. No projeto da Vercel, crie as mesmas variáveis para o ambiente **Production**, mas com a URL e chave publicável do Supabase **de produção**. **Não** use as chaves da homologação.
6. Se estiver tudo validado, integre a branch em `main`:

   ```bash
   git checkout main
   git pull origin main
   git merge --no-ff fase1-preparacao
   git push origin main
   ```

7. Na Vercel, abra **Deployments** e confira Ready na nova implantação de produção. Teste login, consulta e cadastro existentes. Caso a CSP bloqueie algum serviço externo adicional, ajuste `vercel.json` conscientemente e redeploy.

## Recuperação / reversão

- Se o frontend novo falhar, restaure a implantação Vercel anterior (Rollback) ou reverta o commit Git, verificando a configuração do projeto.
- Se os triggers causarem falha em gravações, execute em SQL Editor `database/migracoes/20261123_01_desativar_triggers_se_necessario.sql` após avaliação técnica. Isso apenas desativa os triggers; não elimina logs, usuários ou estudantes.
- Jamais apagar dados ou reexecutar o schema antigo para corrigir problemas.

## Próxima fase — ainda não implementada

- Cadastro automático de escolas; seletor para contas com múltiplos vínculos; permissões efetivas de diretor, secretaria, professores e financeiro; políticas RLS específicas por operação; convites; backend de assinaturas, Asaas e webhooks.
- LGPD integral, governança de dados, contratos e testes de segurança independentes ainda são necessários antes de comercializar.
