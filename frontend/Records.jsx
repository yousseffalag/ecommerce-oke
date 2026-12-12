import React,{useState} from 'react';
import {Plus,Printer,Pencil,Check,ChevronLeft,ChevronRight,Search,Users,Package} from 'lucide-react';
import {money,total,fold,photo,displayDate,message} from './cafe';
import {Modal,OrdersTable,SearchBox,Status,ErrorBox,Empty} from './ui';

function Pages({page,set,size}){
  const pages=Math.ceil(size/12);
  if(pages<2)return null;
  return <div className="pages">
    <button className="circle" disabled={!page} onClick={()=>set(page-1)} aria-label="Précédent"><ChevronLeft/></button>
    {page+1} / {pages}
    <button className="circle" disabled={page+1>=pages} onClick={()=>set(page+1)} aria-label="Suivant"><ChevronRight/></button>
  </div>
}

export function Orders({orders,client,open,initial,go,session}){
  const [search,find]=useState(''),[filter,select]=useState(initial||'all'),[page,setPage]=useState(0);
  const filtered=orders.filter(o=>(filter==='all'||(filter==='paid')===!!o.paidAt)&&
    fold('#'+o.id+' '+client(o.customerId)).includes(fold(search)));
  return <section className="stack">
    <div className="row page-title"><h1>Commandes</h1>{session.canWrite&&<button className="primary" onClick={()=>go('menu')}><Plus/> Nouvelle commande</button>}</div>
    <article className="panel card">
      <div className="row filters"><div className="tabs">{[['all','Toutes'],['pending','En attente'],['paid','Payées']].map(([id,label])=>
        <button key={id} aria-pressed={filter===id} onClick={()=>{select(id);setPage(0)}}>{label}</button>)}</div>
        <SearchBox placeholder="N° de ticket ou client" value={search} set={s=>{find(s);setPage(0)}}/></div>
      <OrdersTable orders={filtered.slice(page*12,page*12+12)} client={client} open={open}/>
      <Pages size={filtered.length} page={page} set={setPage}/>
    </article>
  </section>
}

export function Receipt({order,client,byId,close,api,paid,session}){
  const [busy,lock]=useState(false),[error,fail]=useState('');
  async function pay(){
    if(busy)return;
    lock(true);fail('');
    try{const result=await api('/bills/'+order.id+'/payments',{body:{}});paid({...order,paidAt:result.paidAt})}
    catch(err){fail(message(err))}
    finally{lock(false)}
  }
  return <Modal kind="receipt" title={'Ticket #'+order.id} close={close} busy={busy}>
    <div className="row"><span>{displayDate(order.billingDate,{dateStyle:'medium',timeStyle:'short'})}</span><Status paid={order.paidAt}/></div>
    <strong>{client(order.customerId)}</strong>
    {order.productItems.map(line=>{
      const p=byId.get(line.productId);
      return <div key={line.productId} className="top-item">
        <img src={p?.image||photo('grains')} alt=""/>
        <div><b>{p?.name||line.product?.name||'Article retiré'}</b><small>{line.quantity} × {money(line.unitPrice)}</small></div>
        <strong>{money(line.unitPrice*line.quantity)}</strong>
      </div>
    })}
    <div className="receipt-total row">Total <strong>{money(total(order))}</strong></div>
    <ErrorBox text={error}/>
    {order.paidAt?<p>Réglé le {displayDate(order.paidAt)} · Merci de votre visite !</p>:session.canWrite&&
      <button className="primary" onClick={pay} disabled={busy}><Check/> Confirmer le paiement reçu</button>}
    <button className="secondary" onClick={()=>window.print()}><Printer/> Imprimer le ticket</button>
  </Modal>
}

export function Directory({isClient,products,customers,orders,api,session,reload,notify}){
  const [search,find]=useState(''),[edit,show]=useState(null),[busy,lock]=useState(false),[error,fail]=useState(''),[page,setPage]=useState(0);
  const data=isClient?customers:products;
  const rows=data.filter(item=>fold(item.name+' '+(item.email||item.category||'')).includes(fold(search)));
  const Icon=isClient?Users:Package;
  const stats=new Map();
  if(isClient)for(const o of orders)stats.set(o.customerId,(stats.get(o.customerId)||0)+1);
  function start(item){fail('');show(item)}
  async function save(e){
    e.preventDefault();
    const body=Object.fromEntries(new FormData(e.currentTarget));
    body.name=body.name.trim();
    if(!body.name){fail('Le nom est obligatoire.');return}
    if(!isClient){body.price=Number(body.price);body.quantity=Number(body.quantity)}
    lock(true);fail('');
    try{
      const path='/api/'+(isClient?'customers':'products')+(edit.id?'/'+encodeURIComponent(edit.id):'');
      await api(path,{body,method:edit.id?'PATCH':'POST'});
      show(null);find('');setPage(0);notify(edit.id?'Modifications enregistrées':isClient?'Client ajouté':'Article ajouté');
      reload();
    }catch(err){fail(message(err))}
    finally{lock(false)}
  }
  return <section className="stack">
    <div className="row page-title"><h1>{isClient?'Clients':'Produits'}</h1>
      {session.canWrite&&<button className="primary" onClick={()=>start({})}><Plus/>{isClient?'Nouveau client':'Ajouter un produit'}</button>}
    </div>
    <article className="card panel">
      <div className="row filters"><h2>{isClient?'Répertoire':'Carte et tarifs'} <span className="qty">{data.length}</span></h2>
        <SearchBox value={search} set={v=>{find(v);setPage(0)}} placeholder={isClient?'Nom ou e-mail':'Nom ou catégorie'}/></div>
      {rows.slice(page*12,page*12+12).map(item=>
        <div className="listing" key={item.id}>
          {isClient?<span className="avatar">{item.name?.slice(0,2).toUpperCase()}</span>:<img src={item.image} alt=""/>}
          <div><b>{item.name}</b><small>{isClient?item.email:item.category}</small></div>
          {isClient?<span>{stats.get(item.id)||0} cmd.</span>:<><span className={'badge '+(item.quantity?'paid':'pending')}>{item.quantity?'Max. '+item.quantity+' / ticket':'Indisponible'}</span><strong>{money(item.price)}</strong></>}
          {session.canWrite&&<button className="circle" onClick={()=>start(item)} aria-label={'Modifier '+item.name}><Pencil/></button>}
        </div>)}
      {!rows.length&&<Empty icon={search?Search:Icon} title={search?'Aucun résultat':isClient?'Aucun client enregistré':'Aucun produit'}/>}
      <Pages page={page} set={setPage} size={rows.length}/>
    </article>
    {edit&&<Modal title={edit.id?'Modifier la fiche':isClient?'Nouveau client':'Nouveau produit'} busy={busy} close={()=>show(null)}>
      <form className="editor" onSubmit={save}>
        <label>Nom<input required name="name" maxLength={160} defaultValue={edit.name} autoFocus/></label>
        {isClient?<label>E-mail<input type="email" required name="email" maxLength={245} defaultValue={edit.email}/></label>:<>
          <label>Prix (DH)<input required name="price" min="0" max="9999999" step="0.01" type="number" defaultValue={edit.price}/></label>
          <label>Quantité maximale par ticket<input required name="quantity" min="0" max="999999" type="number" defaultValue={edit.quantity??30}/></label>
          <small>Indiquez 0 pour rendre le produit indisponible.</small>
        </>}
        <ErrorBox text={error}/>
        <button className="primary" disabled={busy}>{busy?'Enregistrement…':'Enregistrer'}</button>
      </form>
    </Modal>}
  </section>
}
