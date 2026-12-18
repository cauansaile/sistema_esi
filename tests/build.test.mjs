import test from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFile, access, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const out=path.join(root,'dist');

test('o build exige configuração válida e não publica documentos internos',async()=>{
 try{
  const invalid=spawnSync(process.execPath,['scripts/build.mjs'],{
   cwd:root,env:{...process.env,ESI_SUPABASE_URL:'',ESI_SUPABASE_PUBLISHABLE_KEY:''},encoding:'utf8'
  });
  assert.notEqual(invalid.status,0);
  const valid=spawnSync(process.execPath,['scripts/build.mjs'],{
   cwd:root,env:{...process.env,ESI_SUPABASE_URL:'https://exemplo.supabase.co',ESI_SUPABASE_PUBLISHABLE_KEY:'sb_publishable_exemplo123'},encoding:'utf8'
  });
  assert.equal(valid.status,0,valid.stderr);
  const page=await readFile(path.join(out,'index.html'),'utf8');
  assert.match(page,/Sistema ESI \| Entrar/);
  assert.doesNotMatch(page,/genius123/);
  const cfg=await readFile(path.join(out,'js/config.js'),'utf8');
  assert.match(cfg,/https:\/\/exemplo.supabase.co/);
  assert.doesNotMatch(cfg,/sb_secret_/);
  assert.match(await readFile(path.join(out,'equipe.html'),'utf8'),/team-invite-form/);
  assert.match(await readFile(path.join(out,'convite.html'),'utf8'),/invite-auth/);
  assert.match(await readFile(path.join(out,'escolas.html'),'utf8'),/school-list/);
  await assert.rejects(access(path.join(out,'database/schema.sql')));
  await assert.rejects(access(path.join(out,'README.txt')));
  await assert.rejects(access(path.join(out,'.env')));
 }finally{await rm(out,{recursive:true,force:true});}
});
