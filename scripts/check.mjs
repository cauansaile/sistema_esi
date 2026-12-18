import { readFile, access } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const required=['index.html','dashboard.html','alunos.html','cadastro-aluno.html',
  'financeiro.html','notas.html','responsaveis.html','equipe.html','escolas.html','convite.html','nova-escola.html','css/style.css','css/fase2.css','js/app.js','vercel.json'];
const errors=[];
for(const file of required){
 try {await access(path.join(root,file));}catch{errors.push(`Ausente: ${file}`)}
}
for(const file of required.filter(f=>f.endsWith('.html')||f.endsWith('.js'))){
 try {
  const text=await readFile(path.join(root,file),'utf8');
  if(/sb_secret_[a-zA-Z0-9_-]+/.test(text))errors.push(`Chave secreta detectada em ${file}`);
  if(file.endsWith('.html') && !text.includes('js/config.js'))errors.push(`Config ausente em ${file}`);
 }catch{}
}
try{
 const app=await readFile(path.join(root,'js/app.js'),'utf8');
 if(!app.includes(".eq('school_id',school_id)"))errors.push('Consultas sem filtro explícito de escola.');
 if(!app.includes('if(!activeSchoolId)'))errors.push('Seleção explícita de escola ausente.');
 if(!app.includes('esi_student_directory'))errors.push('Diretório minimizado de alunos ausente.');
 if(!app.includes('esi_invite_accept'))errors.push('Aceitação de convite ausente.');
}catch{}
if(errors.length){
 console.error('Falhas de verificação:\n- '+errors.join('\n- '));process.exitCode=1;
}else console.log('Verificações estáticas concluídas. Atenção: isto NÃO substitui testes RLS reais.');
