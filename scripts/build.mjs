import { cp, mkdir, rm, writeFile, readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const output = path.join(root, 'dist');
const url = (process.env.ESI_SUPABASE_URL || '').trim().replace(/\/+$/, '');
const key = (process.env.ESI_SUPABASE_PUBLISHABLE_KEY || '').trim();

if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/i.test(url)) {
  console.error('Build interrompido: configure ESI_SUPABASE_URL com a Project URL do Supabase.');
  process.exit(1);
}
if (!/^(sb_publishable_[a-zA-Z0-9_-]+|eyJ[a-zA-Z0-9._-]+)$/.test(key)) {
  console.error('Build interrompido: informe a chave PUBLISHABLE/ANON em ESI_SUPABASE_PUBLISHABLE_KEY.');
  process.exit(1);
}

const pages = [
  'index.html', 'dashboard.html', 'alunos.html', 'cadastro-aluno.html',
  'financeiro.html', 'notas.html', 'responsaveis.html',
  'equipe.html', 'escolas.html', 'convite.html', 'nova-escola.html'
];

// Lista explícita evita expor schema.sql, documentos, backups ou arquivos .env no site.
await rm(output, { recursive: true, force: true });
await mkdir(path.join(output, 'css'), { recursive: true });
await mkdir(path.join(output, 'js'), { recursive: true });
for (const file of pages) {
  const html = await readFile(path.join(root, file), 'utf8');
  await writeFile(path.join(output, file), html);
}
await cp(path.join(root, 'css/style.css'), path.join(output, 'css/style.css'));
await cp(path.join(root, 'css/fase2.css'), path.join(output, 'css/fase2.css'));
await cp(path.join(root, 'js/app.js'), path.join(output, 'js/app.js'));
await writeFile(path.join(output, 'js/config.js'),
  `// Arquivo público gerado automaticamente. NÃO coloque chave secreta aqui.\n` +
  `window.ESI_SUPABASE_URL = ${JSON.stringify(url)};\n` +
  `window.ESI_SUPABASE_ANON_KEY = ${JSON.stringify(key)};\n`
);
console.log('Build estático concluído em dist/: 11 páginas, CSS e JS. SQL/documentos não publicados.');
