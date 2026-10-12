import { build } from 'esbuild';
import { mkdtemp, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import assert from 'node:assert/strict';
const dir=await mkdtemp(join(tmpdir(),'seqra-cycle-boundaries-'));
const file=join(dir,'dates.mjs');
try {
  await build({entryPoints:['src/v2/dates.ts'],bundle:true,platform:'node',format:'esm',outfile:file});
  const {shiftCycle,cycleRange,cycleColumns,addDays,isoWeekNumber}=await import(file);
  const results=[];
  const check=(name,fn)=>{fn();results.push({name,pass:true});};
  for(const tz of ['Asia/Shanghai','America/Los_Angeles']) {
    process.env.TZ=tz;
    check(`${tz}: month-end clamps without skipping period`,()=>{
      assert.equal(shiftCycle('month','2026-03-31',-1),'2026-02-28');
      assert.equal(shiftCycle('month','2024-03-31',-1),'2024-02-29');
      assert.equal(shiftCycle('month','2026-03-31',1),'2026-04-30');
      assert.equal(shiftCycle('month','2026-12-31',1),'2027-01-31');
    });
    check(`${tz}: quarterly shift clamps at target-month end`,()=>{
      assert.equal(shiftCycle('quarter','2026-01-31',1),'2026-04-30');
      assert.equal(shiftCycle('quarter','2026-05-31',-1),'2026-02-28');
      assert.equal(shiftCycle('quarter','2026-12-31',1),'2027-03-31');
    });
    check(`${tz}: 92-day Q4 keeps final task day`,()=>{
      const cols=cycleColumns('quarter','2026-10-12','2026-12-31');
      assert.equal(cols.length,14);assert.equal(cols.at(-1).start,'2026-12-31');assert.equal(cols.at(-1).end,'2026-12-31');assert(cols.at(-1).isToday);
    });
    check(`${tz}: all months and quarters 2000–2040 cover every period day`,()=>{
      for(let year=2000;year<=2040;year++) for(let month=1;month<=12;month++) for(const mode of ['month','quarter']) {
        const anchor=`${year}-${String(month).padStart(2,'0')}-15`;
        const range=cycleRange(mode,anchor), cols=cycleColumns(mode,anchor,range.end);
        assert(cols.length>0);assert(cols[0].start<=range.start);assert.equal(cols.at(-1).end,range.end);
        for(let i=1;i<cols.length;i++) assert.equal(addDays(cols[i-1].end,1),cols[i].start);
        assert.equal(cols.filter(col=>col.isToday).length,1);
      }
    });
    check(`${tz}: ISO week boundaries and daylight savings remain stable`,()=>{
      assert.equal(isoWeekNumber('2021-01-01'),53);assert.equal(isoWeekNumber('2021-01-04'),1);
      assert.equal(shiftCycle('week','2026-03-08',1),'2026-03-15');
      assert.equal(shiftCycle('week','2026-11-01',-1),'2026-10-25');
    });
  }
  await writeFile(`${process.env.SEQRA_TEST_OUTPUT || '../docs/verification/Seqra-Windows-2.8.0'}/cycle-boundary-tests.json`,JSON.stringify({results},null,2));
  console.log(`${results.length} cycle/date boundary checks passed`);
} finally {await rm(dir,{recursive:true,force:true});}
