# Rotina de backup e proteção de dados — versão inicial

## Backup antes de QUALQUER mudança em produção

**Nenhum backup foi criado automaticamente por esta entrega.** O projeto Supabase real não está conectado a este ambiente.

### Quando o Supabase tiver backup gerenciado habilitado

1. Abra Supabase > projeto de produção > Database > Backups.
2. Confirme que existe um backup recente e, **principalmente**, que há um método testado de recuperação.
3. Considere a retenção e o RPO/RTO adequados ao contrato com as escolas; recursos dependem do plano contratado.

### Para um projeto sem backup gerenciado — exportação lógica via CLI

1. Instale a Supabase CLI (documentação oficial) e tenha Docker disponível se o comando exigir.
2. No terminal do projeto, faça `supabase init` caso ainda não exista `supabase/config.toml`.
3. Faça `supabase login` e `supabase link --project-ref SEU_PROJECT_REF_DE_PRODUCAO`.
4. Crie uma pasta `backups` local FORA do Git. O `.gitignore` já protege `backups/`.
5. Gere o esquema:

   `supabase db dump --remote -f backups/esi_esquema.sql`

6. Gere os dados das tabelas de aplicação:

   `supabase db dump --remote --data-only --use-copy -f backups/esi_dados.sql`

7. Confira se os arquivos não estão vazios. **Proteja-os com criptografia**, acesso mínimo e uma cópia separada segura; não envie para GitHub, Vercel, chats ou e-mail.

**Limitação crítica:** a exportação padrão da CLI exclui schemas gerenciados, incluindo `auth` e `storage`. Por si só, os comandos acima **NÃO constituem backup completo e restaurável do projeto Supabase**, inclusive usuários de autenticação. Para produção com dados de alunos, faça um plano de recuperação abrangente e ensaie uma restauração para outro projeto, incluindo Auth e arquivos, antes de atender escolas reais. A documentação atual da Supabase recomenda exportação regular e backup fora da plataforma para planos gratuitos.

## Homologação

- Não copiar dados reais de alunos para testes. Criar apenas cadastros fictícios.
- Exigir projeto Supabase diferente do projeto de produção.
- Restringir o acesso à URL de homologação e não publicá-la em materiais comerciais.
- Testar recuperação com dados fictícios e registrar o resultado em local privado.

## Rotina operacional proposta (a validar)

| Frequência | Atividade |
|---|---|
| Antes de migração | Backup, diagnóstico RLS e plano de reversão |
| Semanal | Revisão de erros, alertas e permissões dos funcionários |
| Mensal | Ensaio de restauração, revisão de usuários, atualização de dependências |
| Em incidentes | Isolar evento, preservar evidências, informar imediatamente o responsável de privacidade e a escola controladora |

## LGPD — pendências explícitas

- Definir e formalizar papéis de controlador/operador com cada escola.
- Contrato de tratamento de dados, finalidade, base legal e minimização por campo.
- Definir retenção e descarte de registros, logs e backups.
- Procedimentos para solicitações dos titulares, exportação, correção e eliminação quando cabível.
- Política de acesso para suporte, auditoria de privilégios e gestão de incidentes.
- Avaliar impacto e transferências internacionais de dados.
- Revisar com assessoria jurídica e segurança antes da comercialização.

Referências oficiais: https://supabase.com/docs/guides/platform/backups e https://supabase.com/docs/guides/deployment/managing-environments
