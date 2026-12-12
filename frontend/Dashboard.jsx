import React,{useState} from 'react';
import {ArrowUpRight,ArrowRight,Plus,Wallet,ReceiptText,ShoppingBag,Coffee,ChartColumn,ChevronDown} from 'lucide-react';
import {photo,report,displayDate,money} from './cafe';
import {OrdersTable,Empty} from './ui';

function SalesChart({sales}){
  const [hover,set]=useState(null);
  const max=Math.max(1,...sales.map(([,n])=>n));
  const step=Math.max(1,Math.ceil(max/4/10))*10;
  const top=step*4;
  const shortDate=d=>displayDate(d+'T12:00:00Z',{day:'numeric',month:'short'});
  return <div className="chart">
    {[4,3,2,1,0].map(i=><div className="guide" key={i}><span>{i*step}</span><i/></div>)}
    <div className="bars">{sales.map(([day,value],i)=>
      <button key={day} className={i===sales.length-1?'today':''} onFocus={()=>set(i)} onBlur={()=>set(null)}
        onMouseEnter={()=>set(i)} onMouseLeave={()=>set(null)} onClick={()=>set(i)}
        aria-label={shortDate(day)+' · '+money(value)}>
        <i style={{height:Math.max(value?2:0,value/top*100)+'%'}}/>
        {(sales.length===7||i%5===0||i===sales.length-1)&&<span>{sales.length===7?displayDate(day+'T12:00:00Z',{weekday:'short'}):day.slice(8)}</span>}
        {hover===i&&<b style={{bottom:'calc('+value/top*100+'% + 9px)'}}>{shortDate(day)} · {money(value)}</b>}
      </button>)}</div>
  </div>
}

export function Dashboard({orders,products,byId,client,open,go,session,now}){
  const [span,setSpan]=useState(7);
  const period=report(orders,span,now);
  const today=report(orders,1,now);
  const best=period.best.length?period.best.slice(0,4):products.slice(0,4).map(p=>[p.id,null]);
  const pending=orders.filter(o=>!o.paidAt).length;
  const metrics=[
    ['Encaissements',money(today.income),Wallet,'mint'],
    ['Commandes',today.count,ReceiptText,'peach'],
    ['Articles vendus',today.cups,Coffee,'lilac'],
    ['Panier moyen',money(today.average),ShoppingBag,'sand']
  ];
  return <div className="dashboard stack">
    <div className="banner">
      <img src={photo('brunch')} alt=""/>
      <div>
        <div className="eyebrow"><i/>{displayDate(now,{weekday:'long',day:'numeric',month:'long',year:'numeric'})}</div>
        <h1>Bonjour, <em>{session.username.charAt(0).toUpperCase()+session.username.slice(1)}.</em></h1>
        <button className="primary gold" onClick={()=>go('menu')}>{session.canWrite?<><Plus/> Nouvelle commande</>:<>Voir la carte <ArrowRight/></>}</button>
      </div>
    </div>
    <div className="row day-title"><h2>Aujourd’hui</h2><button className="text" onClick={()=>go('orders','pending')}>{pending} en attente <ArrowUpRight/></button></div>
    <div className="metrics">{metrics.map(([label,value,Icon,tone])=><div key={label} className="card metric">
      <span className={'tile '+tone}><Icon/></span><div><p>{label}</p><strong>{value}</strong></div>
    </div>)}</div>
    <div className="dash-grid">
      <article className="card panel overview">
        <div className="row"><h2>Chiffre d’affaires</h2><div className="period">
          <select aria-label="Période du graphique et des meilleures ventes" value={span} onChange={e=>setSpan(Number(e.target.value))}><option value={7}>7 derniers jours</option><option value={30}>30 derniers jours</option></select><ChevronDown/>
        </div></div>
        <strong className="revenue">{money(period.income)}</strong>
        {period.best.length?<SalesChart sales={period.sales}/>:<div className="no-sales"><Empty icon={ChartColumn} title="Aucun encaissement sur la période">Le graphique se remplira dès la première commande payée.</Empty></div>}
      </article>
      <article className="card panel tops">
        <div className="row"><h2>{period.best.length?'Meilleures ventes':'À la carte'}</h2><button className="circle" aria-label="Voir la carte" onClick={()=>go('menu')}><ArrowUpRight/></button></div>
        {best.map(([id,count])=>{
          const p=byId.get(id);
          return <div className="top-item" key={id}>
            <img src={p?.image||photo('grains')} alt=""/>
            <div><b>{p?.name||'Article retiré'}</b><small>{p?.category||'Ancien produit'}</small></div>
            <strong>{count===null?money(p.price):count+' vendu'+(count>1?'s':'')}</strong>
          </div>
        })}
      </article>
    </div>
    <article className="card panel"><div className="row"><h2>Dernières commandes</h2><button className="text" onClick={()=>go('orders')}>Tout voir <ArrowRight/></button></div>
      <OrdersTable orders={orders.slice(0,5)} client={client} open={open}/>
    </article>
  </div>
}
