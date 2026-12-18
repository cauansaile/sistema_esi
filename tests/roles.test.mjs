import test from 'node:test';
import assert from 'node:assert/strict';
import vm from 'node:vm';
import { readFile } from 'node:fs/promises';
const script=await readFile(new URL('../js/app.js',import.meta.url),'utf8');
function permissionsFor(role){
  const ctx={
    window:{ESI_SUPABASE_URL:'https://teste.supabase.co',ESI_SUPABASE_ANON_KEY:'sb_publishable_teste',supabase:{createClient:()=>({})}},
    document:{createElement:()=>({}),head:{appendChild:()=>{}},addEventListener:()=>{}},
    console,sessionStorage:{},location:{}
  };
  vm.createContext(ctx);
  vm.runInContext(script,ctx);
  return vm.runInContext(`activeRole=${JSON.stringify(role)}; ({dashboard:can('dashboard'),alunos:can('alunos'),notas:can('notas'),financeiro:can('financeiro'),equipe:can('equipe'),cadastro:can('cadastro')})`,ctx);
}
test('permissões de navegação conservadoras por cargo',()=>{
  const director=permissionsFor('director');
  assert.ok(Object.values(director).every(Boolean));
  const secretary=permissionsFor('secretary');
  assert.equal(secretary.alunos,true);assert.equal(secretary.cadastro,true);assert.equal(secretary.financeiro,false);assert.equal(secretary.equipe,false);
  const teacher=permissionsFor('teacher');
  assert.equal(teacher.notas,true);assert.equal(teacher.alunos,false);assert.equal(teacher.financeiro,false);
  const finance=permissionsFor('finance');
  assert.equal(finance.financeiro,true);assert.equal(finance.alunos,false);assert.equal(finance.notas,false);
});
test('migração remove políticas amplas, grants de edição e tem convite com validações',async()=>{
  const sql=await readFile(new URL('../database/migracoes/20261215_02_multi_escolas_permissoes.sql',import.meta.url),'utf8');
  assert.match(sql,/DROP POLICY IF EXISTS students_access/);
  assert.match(sql,/CREATE POLICY students_insert/);
  assert.match(sql,/CREATE POLICY grades_insert/);
  assert.match(sql,/REVOKE ALL ON public\.schools/);
  assert.match(sql,/email_confirmed_at/);
  assert.match(sql,/token_hash/);
  assert.match(sql,/sha256/);
  assert.match(sql,/school_self_signup', false/);
  assert.match(sql,/FOR UPDATE/);
});
