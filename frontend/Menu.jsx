import React,{useState} from 'react';
import {Plus,Minus,ShoppingBag,Trash2,ArrowRight,ChevronDown,UserRound,Coffee,IceCreamBowl,Croissant,LayoutGrid,Leaf,Package,Hourglass,X} from 'lucide-react';
import {SearchBox,Modal,Empty,ErrorBox} from './ui';
import {fold,money,message} from './cafe';

const categories=[['La carte',LayoutGrid],['Cafés',Coffee],['Glacés',IceCreamBowl],['Thés',Leaf],['Pâtisseries',Croissant],['Autres',Package]];

export function Menu({products,customers,session,cart,setCart,customer,setCustomer,client,api,completed}){
  const [category,select]=useState('La carte'),[search,find]=useState(''),[expanded,expand]=useState(false);
  const [busy,lock]=useState(false),[error,fail]=useState(''),[confirm,ask]=useState(null);
  const items=products.filter(p=>cart[p.id]>0);
  const sum=items.reduce((s,p)=>s+cart[p.id]*p.price,0);
  const count=items.reduce((s,p)=>s+cart[p.id],0);
  const shown=products.filter(p=>(category==='La carte'?p.category!=='Autres'||search:p.category===category)&&fold(p.name).includes(fold(search)));
  function change(p,n){
    fail('');
    setCart(old=>({...old,[p.id]:Math.min(p.quantity,Math.max(0,(old[p.id]||0)+n))}));
  }
  async function checkout(){
    if(!count||busy)return;
    lock(true);fail('');
    try{
      const body={customerId:Number(customer),paid:confirm==='pay',items:items.map(p=>({productId:p.id,quantity:cart[p.id],expectedPrice:p.price}))};
      const ticket=await api('/bills',{body});
      ask(null);expand(false);setCart({});setCustomer('0');completed(ticket);
    }catch(err){fail(message(err))}
    finally{lock(false)}
  }
  const invalid=items.some(p=>cart[p.id]>p.quantity);
  const basket=<>
    <header className="row"><h2>Ticket en cours <span className="qty">{count}</span></h2>
      <button className="plain" title="Vider le ticket" disabled={!count} onClick={()=>setCart({})}><Trash2/></button>
      <button className="circle mobile" aria-label="Fermer le ticket" onClick={()=>expand(false)}><X/></button>
    </header>
    <div className="customer-select"><UserRound/><select value={customer} aria-label="Client" onChange={e=>setCustomer(e.target.value)}>
      <option value="0">Client de passage</option>
      {customers.map(c=><option value={c.id} key={c.id}>{c.name} · {c.email}</option>)}
    </select><ChevronDown/></div>
    <div className="cart-lines">
      {!count?<Empty title="Votre ticket est vide">Sélectionnez un article sur la carte pour commencer.</Empty>:items.map(p=>
        <div key={p.id} className="cart-item"><img src={p.image} alt=""/><div><b>{p.name}</b>
          <div className="adjust"><button aria-label={'Retirer un '+p.name} onClick={()=>change(p,-1)}><Minus/></button>{cart[p.id]}
          <button aria-label={'Ajouter un '+p.name} disabled={cart[p.id]>=p.quantity} onClick={()=>change(p,1)}><Plus/></button></div></div>
          <b>{money(cart[p.id]*p.price)}</b>
        </div>)}
    </div>
    {invalid&&<ErrorBox text="La quantité disponible a changé. Ajustez le ticket."/>}
    <div className="checkout">
      <div className="row"><b>Total</b><strong>{money(sum)}</strong></div>
      <button className="primary" disabled={!count||invalid} onClick={()=>{fail('');ask('pay')}}>Encaisser <ArrowRight/></button>
      <button className="text" disabled={!count||invalid} onClick={()=>{fail('');ask('hold')}}><Hourglass/> Mettre en attente</button>
    </div>
  </>;
  return <div className={'pos'+(session.canWrite?'':' readonly')}>
    <section>
      <div className="row page-title"><h1>La carte</h1><SearchBox value={search} set={find} placeholder="Rechercher un article"/></div>
      <div className="tabs">{categories.map(([name,Icon])=>(name==='La carte'||products.some(p=>p.category===name))&&
        <button key={name} aria-pressed={category===name} onClick={()=>select(name)}><Icon/>{name}</button>)}</div>
      <div className="menu-grid">{shown.map(p=>{
        const max=(cart[p.id]||0)>=p.quantity;
        return <article key={p.id} className="card product">
          <div className="pic"><img src={p.image} alt=""/>{p.quantity===0?<span>Indisponible</span>:cart[p.id]>0&&<span>× {cart[p.id]}</span>}</div>
          <div className="product-copy"><h3>{p.name}</h3><p>{p.description||p.category}</p>
            <div className="row"><strong>{money(p.price)}</strong>
              {session.canWrite&&<button className="circle add" disabled={max} title={max?'Limite atteinte':'Ajouter '+p.name} aria-label={'Ajouter '+p.name} onClick={()=>change(p,1)}><Plus/></button>}
            </div>
          </div>
        </article>
      })}</div>
      {!shown.length&&<Empty icon={Coffee} title="Aucun article trouvé">Essayez une autre catégorie ou un autre nom.</Empty>}
    </section>
    {session.canWrite&&<>
      <aside className={'card basket'+(expanded?' expanded':'')}>{basket}</aside>
      {expanded&&<button className="backdrop" aria-label="Masquer le ticket" onClick={()=>expand(false)}/>}
      {!expanded&&<button className="primary mobile basket-btn" onClick={()=>expand(true)}><ShoppingBag/> Ticket ({count}) <strong>{money(sum)}</strong></button>}
    </>}
    {confirm&&<Modal title={confirm==='pay'?'Confirmer l’encaissement':'Mettre en attente'} close={()=>ask(null)} busy={busy}>
      <p>{client(Number(customer))} · {count} article{count>1?'s':''}</p>
      <div className="receipt-total row"><b>Total</b><strong>{money(sum)}</strong></div>
      <p>{confirm==='pay'?'Confirmez uniquement si vous avez reçu le règlement. Aucun débit bancaire ne sera effectué.':'La commande restera ouverte dans Commandes jusqu’au règlement.'}</p>
      <ErrorBox text={error}/>
      <button className="primary" disabled={busy} onClick={checkout}>{busy?'Enregistrement…':confirm==='pay'?'Paiement reçu':'Enregistrer la commande'}</button>
    </Modal>}
  </div>
}
