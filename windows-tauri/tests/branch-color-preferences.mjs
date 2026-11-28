import { build } from 'esbuild';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';
const dir=await mkdtemp(join(tmpdir(),'seqra-branch-colors-'));
try {
  const file=join(dir,'colors.mjs');
  await build({entryPoints:['src/v2/branchColorPreferences.ts'],bundle:true,platform:'node',format:'esm',outfile:file});
  const {branchColorPreferenceKey:key,branchColorPresets,parseBranchColors,loadBranchColors,saveBranchColor,resolvedBranchColor,branchThemeIsDark}=await import(file);
  const values=new Map(),storage={getItem:k=>values.get(k)??null,setItem:(k,v)=>values.set(k,v)};
  const results=[],check=(name,fn)=>{fn();results.push({name,pass:true});};
  check('six Mac titles and light/dark hex values are exact',()=>{
    assert.deepEqual(branchColorPresets.map(p=>[p.id,p.title,p.light,p.dark]),[
      ['terracotta','陶橙','#9E4B2E','#E5AA8D'],['wheat','麦金','#826323','#D5BF84'],['sage','苔绿','#426D5D','#9BC5AE'],
      ['mist','雾蓝','#426A80','#9DBED1'],['mauve','灰紫','#70607F','#BEACD1'],['rose','豆沙','#935D69','#D7A6B2']]);
  });
  check('preferences persist by branch identity independently',()=>{
    saveBranchColor('branch-A','sage',storage);saveBranchColor('branch-B','rose',storage);
    const loaded=loadBranchColors(storage);assert.equal(loaded['branch-A'],'sage');assert.equal(loaded['branch-B'],'rose');
  });
  check('explicit color survives reorder and applies current light/dark palette',()=>{
    const loaded=loadBranchColors(storage);for(const index of [0,1,5,9]){assert.equal(resolvedBranchColor(loaded,'branch-A',index,false),'#426D5D');assert.equal(resolvedBranchColor(loaded,'branch-A',index,true),'#9BC5AE');}
  });
  check('reset removes only selected override and restores automatic six-color order',()=>{
    const loaded=saveBranchColor('branch-A',null,storage);assert.equal(loaded['branch-A'],undefined);assert.equal(loaded['branch-B'],'rose');
    for(let index=0;index<12;index++)assert.equal(resolvedBranchColor(loaded,'branch-A',index,false),branchColorPresets[index%6].light);
  });
  check('damaged and unknown preferences fall back without crashing',()=>{
    for(const raw of [null,'{bad','null','[]','true','"text"']) assert.equal(Object.keys(parseBranchColors(raw)).length,0);
    const parsed=parseBranchColors('{"good":"sage","unknown":"red","object":{},"number":3}');assert.equal(parsed.good,'sage');assert.equal(Object.keys(parsed).length,1);
    assert.equal(resolvedBranchColor(parsed,'unknown',1,true),'#D5BF84');
  });
  check('read failures fall back and write failures do not report success',()=>{
    const broken={getItem(){throw new Error('blocked');},setItem(){throw new Error('blocked');}};assert.equal(Object.keys(loadBranchColors(broken)).length,0);assert.throws(()=>saveBranchColor('branch-A','sage',broken));
    const before=values.get(key);assert.throws(()=>saveBranchColor('branch-A','sage',{getItem:storage.getItem,setItem(){throw new Error('quota');}}));assert.equal(values.get(key),before);
  });
  check('invalid choices cannot overwrite preferences',()=>{const before=values.get(key);assert.throws(()=>saveBranchColor('branch-A','invalid',storage));assert.throws(()=>saveBranchColor('','sage',storage));assert.equal(values.get(key),before);});
  check('all supported dark presets use dark branch palette',()=>{assert.equal(branchThemeIsDark('night-blue'),true);assert.equal(branchThemeIsDark('ink-green'),true);for(const id of ['paper','seqra-purple','sakura','graphite'])assert.equal(branchThemeIsDark(id),false);});
  await writeFile(`${process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0'}/branch-color-preferences-tests.json`,JSON.stringify({results,scope:'Production preference module with isolated storage'},null,2));
  console.log(`${results.length} branch color checks passed`);
} finally {await rm(dir,{recursive:true,force:true});}
