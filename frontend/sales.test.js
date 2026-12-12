import test from 'node:test';
import assert from 'node:assert/strict';
import {report,dayKey,daysEndingToday,total} from './sales.js';

const now='2026-12-12T23:30:00Z';
const order=(created,paid)=>({billingDate:created,paidAt:paid,productItems:[
  {productId:'latte',quantity:2,unitPrice:22.1},
  {productId:'cookie',quantity:1,unitPrice:15.6}
]});

test('Sales use the local day in Casablanca, including month boundaries',()=>{
  assert.equal(dayKey(now),'2026-12-13');
  assert.deepEqual(daysEndingToday(3,'2026-01-01T10:00:00Z'),['2025-12-30','2025-12-31','2026-01-01']);
});
test('Unpaid orders count once without adding revenue, including tickets settled later',()=>{
  const older='2026-12-11T15:00:00Z';
  const results=report([order(now,null),order(older,now),order(now,now),order(older,older)],1,now);
  assert.equal(results.count,2);
  assert.equal(results.cups,6);
  assert.equal(results.average,59.8);
  assert.equal(results.income,119.6);
  assert.deepEqual(results.best,[['latte',4],['cookie',2]]);
  assert.equal(total(order(now,now)),59.8);
});
test('Empty periods have no simulated sales',()=>{
  const empty=report([],30,now);
  assert.equal(empty.average,0);
  assert.equal(empty.sales.length,30);
  assert.ok(empty.sales.every(([,revenue])=>revenue===0));
});
