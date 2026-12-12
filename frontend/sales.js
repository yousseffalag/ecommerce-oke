export const money=(n)=>Number(n).toLocaleString('fr-FR',{maximumFractionDigits:2})+' DH';
export const total=order=>Math.round(order.productItems.reduce((sum,item)=>sum+item.quantity*item.unitPrice,0)*100)/100;
export const units=order=>order.productItems.reduce((s,it)=>s+it.quantity,0);
export const timeZone='Africa/Casablanca';
const formatter=new Intl.DateTimeFormat('sv-SE',{timeZone,year:'numeric',month:'2-digit',day:'2-digit'});
export const dayKey=date=>formatter.format(new Date(date));
export const displayDate=(date,options={day:'numeric',month:'short',hour:'2-digit',minute:'2-digit'})=>
  new Intl.DateTimeFormat('fr-FR',{timeZone,...options}).format(new Date(date));
export function daysEndingToday(span,now){
  const end=Date.parse(dayKey(now)+'T12:00:00Z');
  return Array.from({length:span},(_,i)=>dayKey(end-(span-i-1)*86400000));
}
export function report(orders,span,now){
  const days=daysEndingToday(span,now);
  const sales=new Map(days.map(key=>[key,0]));
  const best=new Map();
  let income=0,paid=0,count=0,cups=0;
  for(const order of orders){
    if(sales.has(dayKey(order.billingDate)))count++;
    if(!order.paidAt)continue;
    const key=dayKey(order.paidAt);
    if(!sales.has(key))continue;
    const amount=total(order);
    sales.set(key,sales.get(key)+amount);
    income+=amount; paid++; cups+=units(order);
    order.productItems.forEach(p=>best.set(p.productId,(best.get(p.productId)||0)+p.quantity));
  }
  return {sales:[...sales],income,count,cups,average:paid?income/paid:0,best:[...best].sort((a,b)=>b[1]-a[1])};
}
