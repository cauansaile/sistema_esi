# Sistema ESI — Auditoria técnica inicial (Fase 1)

## Base examinada

Arquivos do `sistema-esi-nuvem.zip` disponibilizado no projeto: `database/schema.sql`, `js/app.js`, sete páginas HTML, `css/style.css` e `README.txt`.

**Limitação:** o repositório GitHub e o Supabase real do usuário não foram acessados. A versão enviada aqui é uma atualização para mesclar com o repositório atual, que pode conter mudanças posteriores (por exemplo, a cor do fundo).

## Encontrado / ação nesta entrega

| Área | Achado | Ação nesta entrega |
|---|---|---|
| Login | `index.html` ainda exibia usuário e senha de demonstração apesar do login real por Supabase | Removido texto incorreto |
| Isolamento visual | `loadData()` buscava todos os dados visíveis por RLS, sem filtro de escola. `currentSchool()` pegava apenas um vínculo arbitrário | Consultas agora usam `.eq('school_id', school_id)` e bloqueiam seleção implícita se houver dois vínculos |
| Segurança de dados | `schema.sql` usa RLS e `school_id`, com trigger para evitar notas/pagamentos de outras escolas | Mantido; diagnóstico SQL de concessões, políticas e referências cruzadas |
| Permissões | Políticas `FOR ALL` por pertinência à escola; não há permissões de professor/secretaria/financeiro | **Pendente Fase 2**. NÃO habilitar cadastro público de escolas/funcionários |
| Logs | Não havia trilha de operações escolares | SQL aditivo de auditoria de IDs/ações, em esquema privado |
| Publicação | Projeto estático poderia expor SQL e documentação se publicado sem build específico | Build em `dist/` permite publicar só HTML, CSS e JS necessários |
| Configuração | `js/config.js` era versionado como arquivo fixo | Build gera arquivo público por ambiente; local permanece fora do Git |
| Segurança web | Sem cabeçalhos explícitos no pacote-base | CSP, anti-frame, no-sniff, referrer, HSTS e política de permissões |
| Backup | Não havia procedimento documentado | Manual de backup e ensaio de restauração antes de produção |
| Testes | Não existiam testes automatizados no pacote | Teste estático/build e roteiro SQL de verificação por escola |
| Desempenho | Supabase pode limitar o número de linhas retornadas, e `loadData` usa todas para o dashboard | **Pendente**: paginação e agregações no servidor para escala |
| PII | Responsáveis armazenados junto do aluno; sem retenção/fluxo de titulares | **Pendente**: modelagem e revisão LGPD com profissionais habilitados |

## Observações de risco

1. O filtro de escola no navegador é **defesa complementar**, não protege dados sozinho. **RLS é obrigatória** e precisa ser testada usando identidades reais.
2. Tratar usuários com múltiplos vínculos como erro é proposital nesta fase. O seletor será implementado na Fase 2.
3. O log privado contém IDs de usuários e registros; ainda é dado pessoal/pseudonimizado. Necessita controle de retenção, acesso e tratamento adequado.
4. O SQL é aditivo, mas qualquer migração em produção requer backup recuperável, revisão e teste prévio.
5. O pacote NÃO implementa cadastro de escolas, cobrança recorrente, autorizações por função ou adequação jurídica integral à LGPD.
