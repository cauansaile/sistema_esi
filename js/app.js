// Em produção, js/config.js é GERADO por scripts/build.mjs usando variáveis públicas da Vercel.
// No Live Server local, mantenha seu arquivo js/config.js local (ignorado no Git).
const esiStyle=document.createElement('link');esiStyle.rel='stylesheet';esiStyle.href='css/fase2.css';document.head.appendChild(esiStyle);
const client = window.supabase?.createClient(window.ESI_SUPABASE_URL || "", window.ESI_SUPABASE_ANON_KEY || "");
let cloudData = {students:[],payments:[],expenses:[],grades:[]};
let memberships=[], activeSchoolId=null, activeRole=null, activeSchoolName='';
const getData = () => cloudData;
const fmtDate = s => s ? String(s).split('-').reverse().join('/') : '—';
const configured = () => Boolean(window.ESI_SUPABASE_URL && window.ESI_SUPABASE_ANON_KEY && !window.ESI_SUPABASE_URL.includes('SEU-PROJETO'));
const showError = e => { console.error(e); let el=document.querySelector('#cloud-alert');if(!el){el=document.createElement('p');el.id='cloud-alert';el.className='cloud-alert';document.querySelector('.page-content, .login-card, main')?.prepend(el);}if(el)el.textContent='Erro ao acessar a nuvem: '+(e?.message||String(e)); };
const roleNames={director:'Direção',secretary:'Secretaria',teacher:'Professor(a)',finance:'Financeiro'};
const can = what => {
  const roles={dashboard:['director','secretary','teacher','finance'],
    alunos:['director','secretary'],responsaveis:['director','secretary'],
    cadastro:['director','secretary'],financeiro:['director','finance'],
    notas:['director','secretary','teacher'],equipe:['director'],escolas:['director','secretary','teacher','finance']};
  return (roles[what]||[]).includes(activeRole);
};
async function loadMemberships(){
  const {data:{user},error:userError}=await client.auth.getUser();
  if(userError||!user)throw userError||Error('Faça login novamente.');
  const {data,error}=await client.from('memberships').select('school_id,role,active').eq('user_id',user.id).eq('active',true);
  if(error)throw error;
  const list=data||[];
  if(!list.length){memberships=[];return;}
  const {data:schools,error:schoolError}=await client.from('schools').select('id,name').in('id',list.map(m=>m.school_id));
  if(schoolError)throw schoolError;
  const byId=new Map((schools||[]).map(s=>[s.id,s.name]));
  memberships=list.filter(m=>byId.has(m.school_id)).map(m=>({...m,name:byId.get(m.school_id)}));
  if(!memberships.length)throw Error('Não há uma escola acessível para este usuário.');
  const key='esi_active_school_'+user.id;
  let selected=sessionStorage.getItem(key);
  if(memberships.length===1)selected=memberships[0].school_id;
  const match=memberships.find(m=>m.school_id===selected);
  if(match){ activeSchoolId=match.school_id;activeRole=match.role;activeSchoolName=match.name;sessionStorage.setItem(key,selected); }
  else { activeSchoolId=null;activeRole=null;activeSchoolName='';sessionStorage.removeItem(key); }
}
async function setSchool(schoolId){
  const {data:{user}}=await client.auth.getUser();
  if(!user||!memberships.some(m=>m.school_id===schoolId))throw Error('Escola não autorizada.');
  sessionStorage.setItem('esi_active_school_'+user.id,schoolId);
  location.href='dashboard.html';
}
async function currentSchool(){
  if(!activeSchoolId)throw Error('Selecione uma escola antes de continuar.');
  return activeSchoolId;
}
async function loadData(){
  const school_id=await currentSchool();
  const fullStudents=['director','secretary'].includes(activeRole);
  let students=[];
  if(fullStudents){
    const {data,error}=await client.from('students').select('*').eq('school_id',school_id).order('created_at',{ascending:true});
    if(error)throw error; students=data||[];
  }else{
    const {data,error}=await client.rpc('esi_student_directory',{p_school:school_id});
    if(error)throw error; students=data||[];
  }
  const queries=[];
  if(['director','finance'].includes(activeRole)){
    queries.push(['payments',client.from('payments').select('*').eq('school_id',school_id).order('created_at',{ascending:true})]);
    queries.push(['expenses',client.from('expenses').select('*').eq('school_id',school_id).order('created_at',{ascending:true})]);
  }
  if(['director','secretary','teacher'].includes(activeRole)){
    queries.push(['grades',client.from('grades').select('*').eq('school_id',school_id).order('created_at',{ascending:true})]);
  }
  const results=await Promise.all(queries.map(q=>q[1]));
  const tableData={payments:[],expenses:[],grades:[]};
  queries.forEach(([name],index)=>{if(results[index].error)throw results[index].error;tableData[name]=results[index].data||[];});
  const names=new Map(students.map(s=>[s.id,s.name]));
  cloudData={
    students:students.map(s=>({...s,guardian:s.guardian_name||'Acesso restrito',relation:s.guardian_relation||'',phone:s.guardian_phone||'',email:s.guardian_email||''})),
    payments:tableData.payments.map(p=>({...p,student:names.get(p.student_id)||'Aluno não localizado',due:fmtDate(p.due_date),value:Number(p.amount),status:p.status==='paid'?'Pago':'Pendente'})),
    expenses:tableData.expenses.map(p=>({...p,due:fmtDate(p.due_date),value:Number(p.amount)})),
    grades:tableData.grades.map(g=>({...g,student:names.get(g.student_id)||'Aluno não localizado',classroom:students.find(s=>s.id===g.student_id)?.classroom||'—',grade:Number(g.score)}))
  };
}
const money = n => n.toLocaleString("pt-BR",{style:"currency",currency:"BRL"});
const initials = name => name.split(" ").filter(Boolean).slice(0,2).map(x=>x[0]).join("").toUpperCase();
const esc = value => String(value ?? "").replace(/[&<>"']/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const statusClass = status => status==="Pago"||status==="Ativo"?"status-paid":"status-pending";

async function requireAuth(){
  if(!configured())throw new Error('Configure js/config.js com a URL e a chave publicável do Supabase.');
  const {data:{session},error}=await client.auth.getSession();
  if(error)throw error;
  if(!session){location.replace('index.html');return false;}
  return true;
}
function setupLogin(){
  const form=document.querySelector('#login-form');if(!form)return;
  if(!configured()){document.querySelector('#login-error').textContent='Configure js/config.js antes de entrar.';return;}
  client.auth.getSession().then(({data})=>{if(data.session)location.replace('dashboard.html')});
  form.addEventListener('submit',async e=>{
    e.preventDefault();const btn=form.querySelector('button[type=submit]');btn.disabled=true;
    const email=document.querySelector('#username').value.trim(),password=document.querySelector('#password').value;
    const {error}=await client.auth.signInWithPassword({email,password});
    btn.disabled=false;
    if(error)document.querySelector('#login-error').textContent='Não foi possível entrar: '+error.message;
    else location.replace('dashboard.html');
  });
}
function setupShell(){
  const page=document.body.dataset.page;
  document.querySelector(`[data-nav="${page}"]`)?.classList.add('active');
  document.querySelector('#logout')?.addEventListener('click',async()=>{
    const {data:{user}}=await client.auth.getUser();
    if(user)sessionStorage.removeItem('esi_active_school_'+user.id);
    await client.auth.signOut();location.href='index.html';
  });
  const sidebar=document.querySelector('#sidebar'),overlay=document.querySelector('#sidebar-overlay');
  document.querySelector('#menu-toggle')?.addEventListener('click',()=>{sidebar.classList.toggle('open');overlay.classList.toggle('show');});
  overlay?.addEventListener('click',()=>{sidebar.classList.remove('open');overlay.classList.remove('show');});
  const mainNav=sidebar?.querySelector('.side-nav');
  if(mainNav && !mainNav.querySelector('[data-nav="equipe"]'))
    mainNav.insertAdjacentHTML('beforeend','<a href="equipe.html" data-nav="equipe"><span>♧</span> Equipe e acessos</a>');
  document.querySelectorAll('[data-nav]').forEach(a=>{if(!can(a.dataset.nav))a.hidden=true;});
  document.querySelectorAll('.quick-actions a[href]').forEach(a=>{
    const target={'cadastro-aluno.html':'cadastro','financeiro.html':'financeiro','notas.html':'notas'}[a.getAttribute('href')];
    if(target&&!can(target))a.hidden=true;
  });
  const mini=document.querySelector('.user-mini');
  if(mini)mini.querySelector('div:last-child').innerHTML=`<strong>${esc(roleNames[activeRole]||'Funcionário')}</strong><small>${esc(activeSchoolName)}</small>`;
  const holder=document.querySelector('.topbar-right');
  if(holder){
    const select=document.createElement('select');select.id='esi-school-select';select.title='Escola ativa';
    select.setAttribute('aria-label','Selecionar escola');
    select.innerHTML=memberships.map(m=>`<option value="${esc(m.school_id)}" ${m.school_id===activeSchoolId?'selected':''}>${esc(m.name)}</option>`).join('');
    select.addEventListener('change',()=>setSchool(select.value).catch(showError));
    holder.prepend(select);
  }
}
function person(name){return `<span class="person-cell"><span class="person-avatar">${esc(initials(name))}</span>${esc(name)}</span>`;}
function renderDashboard(){
  const d=getData(), received=d.payments.filter(p=>p.status==="Pago").reduce((s,p)=>s+p.value,0), open=d.payments.filter(p=>p.status==="Pendente").reduce((s,p)=>s+p.value,0), expenses=d.expenses.reduce((s,p)=>s+p.value,0), avg=d.grades.length?d.grades.reduce((s,g)=>s+g.grade,0)/d.grades.length:0;
  document.querySelector("#stat-students").textContent=d.students.length;
  document.querySelector("#stat-receivable").textContent=money(open);
  document.querySelector("#stat-payable").textContent=money(expenses);
  document.querySelector("#stat-average").textContent=avg.toFixed(1).replace(".",",");
  document.querySelector("#grade-ring-value").textContent=avg.toFixed(1).replace(".",",");
  document.querySelector("#grade-count").textContent=`${d.grades.length} avaliações`;
  document.querySelector("#grade-students").textContent=new Set(d.grades.map(g=>g.student)).size;
  document.querySelector("#grade-progress").style.width=`${Math.min(100,avg*10)}%`;
  document.querySelector("#recent-students").innerHTML=d.students.slice(-5).reverse().map(s=>`<tr><td>${person(s.name)}</td><td>${esc(s.classroom)}</td><td>${esc(s.guardian)}</td><td><span class="status status-active">Ativo</span></td></tr>`).join("");
  drawChart(received,open,expenses);
}
function drawChart(received,open,expenses){
  const canvas=document.querySelector("#finance-chart");if(!canvas)return;
  const ctx=canvas.getContext("2d"),w=canvas.clientWidth,h=canvas.clientHeight,ratio=window.devicePixelRatio||1;
  canvas.width=w*ratio;canvas.height=h*ratio;ctx.scale(ratio,ratio);ctx.clearRect(0,0,w,h);
  const max=Math.max(received+open,expenses,1000)*1.18, base=h-30, top=16, chartH=base-top;
  ctx.font="10px DM Sans";ctx.fillStyle="#929cad";ctx.strokeStyle="#edf0f5";ctx.lineWidth=1;
  for(let i=0;i<=4;i++){let y=top+chartH*i/4;ctx.beginPath();ctx.moveTo(34,y);ctx.lineTo(w-8,y);ctx.stroke();ctx.fillText(i===0?"":(max*(1-i/4)/1000).toFixed(0)+"k",2,y+3);}
  const groups=[{label:"Recebimentos",values:[received,open],colors:["#776be0","#b8b1f3"]},{label:"Despesas",values:[expenses],colors:["#e4a45c"]}];
  const centers=[w*.34,w*.72], barW=Math.min(36,w*.11);
  groups.forEach((g,i)=>{let total=g.values.reduce((a,b)=>a+b,0),x=centers[i]-(g.values.length*barW+(g.values.length-1)*7)/2;g.values.forEach((v,j)=>{let bh=v/max*chartH;ctx.fillStyle=g.colors[j];ctx.beginPath();ctx.roundRect(x+j*(barW+7),base-bh,barW,bh,5);ctx.fill();});ctx.fillStyle="#667286";ctx.textAlign="center";ctx.fillText(g.label,centers[i],h-8);});
}
function renderStudents(){
  const d=getData(), tbody=document.querySelector("#students-table");if(!tbody)return;
  const draw=()=>{let q=document.querySelector("#student-search").value.toLowerCase();let rows=d.students.filter(s=>[s.name,s.classroom,s.guardian].join(" ").toLowerCase().includes(q));tbody.innerHTML=rows.map(s=>`<tr><td>${person(s.name)}</td><td>${esc(s.classroom)}</td><td>${esc(s.guardian)}</td><td>${esc(s.phone)}</td><td><span class="status status-active">Ativo</span></td></tr>`).join("")||'<tr><td colspan="5">Nenhum aluno encontrado.</td></tr>';document.querySelector("#student-count").textContent=`Exibindo ${rows.length} de ${d.students.length} alunos`;};
  document.querySelector("#student-search").addEventListener("input",draw);draw();
}
function renderGuardians(){
  const d=getData(),tbody=document.querySelector("#guardians-table");if(!tbody)return;
  const draw=()=>{let q=document.querySelector("#guardian-search").value.toLowerCase();let rows=d.students.filter(s=>[s.guardian,s.name,s.phone,s.email].join(" ").toLowerCase().includes(q));tbody.innerHTML=rows.map(s=>`<tr><td>${person(s.guardian)}</td><td>${esc(s.name)}</td><td>${esc(s.relation||"—")}</td><td>${esc(s.phone)}</td><td>${esc(s.email||"—")}</td></tr>`).join("")||'<tr><td colspan="5">Nenhum responsável encontrado.</td></tr>';document.querySelector("#guardian-total").textContent=`${rows.length} responsáveis`;};
  document.querySelector("#guardian-search").addEventListener("input",draw);draw();
}
function renderFinance(){
  const d=getData(),received=d.payments.filter(p=>p.status==="Pago").reduce((s,p)=>s+p.value,0),open=d.payments.filter(p=>p.status==="Pendente").reduce((s,p)=>s+p.value,0),expenses=d.expenses.reduce((s,p)=>s+p.value,0);
  document.querySelector("#total-received").textContent=money(received);document.querySelector("#total-open").textContent=money(open);document.querySelector("#total-expenses").textContent=money(expenses);
  const tbody=document.querySelector("#payments-table"),filter=document.querySelector("#payment-filter");
  const draw=()=>{let rows=d.payments.filter(p=>filter.value==="todos"||p.status===filter.value);tbody.innerHTML=rows.map(p=>`<tr><td>${person(p.student)}</td><td>${esc(p.description)}</td><td>${esc(p.due)}</td><td><strong>${money(p.value)}</strong></td><td><span class="status ${statusClass(p.status)}">${p.status}</span></td></tr>`).join("")||'<tr><td colspan="5">Nenhum pagamento encontrado.</td></tr>';};
  filter.addEventListener("change",draw);draw();
  document.querySelector("#expenses-table").innerHTML=d.expenses.map(p=>`<tr><td>${esc(p.description)}</td><td>${esc(p.category)}</td><td>${esc(p.due)}</td><td><strong>${money(p.value)}</strong></td></tr>`).join("");
}
function renderGrades(){
  const d=getData(),tbody=document.querySelector("#grades-table"),avg=d.grades.length?d.grades.reduce((s,g)=>s+g.grade,0)/d.grades.length:0;
  document.querySelector("#grades-average").textContent=avg.toFixed(1).replace(".",",");
  const draw=()=>{let q=document.querySelector("#grade-search").value.toLowerCase();let rows=d.grades.filter(g=>[g.student,g.subject,g.classroom].join(" ").toLowerCase().includes(q));tbody.innerHTML=rows.map(g=>`<tr><td>${person(g.student)}</td><td>${esc(g.classroom)}</td><td>${esc(g.subject)}</td><td><strong>${g.grade.toFixed(1).replace(".",",")}</strong></td><td><span class="status ${g.grade>=7?"status-paid":"status-pending"}">${g.grade>=7?"Aprovado":"Em recuperação"}</span></td></tr>`).join("")||'<tr><td colspan="5">Nenhuma nota encontrada.</td></tr>';};
  document.querySelector("#grade-search").addEventListener("input",draw);draw();
}
function setupStudentForm(){
 const form=document.querySelector('#student-form');if(!form)return;
 form.addEventListener('submit',async e=>{
  e.preventDefault();const btn=form.querySelector('button[type=submit]'),feedback=document.querySelector('#form-feedback');btn.disabled=true;feedback.textContent='Salvando na nuvem...';
  try{
   const school_id=await currentSchool();
   const payload={school_id,name:document.querySelector('#student-name').value.trim(),birth:document.querySelector('#student-birth').value||null,classroom:document.querySelector('#student-class').value.trim(),guardian_name:document.querySelector('#guardian-name').value.trim(),guardian_relation:document.querySelector('#guardian-relation').value,guardian_phone:document.querySelector('#guardian-phone').value.trim(),guardian_email:document.querySelector('#guardian-email').value.trim()||null};
   const {error}=await client.from('students').insert(payload);if(error)throw error;
   feedback.textContent='Aluno salvo na nuvem com sucesso!';form.reset();setTimeout(()=>location.href='alunos.html',700);
  }catch(err){feedback.textContent='Erro: '+err.message;}finally{btn.disabled=false;}
 });
}
function makeCloudForms(){
 const page=document.body.dataset.page;
 if(!['financeiro','notas'].includes(page))return;
 if(page==='notas' && activeRole==='secretary')return;
 const panel=document.createElement('article');panel.className='panel cloud-form-panel';
 if(page==='financeiro'){
  panel.innerHTML=`<h3>Adicionar lançamento</h3><form id="cloud-record-form" class="cloud-record-form"><label>Tipo<select name="kind"><option value="payment">Mensalidade / recebimento</option><option value="expense">Despesa</option></select></label><label class="student-field">Aluno<select name="student_id" id="record-student"></select></label><label>Descrição<input name="description" required maxlength="180"></label><label>Vencimento<input name="due_date" type="date" required></label><label>Valor (R$)<input name="amount" type="number" step="0.01" min="0.01" required></label><label class="payment-field">Status<select name="status"><option value="pending">Pendente</option><option value="paid">Pago</option></select></label><label class="expense-field" hidden>Categoria<input name="category" value="Geral"></label><button class="btn btn-primary" type="submit">Salvar na nuvem</button><p class="cloud-form-message" aria-live="polite"></p></form>`;
 }else{
  panel.innerHTML=`<h3>Lançar nota</h3><form id="cloud-record-form" class="cloud-record-form"><label>Aluno<select name="student_id" id="record-student" required></select></label><label>Disciplina<input name="subject" maxlength="120" required></label><label>Nota (0 a 10)<input name="score" type="number" min="0" max="10" step="0.1" required></label><button class="btn btn-primary" type="submit">Salvar nota</button><p class="cloud-form-message" aria-live="polite"></p></form>`;
 }
 document.querySelector('.page-content').prepend(panel);
 const select=panel.querySelector('#record-student');select.innerHTML='<option value="">Selecione o aluno</option>'+getData().students.map(s=>`<option value="${esc(s.id)}">${esc(s.name)}</option>`).join('');
 const form=panel.querySelector('form'),kind=form.elements.namedItem('kind');
 if(kind){const toggle=()=>{let expense=kind.value==='expense';panel.querySelector('.student-field').hidden=expense;panel.querySelector('.payment-field').hidden=expense;panel.querySelector('.expense-field').hidden=!expense;select.required=!expense;};kind.addEventListener('change',toggle);toggle();}
 form.addEventListener('submit',async e=>{
  e.preventDefault();const btn=form.querySelector('button'),msg=form.querySelector('.cloud-form-message');btn.disabled=true;msg.textContent='Salvando...';
  try{
   const school_id=await currentSchool(),v=Object.fromEntries(new FormData(form));let table,payload;
   if(page==='notas'){table='grades';payload={school_id,student_id:v.student_id,subject:v.subject.trim(),score:Number(v.score)};}
   else if(v.kind==='expense'){table='expenses';payload={school_id,description:v.description.trim(),category:v.category.trim()||'Geral',due_date:v.due_date,amount:Number(v.amount)};}
   else {if(!v.student_id)throw Error('Selecione um aluno.');table='payments';payload={school_id,student_id:v.student_id,description:v.description.trim(),due_date:v.due_date,amount:Number(v.amount),status:v.status};}
   const {error}=await client.from(table).insert(payload);if(error)throw error;
   await loadData();page==='notas'?renderGrades():renderFinance();form.reset();if(kind)kind.dispatchEvent(new Event('change'));msg.textContent='Registro salvo na nuvem!';
  }catch(err){msg.textContent='Erro: '+err.message;}finally{btn.disabled=false;}
 });
}
async function start(){
  setupLogin();const page=document.body.dataset.page;
  if(!page||page==='login')return;
  if(page==='convite'){await setupInvitePage();return;}
  try{
    if(!await requireAuth())return;
    await loadMemberships();
    if(page==='nova-escola') { if(memberships.length)location.replace('dashboard.html');else setupSchoolCreate();return; }
    if(!memberships.length){location.replace('nova-escola.html');return;}
    if(page==='escolas'){renderSchoolPicker();return;}
    if(!activeSchoolId){location.replace('escolas.html');return;}
    if(!can(page)){location.replace('dashboard.html');return;}
    setupShell();
    if(page==='equipe'){await setupTeamPage();return;}
    await loadData();
    if(page==='dashboard'){
      renderDashboard();
      if(activeRole!=='director'){
        const privateIds=activeRole==='finance'?['stat-average','grade-ring-value','grade-count','grade-students']:
          ['stat-receivable','stat-payable'];
        for(const id of privateIds){const el=document.getElementById(id);if(el)el.textContent='—';}
      }
      window.addEventListener('resize',()=>renderDashboard());
    }
    if(page==='alunos')renderStudents();
    if(page==='responsaveis')renderGuardians();
    if(page==='financeiro')renderFinance();
    if(page==='notas')renderGrades();
    if(page==='cadastro')setupStudentForm();
    makeCloudForms();
    document.addEventListener('visibilitychange',async()=>{
      if(document.hidden||page==='cadastro')return;
      try{
        await loadData();
        if(page==='dashboard')renderDashboard();
        if(page==='alunos')renderStudents();
        if(page==='responsaveis')renderGuardians();
        if(page==='financeiro')renderFinance();
        if(page==='notas')renderGrades();
      }catch(e){showError(e);}
    });
  }catch(err){showError(err);}
}

function renderSchoolPicker(){
  const container=document.getElementById('school-list');if(!container)return;
  container.innerHTML=memberships.map(m=>`<button class="school-choice" data-id="${esc(m.school_id)}"><strong>${esc(m.name)}</strong><small>${esc(roleNames[m.role]||m.role)}</small></button>`).join('');
  container.querySelectorAll('button').forEach(b=>b.addEventListener('click',()=>setSchool(b.dataset.id).catch(showError)));
  document.querySelector('#logout')?.addEventListener('click',async()=>{await client.auth.signOut();location.href='index.html';});
}

function setupSchoolCreate(){
  const form=document.querySelector('#school-form');
  if(!form)return;
  form.addEventListener('submit',async e=>{
    e.preventDefault();const msg=document.querySelector('#school-feedback'),button=form.querySelector('button');
    button.disabled=true;msg.textContent='Criando escola...';
    try{
      const {error}=await client.rpc('esi_school_create',{p_name:form.elements.namedItem('name').value.trim()});
      if(error)throw error;
      msg.textContent='Escola cadastrada!';location.href='dashboard.html';
    }catch(err){msg.textContent=err.message;}finally{button.disabled=false;}
  });
  document.querySelector('#logout')?.addEventListener('click',async()=>{await client.auth.signOut();location.href='index.html';});
}

async function setupTeamPage(){
  const school=await currentSchool();
  const tbody=document.getElementById('team-members');
  const inviteList=document.getElementById('pending-invites');
  const message=document.getElementById('team-feedback');
  const roles=[['director','Direção'],['secretary','Secretaria'],['teacher','Professor(a)'],['finance','Financeiro']];
  const roleOptions=selected=>roles.map(([r,name])=>`<option value="${r}" ${selected===r?'selected':''}>${name}</option>`).join('');
  async function refresh(){
    const [teamResult,inviteResult]=await Promise.all([
      client.rpc('esi_team_list',{p_school:school}),client.rpc('esi_invite_list',{p_school:school})
    ]);
    if(teamResult.error)throw teamResult.error;if(inviteResult.error)throw inviteResult.error;
    tbody.innerHTML=(teamResult.data||[]).map(m=>`<tr data-user="${esc(m.user_id)}"><td>${esc(m.email)}</td><td><select class="team-role" aria-label="Cargo de ${esc(m.email)}">${roleOptions(m.role)}</select></td><td>${m.active?'Ativo':'Suspenso'}</td><td>${esc((m.classrooms||[]).join(', ')||'—')}</td><td><button class="btn btn-light team-classes" ${m.role!=='teacher'?'hidden':''}>Turmas</button> <button class="btn btn-light team-toggle">${m.active?'Suspender':'Reativar'}</button></td></tr>`).join('');
    const list=(inviteResult.data||[]);
    inviteList.innerHTML=list.map(i=>`<tr data-invite="${esc(i.id)}"><td>${esc(i.email)}</td><td>${esc(roleNames[i.role])}</td><td>${esc(i.status)}</td><td>${new Date(i.expires_at).toLocaleDateString('pt-BR')}</td><td>${i.status==='pendente'?'<button class="btn btn-light revoke-invite">Revogar</button>':'—'}</td></tr>`).join('')||'<tr><td colspan="5">Nenhum convite.</td></tr>';
  }
  tbody.addEventListener('change',async e=>{
    if(!e.target.matches('.team-role'))return;
    const id=e.target.closest('tr').dataset.user;
    if(!confirm('Alterar o cargo deste funcionário?')){await refresh();return;}
    try{const {error}=await client.rpc('esi_team_set_role',{p_school:school,p_user:id,p_role:e.target.value});if(error)throw error;message.textContent='Cargo atualizado.';await refresh();}
    catch(err){message.textContent=err.message;await refresh();}
  });
  tbody.addEventListener('click',async e=>{
    const row=e.target.closest('tr');if(!row)return;
    const user=row.dataset.user;
    try{
      if(e.target.matches('.team-toggle')){
        const active=e.target.textContent.trim()==='Reativar';
        if(!confirm(active?'Reativar este funcionário?':'Suspender o acesso deste funcionário?'))return;
        const {error}=await client.rpc('esi_team_set_active',{p_school:school,p_user:user,p_active:active});if(error)throw error;
      }else if(e.target.matches('.team-classes')){
        const current=row.children[3].textContent.trim();
        const input=prompt('Turmas deste professor (separadas por vírgulas). Correspondem ao campo Turma do aluno:',current==='—'?'':current);
        if(input===null)return;
        const classrooms=[...new Set(input.split(',').map(v=>v.trim()).filter(Boolean))];
        const {error}=await client.rpc('esi_team_set_classrooms',{p_school:school,p_user:user,p_classes:classrooms});if(error)throw error;
      }else return;
      message.textContent='Alteração salva.';await refresh();
    }catch(err){message.textContent=err.message;}
  });
  inviteList.addEventListener('click',async e=>{
    if(!e.target.matches('.revoke-invite'))return;
    if(!confirm('Revogar este convite?'))return;
    const {error}=await client.rpc('esi_invite_revoke',{p_school:school,p_invitation:e.target.closest('tr').dataset.invite});
    if(error)message.textContent=error.message;else{message.textContent='Convite revogado.';await refresh();}
  });
  const form=document.getElementById('team-invite-form');
  form.addEventListener('submit',async e=>{
    e.preventDefault();const btn=form.querySelector('button');btn.disabled=true;message.textContent='Criando convite...';
    try{
      const {data,error}=await client.rpc('esi_invite_create',{
        p_school:school,p_email:form.elements.namedItem('email').value.trim(),p_role:form.elements.namedItem('role').value
      });
      if(error)throw error;
      const link=new URL('convite.html',location.href);link.hash='token='+encodeURIComponent(data);
      const input=document.querySelector('#generated-invite');input.value=link.href;input.hidden=false;
      message.textContent='Convite criado. Copie e envie o link por um canal seguro. Ele aparece somente agora.';
      await refresh();
    }catch(err){message.textContent=err.message;}finally{btn.disabled=false;}
  });
  document.getElementById('copy-invite').addEventListener('click',async()=>{
    const input=document.getElementById('generated-invite');if(!input.value)return;
    try{await navigator.clipboard.writeText(input.value);message.textContent='Link copiado.';}
    catch{input.select();document.execCommand('copy');message.textContent='Link selecionado para copiar.';}
  });
  await refresh();
}

async function setupInvitePage(){
  if(!configured()){showError(Error('Configure o Supabase.'));return;}
  const tokenFromUrl=new URLSearchParams(location.hash.replace(/^#/, '')).get('token') || new URLSearchParams(location.search).get('token');
  if(tokenFromUrl && /^[a-f0-9]{64}$/i.test(tokenFromUrl)){
    sessionStorage.setItem('esi_invite_token',tokenFromUrl);
    history.replaceState(null,'',location.pathname);
  }
  const token=sessionStorage.getItem('esi_invite_token');
  const message=document.getElementById('invite-feedback');
  if(!token){message.textContent='Link de convite ausente ou inválido.';return;}
  const preview=await client.rpc('esi_invite_preview',{p_token:token});
  if(preview.error||!preview.data?.length){message.textContent='Convite expirado, usado ou inválido.';return;}
  const info=preview.data[0];
  document.getElementById('invite-summary').textContent=`Convite para ${info.school_name} • ${roleNames[info.role]||info.role} • ${info.masked_email}`;
  const {data:{session}}=await client.auth.getSession();
  if(session)document.getElementById('invite-auth').hidden=true;
  document.getElementById('invite-auth').addEventListener('submit',async e=>{
    e.preventDefault();const submitter=e.submitter;const mode=submitter?.value||'login';
    const email=e.target.elements.namedItem('email').value.trim(),password=e.target.elements.namedItem('password').value;
    message.textContent='Autenticando...';
    try{
      let result;
      if(mode==='register'){
        const redirect=new URL('convite.html',location.href);
        result=await client.auth.signUp({email,password,options:{emailRedirectTo:redirect.href}});
      }else result=await client.auth.signInWithPassword({email,password});
      if(result.error)throw result.error;
      if(!result.data.session){message.textContent='Conta criada. Confirme o e-mail e abra novamente este convite para entrar.';return;}
      document.getElementById('invite-auth').hidden=true;
      message.textContent='Conta autenticada. Agora aceite o convite.';
    }catch(err){message.textContent=err.message;}
  });
  document.getElementById('invite-logout').addEventListener('click',async()=>{
    await client.auth.signOut();document.getElementById('invite-auth').hidden=false;message.textContent='Entre com a conta que recebeu o convite.';
  });
  document.getElementById('accept-invite').addEventListener('click',async()=>{
    message.textContent='Validando convite...';
    const {error}=await client.rpc('esi_invite_accept',{p_token:token});
    if(error){message.textContent=error.message;return;}
    sessionStorage.removeItem('esi_invite_token');
    message.textContent='Convite aceito!';location.href='dashboard.html';
  });
}
document.addEventListener('DOMContentLoaded',start);
