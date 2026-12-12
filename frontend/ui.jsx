import React,{useState,useEffect,useRef} from 'react';
import {ArrowLeft,ArrowRight,Eye,EyeOff,LockKeyhole,UserRound,X,Search,LoaderCircle,ChevronRight,Check,ShoppingBag} from 'lucide-react';
import {photo,request,message,displayDate,money,total,units} from './cafe';

export function Brand(){
  return <div className="brand"><svg viewBox="0 0 44 44" fill="none" stroke="currentColor" strokeWidth="2.65" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
    <path d="M5 18h27v4a13.5 13.5 0 0 1-27 0zM32 19c12-3 11 11-1 10M5 39h30M12 13C8 9 16 8 13 4M20 13c-4-5 4-6 1-11M27 13c-3-4 4-5 1-9"/>
  </svg>Moka<span>.</span></div>
}
export function Login({onLogin,expired}){
  const [busy,lock]=useState(false),[error,fail]=useState(''),[visible,show]=useState(false),[index,slide]=useState(0);
  const slides=[['barista','L’art du café,','au quotidien.'],['brunch','Les matins','gourmands.'],['latteGlace','Une pause','tout en fraîcheur.']];
  const [slug,line,second]=slides[index];
  async function submit(e){
    e.preventDefault();
    if(busy)return;
    const form=e.currentTarget,fields=new FormData(form);
    lock(true); fail('');
    try{
      const session=await request('/api/customers/auth/login',{body:{username:fields.get('username').trim(),password:fields.get('password')}});
      if(!session.token||!session.expiresIn)throw Error();
      onLogin(session);
    }catch(err){fail(message(err))}
    finally{form.elements.namedItem('password').value='';lock(false)}
  }
  return <main className="login">
    <section className="poster">
      <img key={slug} src={photo(slug)} alt="" />
      <Brand/>
      <div className="poster-text">
        <div className="eyebrow"><i/>Coffee shop · Casablanca</div>
        <h1>{line}<br/><em>{second}</em></h1>
        <div className="pager"><div>{slides.map(([name],i)=><button key={name} aria-label={'Photo '+(i+1)} aria-pressed={i===index} onClick={()=>slide(i)}/>)}</div>
          <button className="circle" aria-label="Photo précédente" onClick={()=>slide((index+2)%3)}><ArrowLeft/></button>
          <button className="circle" aria-label="Photo suivante" onClick={()=>slide((index+1)%3)}><ArrowRight/></button>
        </div>
      </div>
    </section>
    <section className="entry">
      <form onSubmit={submit}>
        <div className="eyebrow"><i/>Espace équipe</div>
        <h2>Bon retour<span>.</span></h2>
        <p>Connectez-vous pour gérer votre café.</p>
        <label>Nom d’utilisateur<div className="inset"><UserRound/><input required autoFocus autoComplete="username" name="username" placeholder="Votre identifiant" maxLength={64} spellCheck={false} autoCapitalize="none"/></div></label>
        <label>Mot de passe<div className="inset"><LockKeyhole/><input type={visible?'text':'password'} name="password" required maxLength={128} placeholder="Votre mot de passe" autoComplete="current-password"/>
          <button type="button" className="plain" aria-label={visible?'Masquer':'Afficher le mot de passe'} onClick={()=>show(!visible)}>{visible?<EyeOff/>:<Eye/>}</button></div></label>
        <ErrorBox text={error||(expired?'Votre session a expiré. Reconnectez-vous.':'')}/>
        <button disabled={busy} className="primary">{busy?<LoaderCircle className="spin"/>:<>Se connecter <ArrowRight/></>}</button>
      </form>
      <footer>Moka Coffee Shop <span>•</span> Espace privé</footer>
    </section>
  </main>
}
export function ErrorBox({text}){
  return text?<div role="alert" className="alert">{text}</div>:null;
}
export function Modal({title,close,children,busy=false,kind=''}){
  const ref=useRef(null);
  useEffect(()=>{const d=ref.current; d.showModal();return ()=>d.close()},[]);
  return <dialog aria-label={title} className={kind} ref={ref} onCancel={e=>{e.preventDefault();if(!busy)close()}} onClick={e=>{if(e.target===ref.current&&!busy)close()}}>
    <div className="modal-content"><header className="row"><h2>{title}</h2><button disabled={busy} className="circle" onClick={close} aria-label="Fermer"><X/></button></header>{children}</div>
  </dialog>
}
export function SearchBox({value,set,placeholder}){
  return <div className="inset search"><Search/><input type="search" aria-label={placeholder} placeholder={placeholder} value={value} onChange={e=>set(e.target.value)}/></div>
}
export function Empty({title,children,icon:Icon=ShoppingBag}){
  return <div className="empty"><span><Icon/></span><strong>{title}</strong>{children&&<p>{children}</p>}</div>
}
export function Status({paid}){
  return <span className={'badge '+(paid?'paid':'pending')}>{paid?<><Check/> Payée</>:'En attente'}</span>
}
export function OrdersTable({orders,client,open}){
  if(!orders.length)return <Empty title="Aucune commande">Les tickets correspondants apparaîtront ici.</Empty>;
  return <div className="tickets">{orders.map(o=><button className="ticket" key={o.id} onClick={()=>open(o)}>
    <b>#{o.id}</b><span>{displayDate(o.billingDate)}</span><span className="clip">{client(o.customerId)}</span><span>{units(o)} art.</span>
    <Status paid={o.paidAt}/><strong>{money(total(o))}</strong><ChevronRight/>
  </button>)}</div>
}
